import SwiftUI
import SwiftData
internal import CoreLocation

enum SurflyTab: Int {
    case forecast = 0
    case map = 1
    case coach = 2
    case analytics = 3
    case schedule = 4
}

struct MainTabView: View {
    @StateObject private var authVM = AuthViewModel()
    @StateObject private var beaches = BeachSelectionStore()
    @StateObject private var location = BeachLocationService()
    @StateObject private var calendar = LessonCalendarService()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("useLocationOnLaunch") private var useLocationOnLaunch = true
    @State private var selectedTab: SurflyTab = .forecast
    
    var body: some View {
        Group {
        if authVM.accountDeletionPending {
            NavigationStack { AccountDeletionView() }
        } else {
        TabView(selection: $selectedTab) {
            // TAB 1: Forecast (Home) - Público
            ForecastHomeView(onExploreMap: { selectedTab = .map })
                .tabItem {
                    Label("Forecast", systemImage: "water.waves")
                }
                .tag(SurflyTab.forecast)
            
            // TAB 2: Map - Público
            ExploreBeachesView(onForecast: { selectedTab = .forecast })
                .tabItem {
                    Label("Map", systemImage: "map")
                }
                .tag(SurflyTab.map)
            
            // TAB 3: Pose Coach (Câmara IA) - Requer Autenticação
            AuthGateView(
                featureTitle: "AI Pose Coach",
                featureDescription: "Sign in to analyse a side view of your pop-up and get feedback on the movements the camera can see.",
                iconName: "figure.surfing",
                onLoginRedirectToHome: { selectedTab = .forecast }
            ) {
                PoseCoachView(isActive: selectedTab == .coach)
            }
            .tabItem {
                Label("Coach", systemImage: "figure.surfing")
            }
            .tag(SurflyTab.coach)
            
            // TAB 4: Analytics - Requer Autenticação
            AuthGateView(
                featureTitle: "My Surf Journey",
                featureDescription: "Sign in to track completed lessons, time in the water and your session history.",
                iconName: "chart.bar.xaxis",
                onLoginRedirectToHome: { selectedTab = .forecast }
            ) {
                AnalyticsView()
            }
            .tabItem {
                Label("Analytics", systemImage: "chart.bar.xaxis")
            }
            .tag(SurflyTab.analytics)
            
            // TAB 5: Schedule (Calendário) - Requer Autenticação
            AuthGateView(
                featureTitle: "My Schedule",
                featureDescription: "Sign in to plan lessons, prepare your gear and sync your schedule with Apple Calendar.",
                iconName: "calendar",
                onLoginRedirectToHome: { selectedTab = .forecast }
            ) {
                MyScheduleView()
            }
            .tabItem {
                Label("Schedule", systemImage: "calendar")
            }
            .tag(SurflyTab.schedule)
        }
        }
        }
        .tint(SurflyTheme.primaryTeal)
        .environmentObject(authVM)
        .environmentObject(beaches)
        .environmentObject(location)
        .environmentObject(calendar)
        .preferredColorScheme(.light)
        .task {
            guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
            if useLocationOnLaunch { beaches.followsLocation = true; location.request() }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                location.recheckPermission()
                if beaches.followsLocation, location.location == nil, !location.isLocating,
                   location.authorization == .authorizedWhenInUse || location.authorization == .authorizedAlways { location.request() }
            }
        }
        .task(id: location.fixID) {
            await beaches.findNearest(to: location.location)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                location.recheckPermission()
                calendar.refreshAuthorization()
                if beaches.followsLocation, location.location == nil, !location.isLocating,
                   location.authorization == .authorizedWhenInUse || location.authorization == .authorizedAlways { location.request() }
            }
        }
        .onChange(of: authVM.userID) { old, new in
            if old != nil && new != old { selectedTab = .forecast; calendar.error = nil }
        }
        .alert("Account deleted", isPresented: Binding(
            get: { authVM.accountDeletionNotice != nil },
            set: { if !$0 { authVM.accountDeletionNotice = nil } }
        )) {
            Button("Done") { authVM.accountDeletionNotice = nil }
        } message: { Text(authVM.accountDeletionNotice ?? "") }
    }
}

#Preview {
    MainTabView()
        .modelContainer(for: [SurfLesson.self, PoseAnalysisRecord.self], inMemory: true)
}
