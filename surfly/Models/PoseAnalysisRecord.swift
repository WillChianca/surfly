import Foundation
import SwiftData

@Model
final class PoseAnalysisRecord {
    @Attribute(.unique) var id: UUID
    var ownerID: String
    var completedAt: Date
    var estimatedScore: Int?
    var stanceRawValue: String
    var checksData: Data
    var regionalStatusesData: Data
    var usableFrameRatio: Double
    var coachingFeedback: String
    var feedbackSource: String
    var videoDuration: Double
    var clipDuration: Double
    var algorithmVersion: String
    var bestFrameScore: Int? = nil
    var bestFrameOffsetSeconds: Double? = nil
    var assessedFrameCount: Int? = nil

    init(id: UUID, ownerID: String, completedAt: Date, estimatedScore: Int?, stance: SurfStance,
         checks: [PoseCheck], regionalStatuses: [PoseRegion: PoseTrafficLight], usableFrameRatio: Double,
         coachingFeedback: String, feedbackSource: String, videoDuration: Double, clipDuration: Double,
         algorithmVersion: String, bestFrameScore: Int? = nil, bestFrameOffsetSeconds: Double? = nil,
         assessedFrameCount: Int? = nil) throws {
        self.id = id
        self.ownerID = ownerID
        self.completedAt = completedAt
        self.estimatedScore = estimatedScore
        stanceRawValue = stance.rawValue
        checksData = try JSONEncoder().encode(checks.map(PoseCheckSnapshot.init))
        let statuses = regionalStatuses.map { RegionStatusSnapshot(region: $0.key, status: $0.value) }
        regionalStatusesData = try JSONEncoder().encode(statuses)
        self.usableFrameRatio = usableFrameRatio
        self.coachingFeedback = coachingFeedback
        self.feedbackSource = feedbackSource
        self.videoDuration = videoDuration
        self.clipDuration = clipDuration
        self.algorithmVersion = algorithmVersion
        self.bestFrameScore = bestFrameScore
        self.bestFrameOffsetSeconds = bestFrameOffsetSeconds
        self.assessedFrameCount = assessedFrameCount
    }

    var stance: SurfStance? { SurfStance(rawValue: stanceRawValue) }
    var checks: [PoseCheckSnapshot] { (try? JSONDecoder().decode([PoseCheckSnapshot].self, from: checksData)) ?? [] }
    var regionalStatuses: [RegionStatusSnapshot] {
        (try? JSONDecoder().decode([RegionStatusSnapshot].self, from: regionalStatusesData)) ?? []
    }
}

struct PoseCheckSnapshot: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    let status: PoseTrafficLight
    let region: PoseRegion

    init(_ check: PoseCheck) {
        id = check.id
        title = check.title
        detail = check.detail
        status = check.status
        region = check.region
    }
}

struct RegionStatusSnapshot: Codable, Hashable {
    let region: PoseRegion
    let status: PoseTrafficLight
}
