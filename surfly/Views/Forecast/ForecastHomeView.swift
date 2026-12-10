import SwiftUI
internal import CoreLocation
import SwiftData

struct ForecastHomeView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = ForecastViewModel()
    @EnvironmentObject private var location: BeachLocationService
    @EnvironmentObject private var selection: BeachSelectionStore
    @AppStorage("distanceUnit") private var distanceUnit = "km"
    @AppStorage("aiEnabled") private var aiEnabled = true
    var onExploreMap: () -> Void = { }
    @State private var showBeaches = false
    @State private var showLogin = false
    @State private var showLesson = false
    @State private var showSources = false
    @State private var calendarConfirmation = false
    @State private var lessonAfterLogin = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if let message = location.message ?? selection.message {
                        Text(message).font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    }
                    if location.isApproximate, location.location != nil {
                        Text("Approximate location · distances are approximate").font(.caption2).foregroundStyle(SurflyTheme.mutedText)
                    }
                    daySelector
                    if let refreshError = model.refreshError {
                        Label(refreshError, systemImage: "arrow.clockwise.circle")
                            .font(.caption).foregroundStyle(SurflyTheme.accentCoralText)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.white, in: RoundedRectangle(cornerRadius: 14))
                    }
                    if model.isLoading || model.beach?.id != selection.selected?.id {
                        statusCard(title: "Reading the ocean…", message: "Fetching the latest marine and weather forecasts.", loading: true)
                    } else if let error = model.error {
                        statusCard(title: "Forecast unavailable", message: error, loading: false)
                        Button("Try again") { model.refreshID = UUID() }.buttonStyle(ForecastPrimaryButton())
                    } else if model.forecast != nil {
                        conditionsCard
                        advisorCard
                        nearbyCard
                        Button {
                            if auth.isAuthenticated {
                                showLesson = true
                            } else {
                                lessonAfterLogin = true
                                showLogin = true
                            }
                        } label: {
                            Label("Have a Surf Lesson? Add to Calendar", systemImage: "calendar.badge.plus")
                        }
                        .buttonStyle(ForecastPrimaryButton())
                        sourcesFooter
                    } else {
                        statusCard(title: location.isLocating || selection.findingNearest ? "Finding your beach…" : "Find your forecast",
                                   message: "Search a coastal beach anywhere, choose a point on the map, or find nearby beaches with your location.",
                                   loading: location.isLocating || selection.findingNearest)
                        Button("Choose a beach") { showBeaches = true }.buttonStyle(ForecastPrimaryButton())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .withTabBarClearance()
            .background(SurflyTheme.background)
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await model.load(refresh: true) }
            .task {
                guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(60)) } catch { return }
                    if let fetched = model.forecast?.fetchedAt, Date().timeIntervalSince(fetched) >= 900,
                       !model.isLoading, !model.isComparing {
                        model.refreshID = UUID()
                    } else if let window = model.advice?.window, window.start < Date() {
                        model.updateAdvice()
                    }
                }
            }
            .task(id: "\(selection.selected?.id ?? "none")-\(model.refreshID)") {
                model.beach = selection.selected
                await model.load()
            }
            .onChange(of: aiEnabled) { _, _ in model.updateAdvice() }
            .onChange(of: model.selectedDay) { _, _ in model.updateAdvice() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active, let fetched = model.forecast?.fetchedAt, Date().timeIntervalSince(fetched) >= 900 {
                    model.refreshID = UUID()
                }
            }
            .sheet(isPresented: $showBeaches) { BeachSearchView(onExploreMap: onExploreMap) }
            .sheet(isPresented: $showLogin, onDismiss: {
                if lessonAfterLogin && auth.isAuthenticated { showLesson = true }
                lessonAfterLogin = false
            }) { LoginView() }
            .sheet(isPresented: $showLesson) {
                if let beach = model.beach {
                    LessonScheduleView(beach: beach, day: model.selectedDay, advice: model.advice,
                                       forecast: model.forecast) { calendarConfirmation = true }
                }
            }
            .sheet(isPresented: $showSources) { ForecastSourcesView(forecast: model.forecast) }
            .alert("Lesson saved", isPresented: $calendarConfirmation) {
                Button("Done", role: .cancel) { }
            } message: { Text("Your lesson is saved in My Schedule. Open it to see its Calendar sync status.") }
        }
        .tint(SurflyTheme.forecastTeal)
        .preferredColorScheme(.light)
    }

    private var header: some View {
        HStack(spacing: 12) {
            SurflyBrandMark(size: 40)
            Button { showBeaches = true } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Label(selection.selectionLabel, systemImage: "location.fill")
                        .font(.caption2).foregroundStyle(SurflyTheme.mutedText)
                    Text(selection.selected.map { "\($0.name) / \($0.region)" } ?? "Choose your beach")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(SurflyTheme.darkSlate)
                        .multilineTextAlignment(.leading)
                    if let fix = location.location, let beach = selection.selected {
                        Text(AppSettings.distance(fix.distance(from: beach.location), unit: distanceUnit) + " · straight-line distance")
                            .font(.caption2).foregroundStyle(SurflyTheme.mutedText)
                    } else if selection.selected == nil {
                        Text("Search beaches worldwide").font(.caption2).foregroundStyle(SurflyTheme.mutedText)
                    }
                }
            }.buttonStyle(.plain)
            Spacer(minLength: 0)
            ProfileButton()
        }
    }

    private var daySelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.days, id: \.self) { day in
                    let selected = model.calendar.isDate(day, inSameDayAs: model.selectedDay)
                    Button { model.selectedDay = day } label: {
                        VStack(spacing: 5) {
                            Text(ForecastClock.text(day, format: "EEE", timeZone: model.timeZone)).font(.caption)
                            Text(ForecastClock.text(day, format: "d", timeZone: model.timeZone)).font(.headline)
                        }
                        .foregroundStyle(selected ? .white : SurflyTheme.darkSlate)
                        .frame(width: 58, height: 58)
                        .background(selected ? SurflyTheme.darkSlate : .white, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ForecastClock.text(day, format: "EEEE d MMMM", timeZone: model.timeZone))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var scoreLevel: SurfingLevel? { model.score.map(SurfingLevel.classify) }
    private var scoreInk: Color { scoreLevel?.foreground ?? .white }
    private var conditionsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Surfing Score").font(.subheadline.weight(.semibold))
                Spacer()
                Button { showSources = true } label: {
                    Image(systemName: "info.circle")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                    .padding(-10)
                    .accessibilityLabel("How the Surfing Score is calculated")
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 14) { scoreNumber; scoreBadge }
                VStack(alignment: .leading, spacing: 8) { scoreNumber; scoreBadge }
            }
            Text(scoreDescription).font(.subheadline)
            Rectangle().fill(scoreInk.opacity(0.22)).frame(height: 1)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 10) { metrics }
                VStack(alignment: .leading, spacing: 16) { metrics }
            }
            if let hour = model.displayHour {
                Text("Forecast for \(ForecastClock.text(hour.time, format: "EEE d MMM · HH:mm", timeZone: model.timeZone)) · \(model.timeZone.identifier)")
                    .font(.caption2).foregroundStyle(scoreInk.opacity(0.85))
            }
        }
        .foregroundStyle(scoreInk)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [scoreLevel?.color ?? .gray, (scoreLevel?.color ?? .gray).opacity(0.88)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 22))
    }

    private var scoreNumber: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(model.score.map(String.init) ?? "—").font(.system(size: 50, weight: .bold, design: .rounded))
            if model.score != nil { Text("%").font(.title3.weight(.bold)) }
        }.accessibilityLabel(model.score.map { "Surfing Score, \($0) percent" } ?? "Surfing Score unavailable")
    }

    private var scoreBadge: some View {
        Label(scoreLevel?.rawValue ?? "Insufficient data", systemImage: scoreLevel?.symbol ?? "info.circle")
            .font(.caption.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 7)
            .background(.white.opacity(0.14), in: Capsule())
    }

    private var scoreDescription: String {
        scoreLevel?.explanation ?? "A complete wave and wind forecast is needed to calculate the Surfing Score."
    }

    @ViewBuilder private var metrics: some View {
        metric("Wave Size", icon: "water.waves", value: ForecastEngine.waveDescription(model.displayHour?.waveHeight),
               detail: model.displayHour?.waveHeight.map { String(format: "%.1f m · model", $0) } ?? "Unavailable")
        metric("Wind", icon: "wind", value: windLabel,
               detail: model.displayHour?.windSpeed.map { String(format: "%.0f km/h", $0) } ?? "Unavailable")
        metric("Water", icon: "thermometer.medium", value: model.displayHour?.waterTemperature.map { String(format: "%.1f°C", $0) } ?? "—",
               detail: "Sea surface")
    }

    private var windLabel: String {
        guard let hour = model.displayHour, let beach = model.beach else { return "Unavailable" }
        return ForecastEngine.windDescription(hour, beach: beach)
    }

    private func metric(_ title: String, icon: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(title, systemImage: icon).font(.caption2).foregroundStyle(scoreInk.opacity(0.8))
            Text(value).font(.subheadline.weight(.semibold)).fixedSize(horizontal: true, vertical: false)
            Text(detail).font(.caption2).foregroundStyle(scoreInk.opacity(0.9))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var advisorCard: some View {
        SurflyCard {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("AI Surf Advisor").font(.headline)
                        Image(systemName: "sparkles").font(.subheadline)
                            .foregroundStyle(SurflyTheme.forecastTeal).accessibilityHidden(true)
                    }
                    Text(model.advice?.isAI == true ? "Gemini · based on this forecast" : "For your beginner surf session")
                        .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                }
                Spacer(minLength: 0)
                if model.isAdvising {
                    ProgressView().controlSize(.small).accessibilityLabel("Checking AI advice")
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                if let window = model.advice?.window {
                    Label(model.advice?.isAI == true ? "AI-selected window · 2 hr" : "Forecast-based window · 2 hr",
                          systemImage: "sun.max")
                        .font(.subheadline.weight(.medium))
                    Text(window.label).font(.title2.bold()).monospacedDigit()
                        .foregroundStyle(SurflyTheme.deepTeal)
                } else if model.isComparing {
                    Text("Checking forecasts…").font(.subheadline)
                } else {
                    Text("No suitable window found").font(.headline)
                    Text("No complete, favourable two-hour daylight window remains for this day.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)

            if let advice = model.advice, !advice.gear.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Text("What to bring").font(.subheadline.weight(.semibold))
                    ForEach(advice.gear) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: "circle.fill")
                                .font(.system(size: 5)).baselineOffset(3)
                                .foregroundStyle(SurflyTheme.forecastTeal).accessibilityHidden(true)
                            Text(item.label).font(.subheadline)
                        }
                    }
                    Text("Confirm fit and warmth with your instructor.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let error = model.advisorError {
                Divider()
                VStack(alignment: .leading, spacing: 0) {
                    Text(error).font(.caption).foregroundStyle(.secondary)
                    Button { model.updateAdvice() } label: {
                        Label("Retry AI advisor", systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(SurflyTheme.deepTeal)
                            .frame(minHeight: 44)
                    }
                }
            }
        }
        .foregroundStyle(SurflyTheme.darkSlate)
    }

    @ViewBuilder private var nearbyCard: some View {
        if let better = model.betterSpot, let beach = model.beach {
            Button { selection.select(better.beach) } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "mappin.and.ellipse").foregroundStyle(SurflyTheme.accentCoralText)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Better Spot Nearby: \(better.beach.name)").font(.caption.weight(.semibold))
                        Text("\(AppSettings.distance(beach.location.distance(from: better.beach.location), unit: distanceUnit)) from \(beach.name) · a higher Surfing Score in the same window.")
                            .font(.caption)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption)
                }.foregroundStyle(SurflyTheme.darkSlate).padding(14)
                    .background(SurflyTheme.alertCoral, in: RoundedRectangle(cornerRadius: 14))
            }.buttonStyle(.plain)
        } else if model.isComparing {
            Label("Checking nearby beaches…", systemImage: "mappin.and.ellipse")
                .font(.caption).foregroundStyle(SurflyTheme.mutedText)
        }
        if let error = model.comparisonError { Text(error).font(.caption).foregroundStyle(SurflyTheme.mutedText) }
    }

    private var sourcesFooter: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let forecast = model.forecast {
                Text("Retrieved \(ForecastClock.text(forecast.fetchedAt, format: "d MMM · HH:mm", timeZone: model.timeZone)) · \(model.timeZone.identifier)")
            }
            Text("Model forecasts, not beach observations. The Surfing Score is an experimental planning aid. Check local conditions with an instructor.")
            Button("Open-Meteo & model providers · Surfing Score details") { showSources = true }
        }.font(.caption2).foregroundStyle(SurflyTheme.mutedText)
    }

    private func statusCard(title: String, message: String, loading: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if loading { ProgressView().tint(SurflyTheme.forecastTeal) }
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(SurflyTheme.darkSlate)
            Text(message).font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
        }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 22))
    }

}

struct ForecastPrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
            .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 16).padding(.horizontal, 10)
            .background(SurflyTheme.forecastTeal.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ForecastSourcesView: View {
    @Environment(\.dismiss) private var dismiss
    let forecast: BeachForecast?
    var body: some View {
        NavigationStack {
            List {
                Section("Forecast data") {
                    Text("Open-Meteo Marine and Weather APIs. Wave and weather models include ECMWF, DWD, Météo-France, Copernicus Marine and NOAA. Best Match can combine providers; the response does not identify a single model per value.")
                    Link("Marine data and model providers", destination: URL(string: "https://open-meteo.com/en/docs/marine-weather-api")!)
                    Link("Weather data and model providers", destination: URL(string: "https://open-meteo.com/en/docs")!)
                    Link("Data licence · CC BY 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
                    if let forecast {
                        Text(String(format: "Marine grid: %.4f, %.4f. Nearby beaches may share a grid cell.", forecast.marineLatitude, forecast.marineLongitude))
                    }
                    Text("Wave height is significant offshore model height. Body-height labels are approximate; they do not predict the size of breaking waves at this beach. Sea-surface temperature is modelled, not a thermometer reading.")
                }
                Section("Surfing Score · experimental v1") {
                    Text("The Surfing Score estimates how suitable the forecast conditions are for a beginner lesson. It does not assess your ability or certify safety.")
                    Text("For beaches without a verified shore orientation, wind is shown by compass direction and no onshore adjustment is applied. A pin on the map does not verify that a beach is suitable for surfing.")
                    Text("Weighted score: wave height 60%, wind speed 25%, wave period 15%. Onshore wind can reduce the score. Large waves, strong wind/gusts or energetic swell cap it at 25%. Missing required values mean no score.")
                    Text("Display bands: Beginner 75–100 (green), Intermediate 60–74 (yellow), Pro 30–59 (red), Surf not recommended 0–29 (grey).")
                    Text("These are product rules, not a validated probability of safety. Tides, currents, seabed, crowds, beach flags and lifeguard coverage are not evaluated. Local instruction is essential.")
                    Text("A two-hour window needs three consecutive daytime samples, all scoring at least 60, ending before sunset. Nearby suggestions require an improvement of at least 10 points at matching timestamps, within 25 km of the selected beach.")
                }
                Section("AI and privacy") {
                    Text("Gemini via Firebase AI Logic selects only validated time windows and equipment IDs. Forecast measurements and the beach name are sent to Google. Your device location, email and calendar notes are not included in the prompt.")
                    Text("If AI is unavailable, the app clearly labels its local forecast-based suggestion. Wetsuit thickness is a recommendation, not an observed measurement. Board size is left to your instructor.")
                }
            }
                .font(.subheadline).lineSpacing(4)
                .listRowSpacing(8)
                .navigationTitle("Data & methodology")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

#Preview {
    // No fabricated forecast fixtures. The initial view contains only the empty/loading state.
    MainTabView().modelContainer(for: [SurfLesson.self, PoseAnalysisRecord.self], inMemory: true)
}
