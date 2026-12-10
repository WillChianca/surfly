import Foundation
import FirebaseAuth
import FirebaseCore
import FirebaseAppCheck
import SwiftData

enum AccountDeletionState: String, Decodable { case unknown, pending, completed }

struct AccountDeletionJournal: Codable {
    let ownerID: String
    let email: String
    let requestID: String
    private static let key = "accountDeletion.pending"
    static func load() -> Self? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }
    func persist() throws {
        UserDefaults.standard.set(try JSONEncoder().encode(self), forKey: Self.key)
    }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

/// Calls the App Check-protected callable endpoints without adding another client SDK.
struct AccountDeletionService {
    func status(requestID: String) async throws -> AccountDeletionState {
        try await call("accountDeletionStatus", requestID: requestID, user: nil)
    }

    func acknowledge(requestID: String) async throws {
        _ = try await call("acknowledgeAccountDeletion", requestID: requestID, user: nil)
    }

    func request(requestID: String, user: User) async throws -> AccountDeletionState {
        try await call("requestAccountDeletion", requestID: requestID, user: user)
    }

    private func call(_ function: String, requestID: String, user: User?) async throws -> AccountDeletionState {
        guard let project = FirebaseApp.app()?.options.projectID,
              let url = URL(string: "https://us-central1-\(project).cloudfunctions.net/\(function)") else {
            throw DeletionFailure.unavailable
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(try await AppCheck.appCheck().token(forcingRefresh: false).token, forHTTPHeaderField: "X-Firebase-AppCheck")
        if let user {
            request.setValue("Bearer \(try await user.getIDToken(forcingRefresh: true))", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: ["data": ["requestID": requestID]])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let state = try JSONDecoder().decode(Reply.self, from: data).result?.state else {
            throw DeletionFailure.unavailable
        }
        return state
    }

    private struct Reply: Decodable {
        let result: Result?
        struct Result: Decodable { let state: AccountDeletionState }
    }

    enum DeletionFailure: LocalizedError {
        case unavailable
        var errorDescription: String? {
            "Account deletion could not be confirmed. Check your connection and try again. Your request will keep the same reference."
        }
    }
}

@MainActor
enum AccountLocalData {
    static func delete(ownerID: String, container: ModelContainer) throws {
        guard !ownerID.isEmpty else { throw AccountDeletionService.DeletionFailure.unavailable }
        PoseAnalysisHistoryService.invalidatePendingSaves(ownerID: ownerID)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let lessons = try context.fetch(FetchDescriptor<SurfLesson>(predicate: #Predicate { $0.ownerID == ownerID }))
        let analyses = try context.fetch(FetchDescriptor<PoseAnalysisRecord>(predicate: #Predicate { $0.ownerID == ownerID }))
        for lesson in lessons { context.delete(lesson) }
        for analysis in analyses { context.delete(analysis) }
        try context.save()
        // EventKit is intentionally untouched. Shared beach favourites/preferences belong to the device.
    }
}
