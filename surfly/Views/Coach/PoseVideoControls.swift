import AVFoundation
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct PoseCameraPicker: UIViewControllerRepresentable {
    let onPicked: (URL?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPicked: onPicked) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.movie.identifier]
        picker.cameraCaptureMode = .video
        picker.cameraDevice = .rear
        picker.videoMaximumDuration = PoseVideoStore.maximumVideoDuration
        picker.videoQuality = .typeMedium
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let onPicked: (URL?) -> Void

        init(onPicked: @escaping (URL?) -> Void) { self.onPicked = onPicked }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let url = info[.mediaURL] as? URL
            onPicked(url)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onPicked(nil)
        }
    }
}

struct PoseVideoTransfer: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent("surfly-pose-\(UUID().uuidString).\(ext)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PoseVideoTransfer(url: copy)
        }
    }
}

struct PosePlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        view.playerLayer.player = player
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

struct PoseLandmarkOverlay: View {
    let frames: [PoseVideoFrame]
    let timeSeconds: Double
    let frameAssessments: [PoseFrameAssessment]?

    private let connections: [(Int, Int, PoseRegion)] = [
        (11, 12, .torso), (11, 23, .torso), (12, 24, .torso), (23, 24, .balance),
        (11, 13, .arms), (13, 15, .arms), (12, 14, .arms), (14, 16, .arms),
        (23, 25, .legs), (25, 27, .legs), (27, 31, .legs),
        (24, 26, .legs), (26, 28, .legs), (28, 32, .legs)
    ]

    var body: some View {
        GeometryReader { proxy in
            if let frame = closestFrame {
                let statuses = frameAssessments.map { assessments in
                    assessments.first { abs($0.timeSeconds - frame.timeSeconds) < 0.001 }?.regionStatuses ?? [:]
                }
                let canvasRect = fittedRect(videoWidth: frame.imageWidth, videoHeight: frame.imageHeight,
                                            container: proxy.size)
                Canvas { context, _ in
                    for (start, end, region) in connections {
                        guard let a = location(start, in: frame, rect: canvasRect),
                              let b = location(end, in: frame, rect: canvasRect) else { continue }
                        var path = Path()
                        path.move(to: a)
                        path.addLine(to: b)
                        context.stroke(path, with: .color(color(for: region, statuses: statuses)),
                                       style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    }
                    for (index, _) in frame.landmarks.enumerated() {
                        guard let center = location(index, in: frame, rect: canvasRect) else { continue }
                        let dot = CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8)
                        context.fill(Path(ellipseIn: dot),
                                     with: .color(color(for: region(for: index), statuses: statuses)))
                    }
                }
            }
        }.allowsHitTesting(false)
    }

    private var closestFrame: PoseVideoFrame? {
        frames.min { abs($0.timeSeconds - timeSeconds) < abs($1.timeSeconds - timeSeconds) }
    }

    private func fittedRect(videoWidth: Double, videoHeight: Double, container: CGSize) -> CGRect {
        guard videoWidth > 0, videoHeight > 0 else { return .zero }
        let scale = min(container.width / videoWidth, container.height / videoHeight)
        let width = videoWidth * scale
        let height = videoHeight * scale
        return CGRect(x: (container.width - width) / 2, y: (container.height - height) / 2,
                      width: width, height: height)
    }

    private func location(_ index: Int, in frame: PoseVideoFrame, rect: CGRect) -> CGPoint? {
        guard frame.landmarks.indices.contains(index) else { return nil }
        let landmark = frame.landmarks[index]
        guard min(landmark.visibility, landmark.presence) >= 0.6,
              (0...1).contains(landmark.x), (0...1).contains(landmark.y) else { return nil }
        return CGPoint(x: rect.minX + CGFloat(landmark.x) * rect.width,
                       y: rect.minY + CGFloat(landmark.y) * rect.height)
    }

    private func region(for index: Int) -> PoseRegion {
        switch index {
        case 11...16: .arms
        case 23...32: .legs
        default: .torso
        }
    }

    private func color(for region: PoseRegion, statuses: [PoseRegion: PoseTrafficLight]?) -> Color {
        guard let statuses else { return .cyan }
        return switch statuses[region] ?? .unavailable {
        case .good: .green
        case .improve: .yellow
        case .poor: .red
        case .unavailable: Color.gray
        }
    }
}
