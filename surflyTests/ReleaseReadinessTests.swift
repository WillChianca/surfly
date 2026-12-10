import XCTest
import SwiftData
@testable import surfly

@MainActor
final class ReleaseReadinessTests: XCTestCase {
    func testDeletionRemovesOnlyTheOwnersLessonsAndAnalyses() throws {
        let container = try ModelContainer(for: SurfLesson.self, PoseAnalysisRecord.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let writer = ModelContext(container)
        let date = Date()
        for owner in ["deleting-owner", "other-owner"] {
            writer.insert(SurfLesson(ownerID: owner, beach: SurfBeach.catalogue[0],
                                     start: date, end: date.addingTimeInterval(3600)))
            writer.insert(try PoseAnalysisRecord(
                id: UUID(), ownerID: owner, completedAt: date, estimatedScore: 70, stance: .regular,
                checks: [], regionalStatuses: [:], usableFrameRatio: 1,
                coachingFeedback: "Saved feedback", feedbackSource: "local", videoDuration: 20,
                clipDuration: 10, algorithmVersion: PoseScoringService.algorithmVersion
            ))
        }
        try writer.save()
        let revision = PoseAnalysisHistoryService.revision(for: "deleting-owner")
        try AccountLocalData.delete(ownerID: "deleting-owner", container: container)
        // Retry must be harmless and must keep the other account's records.
        try AccountLocalData.delete(ownerID: "deleting-owner", container: container)
        let reader = ModelContext(container)
        XCTAssertEqual(try reader.fetch(FetchDescriptor<SurfLesson>()).map(\.ownerID), ["other-owner"])
        XCTAssertEqual(try reader.fetch(FetchDescriptor<PoseAnalysisRecord>()).map(\.ownerID), ["other-owner"])
        let late = try PoseAnalysisRecord(
            id: UUID(), ownerID: "deleting-owner", completedAt: date, estimatedScore: 80, stance: .goofy,
            checks: [], regionalStatuses: [:], usableFrameRatio: 1,
            coachingFeedback: "Late result", feedbackSource: "local", videoDuration: 20,
            clipDuration: 10, algorithmVersion: PoseScoringService.algorithmVersion
        )
        XCTAssertThrowsError(try PoseAnalysisHistoryService(container: container).save(late, expectedRevision: revision))
    }

    func testAnOldAuthenticationFlowCannotClearTheNewFlowsError() {
        let auth = AuthViewModel(preview: true)
        let login = auth.beginAuthenticationFlow()
        auth.errorMessage = "Login error"
        let registration = auth.beginAuthenticationFlow()
        XCTAssertNil(auth.errorMessage)
        auth.errorMessage = "Registration error"
        auth.endAuthenticationFlow(login)
        XCTAssertEqual(auth.errorMessage, "Registration error")
        XCTAssertEqual(auth.authenticationFlowID, registration)
        auth.endAuthenticationFlow(registration)
        XCTAssertNil(auth.errorMessage)
    }
}
