import AVFoundation
import MediaPipeTasksVision
import UIKit

enum PoseCoachError: LocalizedError {
    case modelMissing
    case videoTooLong
    case noUsableFrames
    case cameraUnavailable
    case invalidVideo

    var errorDescription: String? {
        switch self {
        case .modelMissing:
            "The MediaPipe model is missing from this build. Check the Coach resources in Xcode."
        case .videoTooLong:
            "Choose a video up to 1 minute long."
        case .noUsableFrames:
            "We couldn’t detect your body in the video. Film from the side and keep your whole body in frame."
        case .cameraUnavailable:
            "The camera is unavailable on this device. Choose a video from your library."
        case .invalidVideo:
            "This video format isn’t supported. Choose another video."
        }
    }
}

enum PoseVideoStore {
    static let maximumVideoDuration: Double = 60
    static let maximumAnalysisDuration: Double = 10

    static func duration(of url: URL) async throws -> Double {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw PoseCoachError.invalidVideo }
        guard duration <= maximumVideoDuration + 0.05 else { throw PoseCoachError.videoTooLong }
        return duration
    }

    static func copyIntoTemporaryDirectory(_ url: URL) throws -> URL {
        let ext = url.pathExtension.isEmpty ? "mov" : url.pathExtension
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("surfly-pose-\(UUID().uuidString).\(ext)")
        if url.isFileURL, FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.copyItem(at: url, to: destination)
            return destination
        }
        throw PoseCoachError.invalidVideo
    }

    static func remove(_ url: URL?) {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

@MainActor
final class PoseLandmarkerService {
    typealias ProgressHandler = @MainActor @Sendable (Double) -> Void

    func detectFrames(videoURL: URL, from startSeconds: Double, through endSeconds: Double,
                      interval: Double, progress: @escaping ProgressHandler) async throws -> [PoseVideoFrame] {
        guard let modelAsset = NSDataAsset(name: "PoseLandmarker") else {
            throw PoseCoachError.modelMissing
        }
        guard let cacheDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            throw PoseCoachError.modelMissing
        }
        let modelURL = cacheDirectory.appendingPathComponent("surfly-pose-landmarker-full.task")
        if !FileManager.default.fileExists(atPath: modelURL.path) {
            try modelAsset.data.write(to: modelURL, options: .atomic)
        }

        let safeInterval = max(0.1, interval)
        var timestamps = Array(stride(from: max(0, startSeconds), through: max(startSeconds, endSeconds), by: safeInterval))
        if timestamps.isEmpty { timestamps = [max(0, startSeconds)] }
        if let last = timestamps.last, endSeconds - last > safeInterval * 0.4 { timestamps.append(endSeconds) }
        let modelPath = modelURL.path
        let videoURL = videoURL

        let worker = Task.detached(priority: .userInitiated) { () throws -> [PoseVideoFrame] in
            var options = PoseLandmarkerOptions()
            options.runningMode = .video
            options.numPoses = 1
            options.minPoseDetectionConfidence = 0.35
            options.minPosePresenceConfidence = 0.35
            options.minTrackingConfidence = 0.35
            options.outputSegmentationMasks = false
            options.baseOptions.modelAssetPath = modelPath
            let landmarker = try PoseLandmarker(options: options)
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: videoURL))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 720, height: 720)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero

            var frames: [PoseVideoFrame] = []
            frames.reserveCapacity(timestamps.count)
            for (index, seconds) in timestamps.enumerated() {
                try Task.checkCancellation()
                let timestamp = CMTime(seconds: seconds, preferredTimescale: 600)
                let cgImage = try generator.copyCGImage(at: timestamp, actualTime: nil)
                let mpImage = try MPImage(uiImage: UIImage(cgImage: cgImage))
                let relativeMilliseconds = max(0, Int((seconds - startSeconds) * 1_000))
                let result = try landmarker.detect(videoFrame: mpImage, timestampInMilliseconds: relativeMilliseconds)
                guard let landmarks = result.landmarks.first, landmarks.count >= 33 else {
                    frames.append(PoseVideoFrame(timeSeconds: seconds,
                                                 imageWidth: Double(cgImage.width),
                                                 imageHeight: Double(cgImage.height),
                                                 landmarks: []))
                    await progress(Double(index + 1) / Double(timestamps.count))
                    continue
                }
                let points = landmarks.map { landmark in
                    PoseLandmarkPoint(x: Double(landmark.x), y: Double(landmark.y), z: Double(landmark.z),
                                      visibility: Double(landmark.visibility ?? 0),
                                      presence: Double(landmark.presence ?? landmark.visibility ?? 0))
                }
                frames.append(PoseVideoFrame(timeSeconds: seconds,
                                             imageWidth: Double(cgImage.width),
                                             imageHeight: Double(cgImage.height),
                                             landmarks: points))
                await progress(Double(index + 1) / Double(timestamps.count))
            }
            return frames
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }
}
