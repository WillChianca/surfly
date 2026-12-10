import SwiftUI
import SwiftData

struct AccountDeletionView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.modelContext) private var context
    @State private var password = ""
    @State private var confirm = false

    var body: some View {
        Form {
            Section {
                Text("Permanently delete your Surfly account, cloud profile and profile photo, plus lessons, checklists, session logs and Coach history saved for this account on this device.")
                Text("Other accounts, shared beach favourites and preferences, and events already added to Apple Calendar are kept.")
                Text("Personal records on other devices are not remotely erased. This action cannot be undone. If a step fails, return here to complete the same request.")
            } header: { Text("Delete account") }
            Section {
                SecureField("Current password", text: $password)
                    .textContentType(.password)
                    .disabled(auth.isDeletingAccount)
                if let message = auth.accountDeletionMessage {
                    Text(message).font(.subheadline)
                }
                if let error = auth.accountDeletionError {
                    Text(error).font(.subheadline).foregroundStyle(SurflyTheme.accentCoralText)
                }
                if auth.isDeletingAccount {
                    ProgressView("Confirming account deletion…")
                } else {
                    Button(auth.accountDeletionPending ? "Check or retry deletion" : "Delete account", role: .destructive) {
                        if auth.accountDeletionPending { submit() }
                        else { confirm = true }
                    }
                    .disabled(!auth.accountDeletionPending && password.isEmpty)
                }
            } footer: {
                Text("Your password confirms ownership with Firebase. A temporary deletion request lets the server finish cleanup after connection failures.")
            }
        }
        .scrollContentBackground(.hidden).background(SurflyTheme.background)
        .foregroundStyle(SurflyTheme.darkSlate)
        .navigationTitle(auth.accountDeletionPending ? "Account deletion" : "Delete account")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(auth.isDeletingAccount || auth.accountDeletionPending)
        .interactiveDismissDisabled(auth.isDeletingAccount || auth.accountDeletionPending)
        .confirmationDialog("Permanently delete your account and personal data?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Delete account permanently", role: .destructive) { submit() }
            Button("Keep account", role: .cancel) {}
        }
    }

    private func submit() {
        let credential = password
        password = ""
        Task { await auth.deleteAccount(password: credential, container: context.container) }
    }
}
