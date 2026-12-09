import Foundation

struct PoseLandmarkPoint: Codable, Hashable, Sendable {
    let x: Double
    let y: Double
    let z: Double
    let visibility: Double
    let presence: Double
}

struct PoseVideoFrame: Codable, Hashable, Sendable {
    let timeSeconds: Double
    let imageWidth: Double
    let imageHeight: Double
    let landmarks: [PoseLandmarkPoint]
}

enum PoseRegion: String, CaseIterable, Codable, Hashable, Sendable {
    case torso, arms, legs, balance
}

enum PoseTrafficLight: String, CaseIterable, Codable, Hashable, Sendable {
    case good, improve, poor, unavailable

    var points: Int? {
        switch self {
        case .good: 100
        case .improve: 65
        case .poor: 30
        case .unavailable: nil
        }
    }
}

struct PoseCheck: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let detail: String
    let status: PoseTrafficLight
    let region: PoseRegion
}

struct PoseFrameAssessment: Hashable, Sendable {
    let timeSeconds: Double
    let score: Int?
    let regionStatuses: [PoseRegion: PoseTrafficLight]
}

struct PoseAnalysisResult: Hashable, Sendable {
    let score: Int?
    let checks: [PoseCheck]
    let regionStatuses: [PoseRegion: PoseTrafficLight]
    let usableFrameRatio: Double
    let bestFrameScore: Int?
    let bestFrameTimeSeconds: Double?
    let assessedFrameCount: Int
    let frameAssessments: [PoseFrameAssessment]
}
