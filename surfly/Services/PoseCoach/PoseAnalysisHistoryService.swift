import Foundation
import SwiftData

@MainActor
final class PoseAnalysisHistoryService {
    static let algorithmVersion = PoseScoringService.algorithmVersion
    private static var deletionRevision: [String: Int] = [:]
    private let context: ModelContext

    init(container: ModelContainer) {
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    static func revision(for ownerID: String) -> Int { deletionRevision[ownerID, default: 0] }
    static func invalidatePendingSaves(ownerID: String) {
        deletionRevision[ownerID, default: 0] += 1
    }

    func save(_ record: PoseAnalysisRecord, expectedRevision: Int) throws {
        guard !record.ownerID.isEmpty else { throw HistoryError.missingOwner }
        guard Self.revision(for: record.ownerID) == expectedRevision else { throw HistoryError.historyWasDeleted }
        let id = record.id
        var descriptor = FetchDescriptor<PoseAnalysisRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        if try context.fetch(descriptor).isEmpty { context.insert(record) }
        try context.save()
    }

    func deleteAll(ownerID: String) throws {
        guard !ownerID.isEmpty else { throw HistoryError.missingOwner }
        Self.invalidatePendingSaves(ownerID: ownerID)
        let descriptor = FetchDescriptor<PoseAnalysisRecord>(predicate: #Predicate { $0.ownerID == ownerID })
        for record in try context.fetch(descriptor) { context.delete(record) }
        try context.save()
    }

    enum HistoryError: Error { case missingOwner, historyWasDeleted }
}
