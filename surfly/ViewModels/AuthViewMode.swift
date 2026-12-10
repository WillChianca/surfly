import Foundation
import Combine
import SwiftUI
import FirebaseAuth
import SwiftData

@MainActor
class AuthViewModel: ObservableObject {
    @Published var isAuthenticated = false
    @Published var currentUserEmail: String?
    @Published var currentUserName = "Surfer"
    @Published var errorMessage: String?
    @Published var isLoading = false
    @Published private(set) var userID: String?
    @Published private(set) var accountType: AccountType?
    @Published private(set) var surfStance: SurfStance?
    @Published private(set) var photoData: Data?
    @Published private(set) var profileLoading = false
    @Published private(set) var profileReady = false
    @Published private(set) var profileMessage: String?
    private let profiles = AccountProfileService()
    private var authListener: AuthStateDidChangeListenerHandle?
    private var profileTask: Task<Void, Never>?
    private var profileRevision = UUID()
    private var registering = false
    private var pendingRegistrationUID: String?
    @Published private(set) var accountDeletionPending = AccountDeletionJournal.load() != nil
    @Published private(set) var isDeletingAccount = false
    @Published private(set) var accountDeletionError: String?
    @Published private(set) var accountDeletionMessage: String?
    @Published var accountDeletionNotice: String?
    private var deletionJournal = AccountDeletionJournal.load()
    private(set) var authenticationFlowID = UUID()

    @discardableResult
    func beginAuthenticationFlow() -> UUID {
        authenticationFlowID = UUID()
        errorMessage = nil
        return authenticationFlowID
    }

    func endAuthenticationFlow(_ id: UUID) {
        guard authenticationFlowID == id else { return }
        authenticationFlowID = UUID()
        errorMessage = nil
    }

    init(preview: Bool = false) {
        guard !preview, ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
        apply(Auth.auth().currentUser)
        authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor [weak self] in
                guard let self, !self.registering, self.pendingRegistrationUID == nil else { return }
                self.apply(user)
            }
        }
    }

    private func apply(_ user: User?) {
        if let deletionJournal {
            // Freeze application writes while retaining the SDK's Auth credential for cleanup.
            userID = nil
            isAuthenticated = user != nil
            currentUserEmail = deletionJournal.email
            photoData = nil
            profileReady = false
            profileTask?.cancel()
            return
        }
        let changed = userID != user?.uid
        userID = user?.uid
        isAuthenticated = user != nil
        currentUserEmail = user?.email
        currentUserName = user?.displayName ?? user?.email?.components(separatedBy: "@").first?.capitalized ?? "Surfer"
        if changed || user == nil {
            accountType = nil; surfStance = nil; photoData = nil; profileMessage = nil; profileReady = false; profileLoading = false
        }
        profileTask?.cancel()
        profileRevision = UUID()
        if user != nil { profileTask = Task { await reloadProfile() } }
    }

    func reloadProfile() async {
        guard !accountDeletionPending, let uid = userID else { return }
        let revision = UUID()
        profileRevision = revision
        profileLoading = true
        defer { if revision == profileRevision { profileLoading = false } }
        do {
            let profile = try await profiles.load(uid: uid)
            guard !Task.isCancelled, userID == uid, revision == profileRevision else { return }
            if let profile {
                if !profile.name.isEmpty { currentUserName = profile.name }
                accountType = profile.accountType
                surfStance = profile.surfStance
                photoData = profile.photo
            } else {
                // Firebase Authentication users created outside the app (for example in
                // the console) do not get a Firestore document automatically. Create a
                // minimal private profile on first sign-in so they can finish it in-app.
                let fallbackName = currentUserName.trimmingCharacters(in: .whitespacesAndNewlines)
                let profileName = String((fallbackName.isEmpty ? "Surfer" : fallbackName).prefix(80))
                try await profiles.save(uid: uid, name: profileName, type: nil, stance: nil,
                                        photo: nil, creating: true)
                guard !Task.isCancelled, userID == uid, revision == profileRevision else { return }
                currentUserName = profileName
                accountType = nil
                surfStance = nil
                photoData = nil
            }
            profileMessage = profileCompletionMessage
            profileReady = true
        } catch {
            guard !Task.isCancelled, userID == uid, revision == profileRevision else { return }
            profileMessage = "Your cloud profile could not be loaded or created. Check Firestore rules, App Check, and your connection, then retry."
        }
    }

    func signIn(email: String, password: String) async {
        let flowID = authenticationFlowID
        errorMessage = nil
        guard !email.isEmpty, !password.isEmpty else { errorMessage = "Enter your email and password."; return }
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await Auth.auth().signIn(withEmail: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            pendingRegistrationUID = nil
            apply(result.user)
        } catch {
            if flowID == authenticationFlowID { errorMessage = error.localizedDescription }
        }
    }

    /// Success means both the Auth account AND its selected type were persisted remotely.
    func register(name: String, email: String, password: String, confirmPassword: String, type: AccountType, stance: SurfStance?) async -> Bool {
        let flowID = authenticationFlowID
        errorMessage = nil
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 80, !email.isEmpty else { errorMessage = "Enter your name (up to 80 characters) and email."; return false }
        guard password == confirmPassword, password.count >= 6 else { errorMessage = "Passwords must match and contain at least 6 characters."; return false }
        guard type != .surfer || stance != nil else { errorMessage = "Choose Regular or Goofy for your surf stance."; return false }
        isLoading = true
        registering = true
        defer { isLoading = false; registering = false }
        do {
            let user: User
            if let pendingRegistrationUID, let current = Auth.auth().currentUser, current.uid == pendingRegistrationUID {
                guard current.email?.lowercased() == email.lowercased() else { errorMessage = "Your account already exists. Use the same email to finish your profile."; return false }
                user = current
            } else {
                user = try await Auth.auth().createUser(withEmail: email, password: password).user
                pendingRegistrationUID = user.uid
            }
            let change = user.createProfileChangeRequest()
            change.displayName = name
            try await change.commitChanges()
            try await profiles.save(uid: user.uid, name: name, type: type, stance: stance, photo: nil, creating: true)
            pendingRegistrationUID = nil
            apply(user)
            accountType = type
            surfStance = stance
            return true
        } catch {
            if flowID == authenticationFlowID {
                errorMessage = pendingRegistrationUID == nil ? error.localizedDescription
                    : "Your account was created, but your profile couldn’t be saved. Try again with the same account to finish setting it up."
            }
            return false
        }
    }

    func saveProfile(name: String, type: AccountType, stance: SurfStance?, photo: Data?) async -> Bool {
        guard let user = Auth.auth().currentUser, userID == user.uid, !isLoading, profileReady else { return false }
        guard type != .surfer || stance != nil else { errorMessage = "Choose Regular or Goofy for your surf stance."; return false }
        isLoading = true
        errorMessage = nil
        profileTask?.cancel()
        profileRevision = UUID()
        profileLoading = false
        defer { isLoading = false }
        do {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            try await profiles.save(uid: user.uid, name: trimmed, type: type, stance: stance, photo: photo)
            guard userID == user.uid else { return false }
            currentUserName = trimmed
            accountType = type
            surfStance = stance
            photoData = photo
            profileMessage = profileCompletionMessage
            let change = user.createProfileChangeRequest()
            change.displayName = trimmed
            do { try await change.commitChanges() }
            catch { profileMessage = "Profile saved. The sign-in display name will refresh on a later update." }
            return true
        } catch { errorMessage = "Could not save your cloud profile. Your changes have not been confirmed. Please retry."; return false }
    }

    func saveSurfStance(_ stance: SurfStance) async -> Bool {
        guard let user = Auth.auth().currentUser, userID == user.uid, !isLoading, profileReady else { return false }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await profiles.save(uid: user.uid, name: currentUserName, type: accountType, stance: stance, photo: photoData)
            guard userID == user.uid else { return false }
            surfStance = stance
            profileMessage = profileCompletionMessage
            return true
        } catch {
            errorMessage = "Could not save your surf stance. Please retry."
            return false
        }
    }

    func deleteAccount(password: String, container: ModelContainer) async {
        guard !isDeletingAccount, !isLoading else { return }
        isDeletingAccount = true
        accountDeletionError = nil
        accountDeletionMessage = nil
        defer { isDeletingAccount = false }
        let service = AccountDeletionService()
        do {
            if let journal = deletionJournal {
                let state = try await service.status(requestID: journal.requestID)
                try AccountLocalData.delete(ownerID: journal.ownerID, container: container)
                if state == .completed {
                    try await finishAccountDeletion()
                    return
                }
                if state == .pending {
                    accountDeletionMessage = "Your request is accepted. Deletion continues securely on the server. Check again in a few minutes."
                    return
                }
            }
            guard !password.isEmpty else {
                accountDeletionError = "Enter your current password to confirm the deletion request."
                return
            }
            let user: User
            if let current = Auth.auth().currentUser {
                guard deletionJournal == nil || deletionJournal?.ownerID == current.uid else {
                    accountDeletionError = "Sign in with the account that requested deletion."
                    return
                }
                user = current
            } else if let journal = deletionJournal {
                user = try await Auth.auth().signIn(withEmail: journal.email, password: password).user
                guard user.uid == journal.ownerID else { throw AccountDeletionService.DeletionFailure.unavailable }
            } else { throw AccountDeletionService.DeletionFailure.unavailable }
            guard let email = user.email else { throw AccountDeletionService.DeletionFailure.unavailable }
            _ = try await user.reauthenticate(with: EmailAuthProvider.credential(withEmail: email, password: password))
            guard Auth.auth().currentUser?.uid == user.uid else { throw AccountDeletionService.DeletionFailure.unavailable }
            let journal = deletionJournal ?? AccountDeletionJournal(ownerID: user.uid, email: email, requestID: UUID().uuidString)
            // Confirm the protected backend is reachable before removing local records.
            _ = try await service.status(requestID: journal.requestID)
            try journal.persist()
            deletionJournal = journal
            accountDeletionPending = true
            let loadingProfile = profileTask
            loadingProfile?.cancel()
            profileRevision = UUID()
            userID = nil
            profileReady = false
            profileLoading = false
            profileMessage = nil
            photoData = nil
            currentUserEmail = email
            currentUserName = "Surfer"
            accountType = nil
            surfStance = nil
            await loadingProfile?.value
            profileTask = nil
            try AccountLocalData.delete(ownerID: journal.ownerID, container: container)
            let state = try await service.request(requestID: journal.requestID, user: user)
            if state == .completed {
                try AccountLocalData.delete(ownerID: journal.ownerID, container: container)
                try await finishAccountDeletion()
            }
            else {
                accountDeletionMessage = "Your request is accepted. Deletion continues securely on the server. Check again in a few minutes."
            }
        } catch {
            accountDeletionError = accountDeletionPending
                ? "Deletion could not be confirmed. Some data may already be removed. Check your connection and retry here. Do not create another account to finish this request."
                : "Could not confirm your password or start deletion. Check your password and connection, then try again."
        }
    }

    private func finishAccountDeletion() async throws {
        let receipt = deletionJournal?.requestID
        try Auth.auth().signOut()
        AccountDeletionJournal.clear()
        deletionJournal = nil
        accountDeletionPending = false
        pendingRegistrationUID = nil
        accountDeletionMessage = nil
        accountDeletionError = nil
        errorMessage = nil
        apply(nil)
        accountDeletionNotice = "Your account and cloud profile were deleted. Personal records on this device were removed. Apple Calendar events were kept."
        if let receipt { try? await AccountDeletionService().acknowledge(requestID: receipt) }
    }

    func signOut() {
        guard !accountDeletionPending, !isDeletingAccount else { return }
        do {
            try Auth.auth().signOut()
            pendingRegistrationUID = nil
            apply(nil)
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }

    var userInitials: String {
        let parts = currentUserName.split(separator: " ")
        return parts.count >= 2 ? "\(parts[0].prefix(1))\(parts[1].prefix(1))".uppercased() : String(currentUserName.prefix(2)).uppercased()
    }

    private var profileCompletionMessage: String? {
        if accountType == nil { return "Complete your profile by choosing Surfer or Surf school." }
        if accountType == .surfer && surfStance == nil { return "Choose Regular or Goofy to use AI Pose Coach." }
        return nil
    }
}
