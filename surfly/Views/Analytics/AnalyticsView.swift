import SwiftUI
import SwiftData
import Charts

struct AnalyticsView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @Query(sort: \SurfLesson.start, order: .reverse) private var allLessons: [SurfLesson]
    @Query(sort: \PoseAnalysisRecord.completedAt, order: .reverse) private var allPoseAnalyses: [PoseAnalysisRecord]

    private var completed: [SurfLesson] {
        allLessons.filter { $0.ownerID == auth.userID && $0.isCompleted }
            .sorted { ($0.actualStart ?? .distantPast) > ($1.actualStart ?? .distantPast) }
    }
    private var summary: ProgressSummary { ProgressSummary(lessons: allLessons, ownerID: auth.userID ?? "") }
    private var poseAnalyses: [PoseAnalysisRecord] {
        guard let owner = auth.userID else { return [] }
        return allPoseAnalyses.filter { $0.ownerID == owner }
    }
    private var scoredAnalyses: [PoseAnalysisRecord] { poseAnalyses.filter { $0.estimatedScore != nil } }
    private var trendEligibleAnalyses: [PoseAnalysisRecord] {
        scoredAnalyses.filter { $0.usableFrameRatio >= 0.55 }
    }
    private var hasMixedScoringMethods: Bool { Set(poseAnalyses.map(\.algorithmVersion)).count > 1 }
    private var bestPoseScore: Int? {
        guard let version = poseAnalyses.first?.algorithmVersion else { return nil }
        return trendEligibleAnalyses.filter { $0.algorithmVersion == version }
            .compactMap(\.estimatedScore).max()
    }
    private var comparableAnalyses: [PoseAnalysisRecord] {
        guard let version = poseAnalyses.first?.algorithmVersion,
              let latest = trendEligibleAnalyses.first(where: { $0.algorithmVersion == version }) else { return [] }
        let movementIDs = Set(latest.checks.filter { $0.status != .unavailable }.map(\.id))
        return trendEligibleAnalyses.filter {
            $0.algorithmVersion == latest.algorithmVersion &&
            Set($0.checks.filter { $0.status != .unavailable }.map(\.id)) == movementIDs
        }.sorted { $0.completedAt < $1.completedAt }
    }
    private var weeks: [WaterWeek] {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let current = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return (-7...0).compactMap { offset in
            guard let start = calendar.date(byAdding: .weekOfYear, value: offset, to: current),
                  let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else { return nil }
            let minutes = completed.filter {
                guard let date = $0.actualStart else { return false }
                return date >= start && date < end
            }.reduce(0) { $0 + ($1.waterMinutes ?? 0) }
            return WaterWeek(start: start, hours: Double(minutes) / 60)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SurflyPageHeader(eyebrow: "Your progress", title: "My Surf Journey")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                        stat("Total Classes", value: summary.totalClasses.formatted(), unit: "completed", icon: "graduationcap")
                        stat("Time in Water", value: (Double(summary.waterMinutes) / 60).formatted(.number.precision(.fractionLength(1))), unit: summary.waterMinutes == 60 ? "hour logged" : "hours logged", icon: "stopwatch")
                        stat("Current Streak", value: summary.currentStreak.formatted(), unit: summary.currentStreak == 1 ? "week" : "weeks", icon: "flame")
                    }
                    Text("All-time totals from sessions you confirmed. A streak counts consecutive Monday–Sunday weeks; it stays active until the end of the following week.")
                        .font(.caption2).foregroundStyle(SurflyTheme.mutedText)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Time in Water").font(.headline)
                        Text("Your last eight weeks · hours logged").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                        if completed.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "chart.xyaxis.line").font(.largeTitle).foregroundStyle(SurflyTheme.forecastTeal)
                                Text("Your journey starts with your first session").font(.subheadline.weight(.semibold))
                                Text("Open a lesson in My Schedule and log your actual time in the water.").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                            }.multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 28)
                        } else {
                            Chart(weeks) { week in
                                BarMark(x: .value("Week starting", week.start, unit: .weekOfYear), y: .value("Hours", week.hours))
                                    .foregroundStyle(SurflyTheme.forecastTeal.gradient).cornerRadius(5)
                            }
                            .chartXAxis { AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)) } }
                            .chartYAxisLabel("Hours")
                            .chartYScale(domain: 0...max(1, (weeks.map(\.hours).max() ?? 0) * 1.15))
                            .frame(height: 190)
                            .accessibilityLabel("Weekly time in water from completed sessions")
                        }
                    }
                    poseProgressSection
                    HStack {
                        Text("Session History").font(.title3.weight(.bold))
                        Spacer()
                        Text("Completed sessions").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    }
                    if completed.isEmpty {
                        Text("No completed sessions yet.").font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                    }
                    ForEach(completed) { lesson in
                        NavigationLink { LessonDetailView(lesson: lesson) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "map").font(.title2).foregroundStyle(SurflyTheme.forecastTeal)
                                    .frame(width: 54, height: 54).background(SurflyTheme.softMint, in: RoundedRectangle(cornerRadius: 14))
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(lesson.beachName).font(.subheadline.weight(.semibold))
                                    Text("\(lesson.waterMinutes ?? 0) min in the water").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                                }
                                Spacer()
                                if let date = lesson.actualStart {
                                    Text(ForecastClock.text(date, format: "d MMM yyyy", timeZone: lesson.beach.timeZone))
                                        .font(.caption2).foregroundStyle(SurflyTheme.mutedText)
                                }
                                Image(systemName: "chevron.right").font(.caption)
                            }.padding(.vertical, 5)
                        }.buttonStyle(.plain)
                        Divider()
                    }
                    if let name = summary.mostVisited {
                        SurflyCard(color: SurflyTheme.warmSand) {
                            HStack(spacing: 14) {
                                Image(systemName: "water.waves").font(.largeTitle).foregroundStyle(SurflyTheme.forecastTeal)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("MOST SURFED SPOT").font(.caption2.weight(.bold)).foregroundStyle(SurflyTheme.mutedText)
                                    Text(name).font(.headline)
                                    Text("\(summary.mostVisitedCount.formatted()) completed \(summary.mostVisitedCount == 1 ? "session" : "sessions")").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                                }
                            }
                        }
                    }
                }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .withTabBarClearance()
            .background(SurflyTheme.background).foregroundStyle(SurflyTheme.darkSlate)
            .toolbar(.hidden, for: .navigationBar)
        }.tint(SurflyTheme.forecastTeal)
    }

    private var poseProgressSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pose & Pop-up Evolution").font(.title3.weight(.bold))
            if poseAnalyses.isEmpty {
                Text("Complete a video analysis in AI Coach to start tracking your pop-up assessments.")
                    .font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
            } else {
                HStack(spacing: 0) {
                    poseMetric("Latest", value: poseAnalyses.first?.estimatedScore.map { "\($0)%" } ?? "Unscored")
                    poseMetric(hasMixedScoringMethods ? "Best¹" : "Best", value: bestPoseScore.map { "\($0)%" } ?? "—")
                    poseMetric("Analyses", value: poseAnalyses.count.formatted())
                }
                if hasMixedScoringMethods {
                    Text("¹ Best and chart use one scoring method. Older results stay in your history with their original scores.")
                        .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                }
                if scoredAnalyses.contains(where: { $0.usableFrameRatio < 0.55 }) {
                    Text("Analyses with limited body tracking remain in history but are excluded from Best and the chart.")
                        .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                }
                if comparableAnalyses.count == 1 {
                    Text("One scored analysis so far. More comparable analyses are needed to show progression.")
                        .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                } else if comparableAnalyses.count > 1 {
                    let sameDay = comparableAnalyses.first.map { first in
                        comparableAnalyses.allSatisfy { Calendar.current.isDate($0.completedAt, inSameDayAs: first.completedAt) }
                    } ?? false
                    let shortPeriod = comparableAnalyses.first.flatMap { first in
                        comparableAnalyses.last.map { $0.completedAt.timeIntervalSince(first.completedAt) <= 48 * 3600 }
                    } ?? false
                    if shortPeriod, let first = comparableAnalyses.first?.completedAt, let last = comparableAnalyses.last?.completedAt {
                        Text(sameDay ? first.formatted(date: .abbreviated, time: .omitted)
                             : "\(first.formatted(date: .abbreviated, time: .omitted)) – \(last.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    }
                    Chart(comparableAnalyses) { record in
                        LineMark(x: .value("Date", record.completedAt), y: .value("Estimated score", record.estimatedScore ?? 0))
                            .foregroundStyle(SurflyTheme.forecastTeal)
                        PointMark(x: .value("Date", record.completedAt), y: .value("Estimated score", record.estimatedScore ?? 0))
                            .foregroundStyle(SurflyTheme.forecastTeal)
                    }
                    .chartYScale(domain: 0...100)
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 3)) {
                            AxisGridLine()
                            if sameDay {
                                AxisValueLabel(format: .dateTime.hour().minute())
                            } else if shortPeriod {
                                AxisValueLabel(format: .dateTime.day().month(.abbreviated).hour().minute())
                            } else {
                                AxisValueLabel(format: .dateTime.day().month(.abbreviated).year())
                            }
                        }
                    }
                    .chartYAxisLabel("Estimated score (%)")
                    .frame(height: 170)
                    .accessibilityLabel("Estimated score progression for comparable surf pop-up analyses")
                }
                HStack {
                    Text("Analysis history").font(.headline)
                    Spacer()
                    Text("Newest first").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                }
                ForEach(poseAnalyses) { record in
                    NavigationLink { PoseAnalysisDetailView(record: record) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(record.estimatedScore.map { "Estimated score · \($0)%" } ?? "Not scored")
                                    .font(.subheadline.weight(.semibold))
                                Text(record.completedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }.padding(.vertical, 6)
                    }.buttonStyle(.plain)
                    if record.id != poseAnalyses.last?.id { Divider() }
                }
            }
        }
    }

    private func poseMetric(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(SurflyTheme.mutedText)
            Text(value).font(.headline).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stat(_ title: String, value: String, unit: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).foregroundStyle(SurflyTheme.forecastTeal)
            Text(title).font(.caption2).foregroundStyle(SurflyTheme.mutedText)
            Text(value).font(.title2.weight(.bold)).monospacedDigit()
            Text(unit).font(.caption2).foregroundStyle(SurflyTheme.mutedText)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
    }
}

private struct WaterWeek: Identifiable {
    var id: Date { start }
    let start: Date
    let hours: Double
}

private struct PoseAnalysisDetailView: View {
    let record: PoseAnalysisRecord

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Pop-up analysis").font(.title2.bold())
                Text(record.completedAt.formatted(date: .long, time: .shortened))
                    .font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                Text(record.estimatedScore.map { "Estimated score · \($0)%" } ?? "Not scored · insufficient movement data")
                    .font(.title3.weight(.semibold))
                Text("\(record.stance?.title ?? "Stance unavailable") · \(record.clipDuration.formatted(.number.precision(.fractionLength(1))))s analysed of \(record.videoDuration.formatted(.number.precision(.fractionLength(1))))s")
                    .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                Text("Body tracking in \(Int((record.usableFrameRatio * 100).rounded()))% of sampled frames")
                    .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                if let bestScore = record.bestFrameScore, let offset = record.bestFrameOffsetSeconds {
                    Text("Best frame · \(bestScore)% at \(offset.formatted(.number.precision(.fractionLength(1))))s into the clip")
                        .font(.subheadline.weight(.semibold))
                    if let frameCount = record.assessedFrameCount {
                        Text("\(frameCount) usable frames assessed")
                            .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    }
                }
                Text(record.coachingFeedback).font(.body).lineSpacing(3)
                Text("Movement assessments").font(.headline)
                ForEach(record.checks) { check in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(check.title).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(check.status == .poor ? "Review" : check.status == .unavailable ? "Not assessed" : check.status.rawValue.capitalized)
                                .font(.caption.weight(.medium))
                        }
                        Text(check.detail).font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                    }
                    Divider()
                }
                Text("Scoring method \(record.algorithmVersion)")
                    .font(.caption2).foregroundStyle(SurflyTheme.mutedText)
            }
            .padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity, alignment: .leading)
        }
        .withTabBarClearance()
        .background(SurflyTheme.background).foregroundStyle(SurflyTheme.darkSlate)
        .navigationTitle("Analysis details").navigationBarTitleDisplayMode(.inline)
    }
}
