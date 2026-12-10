import SwiftUI
import SwiftData
import PhotosUI
internal import CoreLocation
import EventKit

struct ProfileAvatar: View {
    let data: Data?
    let initials: String
    var size: CGFloat = 44
    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Text(initials).font(.system(size: size * 0.32, weight: .semibold, design: .rounded))
                    .foregroundStyle(SurflyTheme.forecastTeal).frame(width: size, height: size)
                    .background(SurflyTheme.softMint)
            }
        }.frame(width: size, height: size).clipShape(Circle())
            .overlay(Circle().stroke(.white, lineWidth: size > 60 ? 4 : 2))
            .accessibilityLabel("Profile photo")
    }
}

struct ProfileView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showLogin = false
    @State private var showEditor = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top, spacing: 16) {
                            ProfileAvatar(data: auth.photoData, initials: auth.isAuthenticated ? auth.userInitials : "S", size: 80)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(auth.isAuthenticated ? auth.currentUserName : "Your place by the ocean")
                                    .font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                                if let email = auth.currentUserEmail {
                                    Text(email).font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                }
                                if let type = auth.accountType {
                                    Text(type.profileTitle).font(.caption.weight(.medium)).foregroundStyle(SurflyTheme.deepTeal)
                                }
                            }
                        }
                        Button(auth.isAuthenticated ? "Edit profile" : "Sign in or create an account") {
                            if auth.isAuthenticated { showEditor = true } else { showLogin = true }
                        }.font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44).disabled(auth.isAuthenticated && !auth.profileReady)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
                        .background(LinearGradient(colors: [SurflyTheme.softMint, SurflyTheme.background], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 28))

                    if auth.profileLoading { ProgressView("Loading your profile…") }
                    if let message = auth.profileMessage {
                        SurflyCard(color: SurflyTheme.warmSand) {
                            Text(message).font(.subheadline)
                            HStack {
                                Button("Retry") { Task { await auth.reloadProfile() } }
                                if auth.accountType == nil, auth.profileReady { Button("Complete profile") { showEditor = true } }
                            }
                        }
                    }
                    SurflyCard {
                        NavigationLink { ProfileSettingsView() } label: {
                            profileRow("Settings", subtitle: "Location, units, AI and reminders", icon: "slider.horizontal.3")
                        }.buttonStyle(.plain)
                        Divider()
                        NavigationLink { ProfileDataView() } label: {
                            profileRow("Your data", subtitle: "What's saved and where", icon: "lock.shield")
                        }.buttonStyle(.plain)
                    }
                    if auth.isAuthenticated {
                        Button {
                            auth.signOut()
                            if !auth.isAuthenticated { dismiss() }
                        } label: {
                            Label("Log out", systemImage: "rectangle.portrait.and.arrow.right").font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity).padding(17)
                        }.foregroundStyle(SurflyTheme.accentCoralText).background(SurflyTheme.alertCoral, in: RoundedRectangle(cornerRadius: 16))
                            .disabled(auth.isLoading)
                        NavigationLink { AccountDeletionView() } label: {
                            Label("Delete account", systemImage: "trash")
                                .font(.subheadline).frame(minHeight: 44)
                        }.foregroundStyle(SurflyTheme.accentCoralText)
                            .disabled(auth.isLoading)
                    }
                    if let error = auth.errorMessage { Text(error).font(.caption).foregroundStyle(SurflyTheme.accentCoralText) }
                    Text("SURFLY · MAKE TIME FOR THE OCEAN").font(.caption2.weight(.medium)).tracking(1.5).foregroundStyle(SurflyTheme.mutedText)
                }.padding(20).frame(maxWidth: 620).frame(maxWidth: .infinity)
            }.background(SurflyTheme.background).foregroundStyle(SurflyTheme.darkSlate)
                .navigationTitle("My profile").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .sheet(isPresented: $showLogin) { LoginView() }
                .sheet(isPresented: $showEditor) { EditProfileView() }
        }.tint(SurflyTheme.forecastTeal)
    }

    private func profileRow(_ title: String, subtitle: String, icon: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title3).foregroundStyle(SurflyTheme.forecastTeal)
                .frame(width: 44, height: 44).background(SurflyTheme.softMint, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(SurflyTheme.mutedText)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(SurflyTheme.mutedText)
        }.padding(.vertical, 3)
    }
}

private struct EditProfileView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var type: AccountType?
    @State private var stance: SurfStance?
    @State private var photo: Data?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var photoLoading = false
    @State private var photoError: String?
    @State private var initialized = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(spacing: 12) {
                        ProfileAvatar(data: photo, initials: auth.userInitials, size: 108)
                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            Label(photo == nil ? "Add a profile photo" : "Choose another photo", systemImage: "photo")
                        }.disabled(auth.isLoading)
                        if photoLoading { ProgressView("Preparing photo…") }
                        if photo != nil {
                            Button("Remove photo", role: .destructive) {
                                photo = nil; selectedPhoto = nil; photoLoading = false; photoError = nil
                            }.disabled(auth.isLoading)
                        }
                    }.frame(maxWidth: .infinity).padding(.vertical, 12)
                    SurflyCard {
                        Text("Your name").font(.headline)
                        TextField("Name or school name", text: $name).textContentType(.name).textInputAutocapitalization(.words)
                            .padding(14).background(SurflyTheme.background, in: RoundedRectangle(cornerRadius: 12))
                        Text("This is how you appear in Surfly.").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    }
                    SurflyCard {
                        Text("I use Surfly as a…").font(.headline)
                        ForEach(AccountType.allCases) { option in
                            Button { type = option } label: {
                                HStack {
                                    Label(option.profileTitle, systemImage: option.symbol)
                                    Spacer()
                                    Image(systemName: type == option ? "checkmark.circle.fill" : "circle")
                                }.padding(.vertical, 9)
                            }
                        }
                    }
                    if type == .surfer {
                        SurflyCard {
                            Text("Surf stance").font(.headline)
                            ForEach(SurfStance.allCases) { option in
                                Button { stance = option } label: {
                                    HStack(alignment: .top, spacing: 12) {
                                        Image(systemName: option.symbol).frame(width: 24).foregroundStyle(SurflyTheme.forecastTeal)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(option.title).font(.subheadline.weight(.semibold))
                                            Text(option.detail).font(.caption).foregroundStyle(SurflyTheme.mutedText)
                                        }
                                        Spacer()
                                        Image(systemName: stance == option ? "checkmark.circle.fill" : "circle")
                                    }.padding(.vertical, 8)
                                }.buttonStyle(.plain).accessibilityAddTraits(stance == option ? .isSelected : [])
                            }
                        }
                    }
                    if let error = photoError ?? auth.errorMessage { Text(error).font(.subheadline).foregroundStyle(SurflyTheme.accentCoralText) }
                    Button {
                        guard let type else { return }
                        Task { if await auth.saveProfile(name: name, type: type, stance: type == .surfer ? stance : nil, photo: photo) { dismiss() } }
                    } label: {
                        if auth.isLoading { ProgressView().tint(.white) } else { Text("Save changes") }
                    }.buttonStyle(ForecastPrimaryButton())
                        .disabled(type == nil || (type == .surfer && stance == nil) || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 80 || auth.isLoading || photoLoading)
                }.padding(20).frame(maxWidth: 620).frame(maxWidth: .infinity)
            }.background(SurflyTheme.background).foregroundStyle(SurflyTheme.darkSlate)
                .navigationTitle("Edit profile").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(auth.isLoading) } }
                .onAppear {
                    guard !initialized else { return }
                    name = auth.currentUserName; type = auth.accountType; stance = auth.surfStance; photo = auth.photoData; initialized = true
                    auth.errorMessage = nil
                }
                .task(id: selectedPhoto) {
                    guard let selectedPhoto else { photoLoading = false; return }
                    photoLoading = true; photoError = nil
                    defer { if self.selectedPhoto == selectedPhoto { photoLoading = false } }
                    do {
                        guard let data = try await selectedPhoto.loadTransferable(type: Data.self) else { throw ProfileError.invalidPhoto }
                        try Task.checkCancellation()
                        photo = try AccountProfileService.avatar(from: data)
                    } catch { if !Task.isCancelled { photoError = error.localizedDescription } }
                }
                .onChange(of: auth.userID) { _, _ in dismiss() }
        }.tint(SurflyTheme.forecastTeal).interactiveDismissDisabled(auth.isLoading)
    }
}

private struct ProfileSettingsView: View {
    @EnvironmentObject private var location: BeachLocationService
    @EnvironmentObject private var calendar: LessonCalendarService
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("useLocationOnLaunch") private var useLocationOnLaunch = true
    @AppStorage("distanceUnit") private var distanceUnit = "km"
    @AppStorage("defaultReminder") private var reminder = 60
    @AppStorage("aiEnabled") private var aiEnabled = true
    var body: some View {
        Form {
            Section("Explore") {
                Toggle(isOn: $useLocationOnLaunch) { Label("Nearby beaches on launch", systemImage: "location") }
                Picker(selection: $distanceUnit) {
                    Text("Kilometres").tag("km"); Text("Miles").tag("mi")
                } label: { Label("Distance units", systemImage: "ruler") }
            }
            Section {
                Toggle(isOn: $aiEnabled) { Label("AI Surf Advisor", systemImage: "sparkles") }
            } header: { Text("Forecast") } footer: { Text("When off, you still get suggestions calculated from the forecast.") }
            Section {
                Picker(selection: $reminder) {
                    Text("No reminder").tag(-1); Text("At start").tag(0)
                    Text("30 minutes before").tag(30); Text("1 hour before").tag(60); Text("1 day before").tag(1440)
                } label: { Label("Lesson reminder", systemImage: "bell") }
            } header: { Text("Your lessons") } footer: { Text("Apple Calendar delivers reminders for synced lessons.") }
            Section("Device permissions") {
                LabeledContent("Location", value: location.authorization == .authorizedAlways || location.authorization == .authorizedWhenInUse ? (location.isApproximate ? "Approximate" : "Allowed") : "Not allowed")
                LabeledContent("Calendar", value: calendar.authorizationDescription)
                if !calendar.hasFullAccess {
                    Text(calendar.settingsGuidance).font(.footnote).foregroundStyle(SurflyTheme.mutedText)
                }
                Button("Open Surfly app settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
            }
        }.scrollContentBackground(.hidden).background(SurflyTheme.background).navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { refresh() }
            .onChange(of: scenePhase) { _, phase in if phase == .active { refresh() } }
    }
    private func refresh() { location.recheckPermission(); calendar.refreshAuthorization() }
}

private struct ProfileDataView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.modelContext) private var modelContext
    @State private var coachHistoryMessage: String?
    @State private var showDeleteConfirmation = false

    var body: some View {
        List {
            Section("Your cloud profile") {
                Text("Your name, account type and profile photo are saved privately with your Firebase account. The photo is resized before uploading.")
            }
            Section("On this device") {
                Text("Lessons, checklists and session history stay on this device, separately for each account. Logging out keeps them for your next sign-in. Beach favourites and preferences are shared on this device.")
                Text("AI Coach history is also saved on this device for your account. Original videos are not saved to Coach history.")
                Text("Saved analyses include the estimated clip score, best-frame summary, stance, clip duration, tracking coverage, movement assessments, written feedback and scoring-method version. Videos use temporary files on this device.")
                Button("Delete AI Coach history", role: .destructive) { showDeleteConfirmation = true }
                if let coachHistoryMessage { Text(coachHistoryMessage).font(.footnote).foregroundStyle(SurflyTheme.mutedText) }
            }
            Section("Forecast and search") {
                Text("Apple Maps searches for beaches. Open-Meteo receives the selected beach coordinates for its forecasts. Gemini only receives forecast candidates when AI suggestions are enabled.")
                Link("Open-Meteo data sources", destination: URL(string: "https://open-meteo.com/en/docs/marine-weather-api")!)
            }
            Section("AI Coach and written feedback") {
                Text("MediaPipe detects body landmarks and the app calculates movement scores on this iPhone. The video file is not sent for written feedback.")
                Text("A sample of up to 24 frames of selected body landmarks is sent to Google's Gemini service through Firebase AI Logic. It includes point coordinates and visibility, frame times and your selected stance. Gemini uses this to provide written movement feedback.")
                Text("This transmission happens when you analyse a clip. The AI Surf Advisor setting controls forecast suggestions only. If written AI feedback is unavailable, the Coach uses its local movement assessments.")
                Text("Delete AI Coach history above to remove its records for this account on this device. Delete account in My profile removes your Firebase account and cloud profile, plus personal records on this device. It keeps existing Apple Calendar events. Other devices' local records are not remotely erased.")
                Text("Temporary server deletion requests support retries. Completed receipts contain only deletion status, without your account identifier, and are removed when the app acknowledges completion. If that acknowledgement fails, the minimal receipt may remain. A short-lived account lock blocks stale profile writes during cleanup.")
            }
        }
        .font(.subheadline).lineSpacing(4).listRowSpacing(8)
        .confirmationDialog("Delete your AI Coach history from this device?", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
            Button("Delete Coach history", role: .destructive) { deleteCoachHistory() }
            Button("Cancel", role: .cancel) { }
        }
        .navigationTitle("Your data").navigationBarTitleDisplayMode(.inline)
    }

    private func deleteCoachHistory() {
        guard let owner = auth.userID else { return }
        do {
            try PoseAnalysisHistoryService(container: modelContext.container).deleteAll(ownerID: owner)
            coachHistoryMessage = "AI Coach history deleted from this device."
        } catch {
            coachHistoryMessage = "Couldn’t delete AI Coach history. Please try again."
        }
    }
}
