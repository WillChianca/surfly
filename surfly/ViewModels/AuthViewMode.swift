import Foundation
import Combine
import SwiftUI
import FirebaseAuth

@MainActor
class AuthViewModel: ObservableObject {
    @Published var isAuthenticated = false
    @Published var currentUserEmail: String?
    @Published var currentUserName = "Surfista"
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
        let changed = userID != user?.uid
        userID = user?.uid
        isAuthenticated = user != nil
        currentUserEmail = user?.email
        currentUserName = user?.displayName ?? user?.email?.components(separatedBy: "@").first?.capitalized ?? "Surfista"
        if changed || user == nil {
            accountType = nil; surfStance = nil; photoData = nil; profileMessage = nil; profileReady = false; profileLoading = false
        }
        profileTask?.cancel()
        profileRevision = UUID()
        if user != nil { profileTask = Task { await reloadProfile() } }
    }

    func reloadProfile() async {
        guard let uid = userID else { return }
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
                let profileName = String((fallbackName.isEmpty ? "Surfista" : fallbackName).prefix(80))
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
        errorMessage = nil
        guard !email.isEmpty, !password.isEmpty else { errorMessage = "Preenche o email e a palavra-passe."; return }
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await Auth.auth().signIn(withEmail: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            pendingRegistrationUID = nil
            apply(result.user)
        } catch { errorMessage = error.localizedDescription }
    }

    /// Success means both the Auth account AND its selected type were persisted remotely.
    func register(name: String, email: String, password: String, confirmPassword: String, type: AccountType, stance: SurfStance?) async -> Bool {
        errorMessage = nil
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 80, !email.isEmpty else { errorMessage = "Preenche o nome (até 80 caracteres) e email."; return false }
        guard password == confirmPassword, password.count >= 6 else { errorMessage = "As palavras-passe devem coincidir e ter pelo menos 6 caracteres."; return false }
        guard type != .surfer || stance != nil else { errorMessage = "Escolhe Regular ou Goofy para o teu perfil de surfista."; return false }
        isLoading = true
        registering = true
        defer { isLoading = false; registering = false }
        do {
            let user: User
            if let pendingRegistrationUID, let current = Auth.auth().currentUser, current.uid == pendingRegistrationUID {
                guard current.email?.lowercased() == email.lowercased() else { errorMessage = "A conta já foi criada. Mantém o mesmo email para concluir o perfil."; return false }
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
            errorMessage = pendingRegistrationUID == nil ? error.localizedDescription
                : "A conta foi criada, mas o perfil ainda não foi guardado na base de dados. Tenta novamente para concluir, sem criar outra conta."
            return false
        }
    }

    func saveProfile(name: String, type: AccountType, stance: SurfStance?, photo: Data?) async -> Bool {
        guard let user = Auth.auth().currentUser, userID == user.uid, !isLoading, profileReady else { return false }
        guard type != .surfer || stance != nil else { errorMessage = "Escolhe Regular ou Goofy para o teu perfil de surfista."; return false }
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

    func signOut() {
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
