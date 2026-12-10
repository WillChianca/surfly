import SwiftUI
import SwiftData
import EventKit

struct MyScheduleView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @EnvironmentObject private var selection: BeachSelectionStore
    @EnvironmentObject private var calendar: LessonCalendarService
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \SurfLesson.start) private var allLessons: [SurfLesson]
    @State private var selectedDate = Date()
    @State private var showBeachPicker = false
    @State private var draftBeach: SurfBeach?
    @State private var pendingBeach: SurfBeach?
    @State private var showImport = false
    @State private var error: String?
    @State private var connecting = false

    private var lessons: [SurfLesson] { allLessons.filter { $0.ownerID == auth.userID && $0.status != "cancelled" } }
    private var dayLessons: [SurfLesson] { lessons.filter { Calendar.current.isDate($0.start, inSameDayAs: selectedDate) } }
    private var upcoming: [SurfLesson] {
        lessons.filter { candidate in
            candidate.status == "planned" && candidate.end > Date() && !dayLessons.contains { $0.id == candidate.id }
        }
    }
    private var readyToLog: [SurfLesson] { Array(lessons.filter { $0.status == "planned" && $0.end <= Date() }.reversed()) }
    private var week: [Date] {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let start = calendar.dateInterval(of: .weekOfYear, for: selectedDate)?.start ?? selectedDate
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SurflyPageHeader(eyebrow: "Plan ahead", title: "My Schedule")
                    HStack {
                        Button { moveWeek(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                        Spacer()
                        Text(selectedDate.formatted(.dateTime.month(.wide).year())).font(.subheadline.weight(.semibold))
                        Spacer()
                        Button { moveWeek(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(week, id: \.self) { day in
                                let chosen = Calendar.current.isDate(day, inSameDayAs: selectedDate)
                                Button { selectedDate = day } label: {
                                    VStack(spacing: 5) {
                                        Text(day.formatted(.dateTime.weekday(.abbreviated))).font(.caption2)
                                        Text(day.formatted(.dateTime.day())).font(.headline)
                                        Circle().fill(lessons.contains { Calendar.current.isDate($0.start, inSameDayAs: day) } ? SurflyTheme.accentCoralText : .clear)
                                            .frame(width: 4, height: 4)
                                    }.frame(width: 48, height: 68).foregroundStyle(chosen ? .white : SurflyTheme.darkSlate)
                                        .background(chosen ? SurflyTheme.forecastTeal : .white, in: RoundedRectangle(cornerRadius: 16))
                                }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
                            }
                        }
                    }
                    Text("Calendar days shown in \(TimeZone.current.identifier). Each lesson shows its beach time.")
                        .font(.caption2).foregroundStyle(SurflyTheme.mutedText)
                    if dayLessons.isEmpty {
                        SurflyCard {
                            Label("A little space for the ocean", systemImage: "sun.horizon")
                                .font(.headline)
                            Text("No lessons on this day. Choose another date or schedule a lesson.")
                                .font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                        }
                    } else {
                        ForEach(dayLessons) { lesson in
                            NavigationLink { LessonDetailView(lesson: lesson) } label: { LessonSummaryCard(lesson: lesson) }.buttonStyle(.plain)
                        }
                    }
                    Button { showBeachPicker = true } label: { Label("Schedule another lesson", systemImage: "calendar.badge.plus") }
                        .buttonStyle(ForecastPrimaryButton())
                    if !upcoming.isEmpty {
                        Text("Upcoming lessons").font(.title3.weight(.bold))
                        ForEach(upcoming) { lesson in
                            NavigationLink { LessonDetailView(lesson: lesson) } label: { LessonSummaryCard(lesson: lesson) }.buttonStyle(.plain)
                        }
                    }
                    if !readyToLog.isEmpty {
                        Text("Ready to log").font(.title3.weight(.bold))
                        Text("Confirm which lessons you attended to update your progress.").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                        ForEach(readyToLog) { lesson in
                            NavigationLink { LessonDetailView(lesson: lesson) } label: { LessonSummaryCard(lesson: lesson) }.buttonStyle(.plain)
                        }
                    }
                    SurflyCard(color: SurflyTheme.warmSand) {
                        Label("Apple Calendar", systemImage: "calendar").font(.headline)
                        Text(calendar.hasFullAccess ? "Linked lessons refresh when Calendar changes." : "Connect to read changes and import surf lessons. Your local schedule works without Calendar access.")
                            .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                        if !calendar.hasFullAccess {
                            Text("Access: \(calendar.authorizationDescription). \(calendar.settingsGuidance)")
                                .font(.caption2).foregroundStyle(SurflyTheme.mutedText)
                        }
                        if calendar.hasFullAccess {
                            Button("Import existing surf lessons") { showImport = true }
                            Button("Refresh linked lessons") { refreshCalendar() }
                        } else {
                            Button(connecting ? "Connecting…" : "Connect Calendar") {
                                Task {
                                    connecting = true
                                    if await calendar.connect() { refreshCalendar() }
                                    connecting = false
                                }
                            }.disabled(connecting)
                        }
                        if let error = error ?? calendar.error { Text(error).font(.caption).foregroundStyle(SurflyTheme.accentCoralText) }
                    }
                }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .withTabBarClearance()
            .background(SurflyTheme.background).foregroundStyle(SurflyTheme.darkSlate)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showBeachPicker, onDismiss: { draftBeach = pendingBeach; pendingBeach = nil }) {
                BeachSearchView(onSelect: { pendingBeach = $0 })
            }
            .sheet(item: $draftBeach) { beach in
                LessonScheduleView(beach: beach, day: selectedDate, advice: nil, forecast: nil) { refreshCalendar() }
            }
            .sheet(isPresented: $showImport) { CalendarImportView(existing: allLessons) }
            .onAppear { refreshCalendar() }
            .task(id: (auth.userID ?? "") + allLessons.map { "\($0.id):\($0.latitude):\($0.longitude)" }.joined()) {
                await repairLessonTimeZones()
            }
            .onChange(of: scenePhase) { _, phase in if phase == .active { refreshCalendar() } }
            .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in refreshCalendar() }
            .refreshable { refreshCalendar() }
        }.tint(SurflyTheme.forecastTeal)
    }

    private func moveWeek(_ value: Int) { selectedDate = Calendar.current.date(byAdding: .weekOfYear, value: value, to: selectedDate) ?? selectedDate }
    private func repairLessonTimeZones() async {
        guard let owner = auth.userID else { return }
        for lesson in allLessons where lesson.ownerID == owner && lesson.timeZoneVerifiedAt == nil {
            let beach = lesson.beach
            do {
                let zone = try await BeachTimeZoneService.shared.resolve(beach)
                guard !Task.isCancelled, auth.userID == owner,
                      lesson.latitude == beach.latitude, lesson.longitude == beach.longitude else { return }
                lesson.applyVerifiedTimeZone(zone)
                try context.save()
            } catch {
                if !Task.isCancelled { 	self.error = "Some beach timezones could not be verified. Open Schedule again when connected." }
            }
        }
    }
    private func refreshCalendar() {
        guard let owner = auth.userID else { return }
        calendar.reconcile(allLessons, ownerID: owner)
        do { if context.hasChanges { try context.save() }; error = nil }
        catch { context.rollback(); self.error = "Calendar changes could not be saved locally." }
    }
}

struct LessonSummaryCard: View {
    let lesson: SurfLesson
    var showsDisclosure = true
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 4) {
                Text(lesson.timeZoneVerifiedAt == nil ? "—" : ForecastClock.text(lesson.start, format: "d", timeZone: lesson.beach.timeZone)).font(.largeTitle.weight(.bold))
                Text(lesson.timeZoneVerifiedAt == nil ? "LOCAL" : ForecastClock.text(lesson.start, format: "MMM", timeZone: lesson.beach.timeZone).uppercased()).font(.caption.weight(.bold))
            }.frame(width: 58).padding(.vertical, 8)
                .foregroundStyle(SurflyTheme.deepTeal)
                .background(SurflyTheme.softMint, in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 6) {
                Text(lesson.status == "cancelled" ? "Cancelled" : lesson.isCompleted ? "Completed" : lesson.start <= Date() ? "Session to log" : "Planned lesson")
                    .font(.caption.weight(.semibold)).foregroundStyle(SurflyTheme.deepTeal)
                Text(lesson.timeZoneVerifiedAt == nil ? "Checking lesson time…" : lesson.timeLabel)
                    .font(.title3.weight(.semibold)).monospacedDigit()
                Text(lesson.beachName).font(.subheadline.weight(.medium))
                Text(lesson.title).font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                Text(lesson.timeZoneVerifiedAt == nil ? "Verifying beach local time…" : BeachTimeZoneService.label(lesson.beach.timeZone, at: lesson.start))
                    .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                if lesson.timeZoneNotice != nil { Text("Local time corrected · review lesson").font(.caption.weight(.semibold)) }
                Text(lesson.calendarSyncMessage != nil ? "Calendar needs attention" : lesson.calendarExported ? "Synced to Calendar" : "Saved on this device")
                    .font(.caption).foregroundStyle(SurflyTheme.mutedText)
            }
            Spacer(minLength: 0)
            if showsDisclosure {
                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    .foregroundStyle(SurflyTheme.mutedText).accessibilityHidden(true)
            }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(SurflyTheme.darkSlate)
            .background(.white, in: RoundedRectangle(cornerRadius: 22))
    }
}

private struct CalendarImportView: View {
    @EnvironmentObject private var calendar: LessonCalendarService
    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let existing: [SurfLesson]
    @State private var events: [EKEvent] = []
    @State private var error: String?
    var body: some View {
        NavigationStack {
            List {
                Text("Choose a surf event to add to this account. Only events with a mapped location are shown, from the past year and next year. Imported events remain planned until you confirm attendance.")
                    .font(.caption).foregroundStyle(.secondary)
                if events.isEmpty { Text("No unlinked surf lessons found.") }
                ForEach(events, id: \.calendarItemIdentifier) { event in
                    Button {
                        guard let owner = auth.userID, let point = event.structuredLocation?.geoLocation else { return }
                        let beach = SurfBeach(id: BeachDiscoveryService.identifier(latitude: point.coordinate.latitude, longitude: point.coordinate.longitude),
                                              name: event.structuredLocation?.title ?? "Calendar beach", region: "",
                                              latitude: point.coordinate.latitude, longitude: point.coordinate.longitude,
                                              seawardBearing: nil, timeZoneIdentifier: nil,
                                              source: "Imported calendar location")
                        let lesson = SurfLesson(ownerID: owner, beach: beach, start: event.startDate, end: event.endDate,
                                                notes: event.notes ?? "", reminderMinutes: -1)
                        lesson.calendarExported = true
                        lesson.calendarEventID = event.eventIdentifier
                        lesson.timeZoneVerifiedAt = nil
                        context.insert(lesson)
                        do { try context.save(); dismiss() }
                        catch { context.rollback(); self.error = "Could not import the lesson." }
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(event.title ?? "Surf lesson").font(.headline)
                            Text(event.startDate.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                            Text(event.structuredLocation?.title ?? "").font(.caption)
                        }
                    }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("Import surf lessons")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onAppear {
                events = calendar.importCandidates(from: Date().addingTimeInterval(-365 * 86400), to: Date().addingTimeInterval(365 * 86400), existing: existing)
            }
        }
    }
}
