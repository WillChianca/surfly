import AVFoundation
import AVKit
import Combine
import PhotosUI
import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct PoseCoachView: View {
    let isActive: Bool
    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var stage: Stage = .tutorial
    @State private var stance: SurfStance?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var videoLoadRequestID = UUID()
    @State private var preparationMessage = ""
    @State private var videoURL: URL?
    @State private var videoDuration: Double = 0
    @State private var player: AVPlayer?
    @State private var previewFrames: [PoseVideoFrame] = []
    @State private var previewTask: Task<Void, Never>?
    @State private var previewLoading = false
    @State private var previewAttempted = false
    @State private var previewRequestID = UUID()
    @State private var previewStart: Double?
    @State private var previewEnd: Double?
    @State private var analysisFrames: [PoseVideoFrame] = []
    @State private var analysis: PoseAnalysisResult?
    @State private var coachNote: String?
    @State private var completedAnalysisID: UUID?
    @State private var analysisOwnerID: String?
    @State private var historyRevision = 0
    @State private var analysisStance: SurfStance?
    @State private var saveMessage: String?
    @State private var saveTask: Task<Void, Never>?
    @State private var trimStart: Double = 0
    @State private var trimEnd: Double = 0
    @State private var progress = 0.0
    @State private var progressMessage = ""
    @State private var isSavingStance = false
    @State private var isPlayingPreview = false
    @State private var showCamera = false
    @State private var errorMessage: String?

    @State private var landmarker = PoseLandmarkerService()
    private let scorer = PoseScoringService()
    private let feedback = PoseFeedbackService()
    private let clock = Timer.publish(every: 0.12, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            Group {
                switch stage {
                case .tutorial: tutorialScreen
                case .preparing: processingScreen(title: "Video selected", subtitle: preparationMessage)
                case .review: reviewScreen
                case .analyzing: processingScreen(title: "Analysing your pop-up", subtitle: progressMessage)
                case .results: resultsScreen
                }
            }
            .background(SurflyTheme.background.ignoresSafeArea())
            .navigationTitle("AI Pose Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if stage != .tutorial {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Back") { returnToTutorial() }
                    }
                }
            }
            .tint(SurflyTheme.primaryTeal)
            .fullScreenCover(isPresented: $showCamera) {
                PoseCameraPicker { picked in
                    showCamera = false
                    guard let picked else { return }
                    let requestID = beginVideoPreparation("Preparing your recording…")
                    Task { await loadVideo(picked, copyToAppStorage: true, requestID: requestID) }
                }.ignoresSafeArea()
            }
            .task {
                if stance == nil { stance = auth.surfStance }
            }
            .task(id: selectedPhoto) {
                guard let selectedPhoto else { return }
                let requestID = beginVideoPreparation("Importing your video. Videos stored in iCloud may take a little longer…")
                do {
                    guard let video = try await selectedPhoto.loadTransferable(type: PoseVideoTransfer.self) else {
                        throw PoseCoachError.invalidVideo
                    }
                    await loadVideo(video.url, copyToAppStorage: false, requestID: requestID)
                } catch {
                    if videoLoadRequestID == requestID {
                        stage = .tutorial
                        if !Task.isCancelled { self.errorMessage = error.localizedDescription }
                    }
                }
                if videoLoadRequestID == requestID { self.selectedPhoto = nil }
            }
            .onChange(of: auth.surfStance) { _, value in
                if stance == nil { stance = value }
            }
            .onChange(of: auth.userID) { _, _ in
                saveTask?.cancel()
                resetForNewVideo()
                stance = auth.surfStance
            }
            .onChange(of: isActive) { _, active in
                if active, stage == .review, previewFrames.isEmpty, !previewLoading {
                    refreshPreviewLandmarks()
                } else if !active {
                    previewTask?.cancel()
                    previewRequestID = UUID()
                    previewLoading = false
                }
            }
            .onReceive(clock) { _ in
                guard isActive, isPlayingPreview, let player else { return }
                let current = player.currentTime().seconds
                if current.isFinite, current >= trimEnd {
                    player.pause()
                    player.seek(to: CMTime(seconds: trimStart, preferredTimescale: 600))
                    isPlayingPreview = false
                }
            }
            .onDisappear {
                if auth.accountDeletionPending { resetForNewVideo() }
                player?.pause()
                previewTask?.cancel()
                previewRequestID = UUID()
                previewLoading = false
                if stage == .analyzing || stage == .preparing { saveTask?.cancel() }
            }
            .alert("Couldn’t prepare the video", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "Try another video.")
            }
        }
    }

    private var tutorialScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TakeoffGuideAnimation(isActive: isActive && scenePhase == .active)
                    .frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 22))

                VStack(alignment: .leading, spacing: 8) {
                    Text("Film your pop-up from the side")
                        .font(.title2.bold()).foregroundStyle(SurflyTheme.darkSlate)
                    Text("Keep the phone steady and your whole body in frame, from lying down to standing up.")
                        .font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                }

                stancePicker

                choiceLayout {
                    Button {
                        guard stance != nil else { return }
                        guard UIImagePickerController.isSourceTypeAvailable(.camera),
                              UIImagePickerController.availableMediaTypes(for: .camera)?.contains(UTType.movie.identifier) == true else {
                            errorMessage = PoseCoachError.cameraUnavailable.localizedDescription
                            return
                        }
                        showCamera = true
                    } label: {
                        Label("Record video", systemImage: "video.fill")
                    }

                    PhotosPicker(selection: $selectedPhoto, matching: .videos, photoLibrary: .shared()) {
                        Label("Choose video", systemImage: "photo.on.rectangle")
                    }
                }
                .buttonStyle(ForecastPrimaryButton())
                .disabled(!canChooseVideo)
                .opacity(canChooseVideo ? 1 : 0.55)

                Text("Use a video up to 1 minute long, then select up to 10 seconds to analyse. The video stays on this iPhone.")
                    .font(.caption).foregroundStyle(SurflyTheme.mutedText)

                SurflyCard {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Camera angle", systemImage: "figure.stand")
                            .font(.headline).foregroundStyle(SurflyTheme.darkSlate)
                        Text("Avoid filming head-on. A side view helps the Coach track your torso, knees and final stance.")
                            .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Framing and light", systemImage: "viewfinder")
                            .font(.headline).foregroundStyle(SurflyTheme.darkSlate)
                        Text("Use good lighting and leave space above your head and below your feet.")
                            .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .withTabBarClearance()
    }

    private var canChooseVideo: Bool { auth.profileReady && stance != nil && !isSavingStance }

    private var choiceLayout: AnyLayout {
        textSize >= .xLarge ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    }

    private var stancePicker: some View {
        SurflyCard {
            HStack {
                Text("Which foot goes forward?").font(.headline).foregroundStyle(SurflyTheme.darkSlate)
                Spacer()
                if isSavingStance { ProgressView() }
            }
            if auth.profileReady {
                choiceLayout {
                    ForEach(SurfStance.allCases) { option in
                        Button {
                            stance = option
                            guard auth.surfStance != option else { return }
                            isSavingStance = true
                            Task {
                                let saved = await auth.saveSurfStance(option)
                                isSavingStance = false
                                if !saved {
                                    stance = auth.surfStance
                                    errorMessage = auth.errorMessage ?? "Couldn’t save your stance."
                                }
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: option.symbol)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.title).font(.subheadline.weight(.semibold))
                                    Text(option == .regular ? "Left foot" : "Right foot").font(.caption2)
                                }
                                Spacer(minLength: 0)
                                if stance == option { Image(systemName: "checkmark.circle.fill") }
                            }
                            .foregroundStyle(SurflyTheme.darkSlate)
                            .padding(11)
                            .background(stance == option ? SurflyTheme.softMint : .white, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(stance == option ? SurflyTheme.forecastTeal : SurflyTheme.cardBorder))
                        }
                        .buttonStyle(.plain)
                        .disabled(isSavingStance)
                        .accessibilityAddTraits(stance == option ? .isSelected : [])
                    }
                }
            } else if auth.profileLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Loading your profile…").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(auth.profileMessage ?? "Couldn’t load your profile.")
                        .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    Button("Try again") {
                        Task { await auth.reloadProfile() }
                    }
                    .font(.caption.weight(.semibold))
                }
            }
        }
    }

    private var reviewScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Review your clip")
                    .font(.title2.bold()).foregroundStyle(SurflyTheme.darkSlate)
                Text("Choose a short section that shows your full pop-up. Body points update when you finish adjusting it.")
                    .font(.subheadline).foregroundStyle(SurflyTheme.mutedText)

                if let player {
                    PoseVideoPreview(player: player, frames: previewFrames,
                                     frameAssessments: nil, isActive: isActive)
                        .frame(height: 245)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .overlay(alignment: .topLeading) {
                            Label(previewOverlayLabel, systemImage: "figure.stand")
                                .font(.caption.weight(.semibold)).padding(8)
                                .background(.black.opacity(0.65), in: Capsule()).foregroundStyle(.white)
                                .padding(10)
                        }
                    Button {
                        if isPlayingPreview { player.pause(); isPlayingPreview = false }
                        else {
                            player.seek(to: CMTime(seconds: trimStart, preferredTimescale: 600))
                            player.play(); isPlayingPreview = true
                        }
                    } label: {
                        Label(isPlayingPreview ? "Pause clip" : "Play clip", systemImage: isPlayingPreview ? "pause.fill" : "play.fill")
                    }.buttonStyle(.bordered)
                    if previewLoading { ProgressView("Updating body points…").font(.caption) }
                    else if !previewFrames.contains(where: { !$0.landmarks.isEmpty }) {
                        Text(previewAttempted ? "No body points for this moment. Choose another section or analyse the clip anyway." : "Finish adjusting the clip to update body points.")
                            .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    }
                }

                SurflyCard {
                    Text("Choose your clip").font(.headline).foregroundStyle(SurflyTheme.darkSlate)
                    Text("Pick where the pop-up begins, then choose up to 10 seconds to analyse.")
                        .font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                    HStack {
                        Text("Start at").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(timeLabel(trimStart)).font(.subheadline.monospacedDigit()).foregroundStyle(SurflyTheme.darkSlate)
                    }
                    Slider(value: $trimStart, in: startRange) { editing in
                        if editing { stopPreviewForEditing() }
                        else { refreshPreviewLandmarks() }
                    }
                    .tint(SurflyTheme.forecastTeal)
                    .accessibilityLabel("Clip start time")
                    .onChange(of: trimStart) { oldValue, value in
                        let previousLength = max(0.25, trimEnd - oldValue)
                        trimEnd = min(videoDuration, value + min(previousLength, PoseVideoStore.maximumAnalysisDuration))
                        if !isPlayingPreview {
                            player?.seek(to: CMTime(seconds: value, preferredTimescale: 600))
                        }
                    }
                    HStack {
                        Text("Analyse for").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(timeLabel(max(0, trimEnd - trimStart))).font(.subheadline.monospacedDigit()).foregroundStyle(SurflyTheme.darkSlate)
                    }
                    Slider(value: $trimEnd, in: endRange) { editing in
                        if editing { stopPreviewForEditing() }
                        else { refreshPreviewLandmarks() }
                    }
                    .tint(SurflyTheme.forecastTeal)
                    .accessibilityLabel("Clip duration")
                    .accessibilityValue(timeLabel(max(0, trimEnd - trimStart)))
                    Text("Your selected moment: \(timeLabel(trimStart)) – \(timeLabel(trimEnd))")
                        .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                }

                Button {
                    saveTask?.cancel()
                    saveTask = Task { await startAnalysis() }
                } label: {
                    Label("Analyse clip", systemImage: "sparkles")
                        .frame(maxWidth: .infinity).padding(.vertical, 15)
                }
                .buttonStyle(ForecastPrimaryButton())
                .disabled(trimEnd <= trimStart || trimEnd - trimStart > PoseVideoStore.maximumAnalysisDuration + 0.01)

                Button("Choose another video", systemImage: "arrow.uturn.backward") { returnToTutorial() }
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
            }
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .withTabBarClearance()
        .onAppear {
            player?.pause()
            player?.seek(to: CMTime(seconds: trimStart, preferredTimescale: 600))
            if previewFrames.isEmpty && !previewLoading { refreshPreviewLandmarks() }
        }
    }

    private var startRange: ClosedRange<Double> { 0...max(0, videoDuration - 0.25) }
    private var endRange: ClosedRange<Double> {
        let lower = min(videoDuration, trimStart + 0.25)
        return lower...max(lower, min(videoDuration, trimStart + PoseVideoStore.maximumAnalysisDuration))
    }

    private var previewOverlayLabel: String {
        if previewLoading { return "Tracking this clip…" }
        if previewFrames.contains(where: { !$0.landmarks.isEmpty }) { return "Body points preview" }
        return previewAttempted ? "Body points unavailable" : "Adjust clip to preview points"
    }

    private var resultsScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Pop-up results").font(.title2.bold())
                    Text("Estimates are based on the movements visible in your video.").font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                }
                .foregroundStyle(SurflyTheme.darkSlate)

                if let player {
                    PoseVideoPreview(player: player, frames: analysisFrames,
                                     frameAssessments: analysis?.frameAssessments ?? [],
                                     isActive: isActive)
                        .frame(height: 245)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .overlay(alignment: .topLeading) {
                            Label("Green · Good   Yellow · Improve   Red · Review",
                                  systemImage: "circle.lefthalf.filled")
                                .font(.caption2.weight(.semibold)).padding(8)
                                .background(.black.opacity(0.68), in: Capsule()).foregroundStyle(.white)
                                .padding(10)
                        }
                    Button {
                        if isPlayingPreview { player.pause(); isPlayingPreview = false }
                        else {
                            player.seek(to: CMTime(seconds: trimStart, preferredTimescale: 600))
                            player.play(); isPlayingPreview = true
                        }
                    } label: {
                        Label(isPlayingPreview ? "Pause replay" : "Play analysis", systemImage: isPlayingPreview ? "pause.fill" : "play.fill")
                    }.buttonStyle(.bordered)
                    if let bestTime = analysis?.bestFrameTimeSeconds {
                        Button("Show best frame") {
                            player.pause()
                            isPlayingPreview = false
                            player.seek(to: CMTime(seconds: bestTime, preferredTimescale: 600))
                        }.buttonStyle(.bordered)
                    }
                }

                SurflyCard {
                    HStack(alignment: .center, spacing: 18) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Estimated clip score").font(.headline)
                            Text("Coaches have yet to validate this scoring method.").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                        }
                        Spacer()
                        if let score = analysis?.score {
                            Text("\(score)%").font(.system(size: 40, weight: .bold, design: .rounded)).foregroundStyle(scoreColor(score))
                        } else {
                            Text("—").font(.system(size: 40, weight: .bold, design: .rounded)).foregroundStyle(SurflyTheme.mutedText)
                        }
                    }
                    if analysis?.score == nil {
                        Text("We couldn’t calculate a reliable clip score. Keep your full body visible for more of the selected clip.")
                            .font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                    } else if let bestScore = analysis?.bestFrameScore,
                              let bestTime = analysis?.bestFrameTimeSeconds {
                        Text("Best frame · \(bestScore)% at \(timeLabel(bestTime - trimStart)) into the clip")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(SurflyTheme.darkSlate)
                        Text("Clip score averages \(analysis?.assessedFrameCount ?? 0) frame assessments. Each frame score includes nearby movement.")
                            .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    }
                    if let analysis, analysis.usableFrameRatio < 0.55 {
                        Text("Only \(Int((analysis.usableFrameRatio * 100).rounded()))% of sampled frames had the body points needed for scoring. The estimate covers visible movement only.")
                            .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    }
                }

                if let coachNote, !coachNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Coach feedback", systemImage: "sparkles")
                            .font(.headline)
                        Text(coachNote).font(.body).lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(SurflyTheme.darkSlate)
                }

                SurflyCard {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Movement assessments").font(.headline)
                        Text(analysis?.score == nil
                             ? "Only movements visible in your clip can be assessed."
                             : "From your best assessed moment. The clip score above averages the usable movement.")
                            .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    }
                    ForEach(analysis?.checks ?? []) { check in
                        if check.id != analysis?.checks.first?.id { Divider() }
                        checkRow(check)
                    }
                }

                if let saveMessage {
                    HStack {
                        Text(saveMessage).font(.caption).foregroundStyle(SurflyTheme.mutedText)
                        Spacer()
                        if analysisOwnerID == auth.userID, analysis?.score != nil {
                            Button("Retry") { saveCompletedAnalysis() }
                                .font(.caption.weight(.semibold))
                        }
                    }
                }

                Button {
                    resetForNewVideo()
                } label: {
                    Label("Analyse another video", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity).padding(.vertical, 15)
                }.buttonStyle(ForecastPrimaryButton())
            }
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .withTabBarClearance()
        .onAppear {
            player?.pause()
            player?.seek(to: CMTime(seconds: analysis?.bestFrameTimeSeconds ?? trimStart, preferredTimescale: 600))
            isPlayingPreview = false
        }
    }

    private func checkRow(_ check: PoseCheck) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Circle().fill(color(for: check.status)).frame(width: 8, height: 8).padding(.top, 6)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(check.title).font(.subheadline.weight(.semibold)).foregroundStyle(SurflyTheme.darkSlate)
                    Spacer()
                    Text(statusTitle(check.status)).font(.caption.weight(.medium)).foregroundStyle(SurflyTheme.darkSlate)
                }
                Text(check.detail).font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    private func processingScreen(title: String, subtitle: String) -> some View {
        VStack(spacing: 20) {
            Spacer()
            ZStack {
                Circle().fill(SurflyTheme.softMint).frame(width: 96, height: 96)
                Image(systemName: stage == .analyzing ? "figure.surfing" : "viewfinder")
                    .font(.system(size: 40)).foregroundStyle(SurflyTheme.primaryTeal)
            }
            Text(title).font(.title2.bold()).foregroundStyle(SurflyTheme.darkSlate)
            Text(subtitle).font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                .multilineTextAlignment(.center).padding(.horizontal, 34)
            if stage == .preparing {
                ProgressView().tint(SurflyTheme.forecastTeal)
                    .accessibilityLabel("Loading selected video")
            } else {
                ProgressView(value: progress).tint(SurflyTheme.forecastTeal).padding(.horizontal, 40)
                Text("\(Int(progress * 100))%").font(.caption.monospacedDigit()).foregroundStyle(SurflyTheme.mutedText)
            }
            Text(stage == .preparing
                 ? "The video file is prepared on this iPhone."
                 : "Your video file stays on this iPhone. Sampled body points, frame times and stance are sent to Google Gemini through Firebase AI Logic for written feedback.")
                .font(.caption).foregroundStyle(SurflyTheme.mutedText).multilineTextAlignment(.center).padding(.horizontal, 36)
            Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func beginVideoPreparation(_ message: String) -> UUID {
        let requestID = UUID()
        videoLoadRequestID = requestID
        preparationMessage = message
        errorMessage = nil
        stage = .preparing
        return requestID
    }

    private func loadVideo(_ incoming: URL, copyToAppStorage: Bool, requestID: UUID) async {
        var candidateURL: URL?
        do {
            let selectedURL = copyToAppStorage ? try PoseVideoStore.copyIntoTemporaryDirectory(incoming) : incoming
            candidateURL = selectedURL
            try Task.checkCancellation()
            guard videoLoadRequestID == requestID else {
                PoseVideoStore.remove(selectedURL)
                return
            }
            preparationMessage = "Checking the clip and preparing playback…"
            let duration = try await PoseVideoStore.duration(of: selectedURL)
            try Task.checkCancellation()
            guard videoLoadRequestID == requestID else {
                PoseVideoStore.remove(selectedURL)
                return
            }
            guard duration >= 0.25 else { throw PoseCoachError.invalidVideo }
            clearCurrentVideo(keeping: selectedURL)
            videoURL = selectedURL
            videoDuration = duration
            trimStart = 0
            trimEnd = min(duration, PoseVideoStore.maximumAnalysisDuration)
            player = AVPlayer(url: selectedURL)
            player?.pause()
            stage = .preparing
            progress = 0
            await player?.seek(to: .zero)
            try Task.checkCancellation()
            guard videoLoadRequestID == requestID else { return }
            stage = .review
        } catch {
            if let candidateURL, videoURL != candidateURL { PoseVideoStore.remove(candidateURL) }
            guard videoLoadRequestID == requestID else { return }
            stage = .tutorial
            if !Task.isCancelled { errorMessage = error.localizedDescription }
        }
    }

    private func stopPreviewForEditing() {
        player?.pause()
        isPlayingPreview = false
        previewTask?.cancel()
        previewRequestID = UUID()
        previewLoading = false
        previewAttempted = false
        previewFrames = []
        previewStart = nil
        previewEnd = nil
    }

    private func refreshPreviewLandmarks() {
        guard stage == .review, let videoURL, trimEnd > trimStart else { return }
        previewTask?.cancel()
        let requestID = UUID()
        previewRequestID = requestID
        let start = trimStart
        let end = trimEnd
        previewLoading = true
        previewAttempted = false
        previewFrames = []
        previewStart = nil
        previewEnd = nil
        previewTask = Task {
            do {
                try await Task.sleep(for: .milliseconds(150))
                let frames = try await landmarker.detectFrames(videoURL: videoURL, from: start, through: end,
                                                               interval: 0.2) { _ in }
                guard !Task.isCancelled, previewRequestID == requestID,
                      stage == .review, self.videoURL == videoURL,
                      trimStart == start, trimEnd == end else { return }
                previewFrames = frames
                previewStart = start
                previewEnd = end
                previewLoading = false
                previewAttempted = true
            } catch {
                guard !Task.isCancelled, previewRequestID == requestID else { return }
                previewLoading = false
                previewAttempted = true
            }
        }
    }

    private func startAnalysis() async {
        guard let videoURL, let stance, trimEnd > trimStart else { return }
        let cachedFrames = previewStart == trimStart && previewEnd == trimEnd ? previewFrames : []
        previewTask?.cancel()
        previewRequestID = UUID()
        previewLoading = false
        completedAnalysisID = UUID()
        analysisOwnerID = auth.userID
        historyRevision = auth.userID.map(PoseAnalysisHistoryService.revision(for:)) ?? 0
        analysisStance = stance
        saveMessage = nil
        player?.pause()
        isPlayingPreview = false
        stage = .analyzing
        progress = 0
        progressMessage = "Tracking movement on this iPhone…"
        do {
            await player?.seek(to: CMTime(seconds: trimStart, preferredTimescale: 600))
            try Task.checkCancellation()
            let frames: [PoseVideoFrame]
            if cachedFrames.isEmpty {
                frames = try await landmarker.detectFrames(videoURL: videoURL, from: trimStart, through: trimEnd,
                                                           interval: 0.2) { value in
                    progress = value * 0.85
                }
            } else {
                frames = cachedFrames
                progress = 0.85
            }
            try Task.checkCancellation()
            guard frames.contains(where: { !$0.landmarks.isEmpty }) else { throw PoseCoachError.noUsableFrames }
            analysisFrames = frames
            analysis = scorer.analyze(frames: frames, stance: stance)
            progress = 0.90
            progressMessage = "Preparing feedback from your movement…"
            coachNote = await feedback.coachingNote(frames: frames, stance: stance)
            try Task.checkCancellation()
            guard auth.userID == analysisOwnerID else { throw CancellationError() }
            progress = 1
            stage = .results
            saveCompletedAnalysis()
        } catch {
            if error is CancellationError {
                if stage == .analyzing { stage = .review }
                return
            }
            stage = .review
            errorMessage = error.localizedDescription
        }
    }

    private func saveCompletedAnalysis() {
        guard stage == .results, let analysis, let id = completedAnalysisID,
              let owner = analysisOwnerID, owner == auth.userID, let stance = analysisStance else { return }
        guard analysis.score != nil else {
            saveMessage = "No reliable score was available, so this clip wasn’t added to history."
            return
        }
        do {
            let record = try PoseAnalysisRecord(
                id: id, ownerID: owner, completedAt: Date(), estimatedScore: analysis.score, stance: stance,
                checks: analysis.checks, regionalStatuses: analysis.regionStatuses,
                usableFrameRatio: analysis.usableFrameRatio,
                coachingFeedback: coachNote ?? localFeedback,
                feedbackSource: coachNote == nil ? "local" : "ai",
                videoDuration: videoDuration, clipDuration: trimEnd - trimStart,
                algorithmVersion: PoseScoringService.algorithmVersion,
                bestFrameScore: analysis.bestFrameScore,
                bestFrameOffsetSeconds: analysis.bestFrameTimeSeconds.map { $0 - trimStart },
                assessedFrameCount: analysis.assessedFrameCount
            )
            let history = PoseAnalysisHistoryService(container: modelContext.container)
            try history.save(record, expectedRevision: historyRevision)
            saveMessage = nil
        } catch {
            saveMessage = "Analysis is ready, but couldn’t be saved to history."
        }
    }

    private func resetForNewVideo() {
        videoLoadRequestID = UUID()
        selectedPhoto = nil
        clearCurrentVideo(keeping: nil)
        stage = .tutorial
        progress = 0
        coachNote = nil
        analysis = nil
        analysisFrames = []
        previewFrames = []
    }

    private func returnToTutorial() {
        saveTask?.cancel()
        player?.pause()
        isPlayingPreview = false
        if stage == .results || stage == .preparing { resetForNewVideo() }
        else { stage = .tutorial }
    }

    private func clearCurrentVideo(keeping keep: URL?) {
        saveTask?.cancel()
        previewTask?.cancel()
        previewRequestID = UUID()
        previewLoading = false
        previewAttempted = false
        previewStart = nil
        previewEnd = nil
        player?.pause()
        isPlayingPreview = false
        if let videoURL, videoURL != keep { PoseVideoStore.remove(videoURL) }
        player = nil
        videoURL = nil
        previewFrames = []
        analysisFrames = []
        analysis = nil
        coachNote = nil
    }

    private var localFeedback: String {
        guard let analysis else { return "We couldn’t finish analysing this video." }
        let suggestions = analysis.checks.filter { $0.status == .poor || $0.status == .improve }.map(\.detail)
        if suggestions.isEmpty { return "The movements we could assess were within the expected ranges. Keep practising and compare a few pop-ups." }
        return suggestions.joined(separator: " ")
    }

    private func scoreColor(_ score: Int) -> Color {
        if score >= 80 { .green }
        else if score >= 55 { .orange }
        else { .red }
    }

    private func color(for status: PoseTrafficLight) -> Color {
        switch status {
        case .good: .green
        case .improve: .orange
        case .poor: .red
        case .unavailable: .gray
        }
    }

    private func statusTitle(_ status: PoseTrafficLight) -> String {
        switch status {
        case .good: "Good"
        case .improve: "Improve"
        case .poor: "Review"
        case .unavailable: "Not assessed"
        }
    }

    private func timeLabel(_ seconds: Double) -> String { String(format: "%.1fs", seconds) }

    private enum Stage: Equatable { case tutorial, preparing, review, analyzing, results }
}

private struct PoseVideoPreview: View {
    let player: AVPlayer
    let frames: [PoseVideoFrame]
    let frameAssessments: [PoseFrameAssessment]?
    let isActive: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: !isActive)) { _ in
            ZStack {
                Color.black
                PosePlayerLayerView(player: player)
                PoseLandmarkOverlay(frames: frames, timeSeconds: player.currentTime().seconds,
                                    frameAssessments: frameAssessments)
            }
        }.background(Color.black)
    }
}

private struct TakeoffGuideAnimation: View {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let poses: [[CGPoint]] = [
        [CGPoint(x: 0.18, y: 0.61), CGPoint(x: 0.28, y: 0.62), CGPoint(x: 0.23, y: 0.57), CGPoint(x: 0.19, y: 0.68),
         CGPoint(x: 0.24, y: 0.57), CGPoint(x: 0.20, y: 0.67), CGPoint(x: 0.46, y: 0.63), CGPoint(x: 0.58, y: 0.64),
         CGPoint(x: 0.70, y: 0.66), CGPoint(x: 0.59, y: 0.67), CGPoint(x: 0.73, y: 0.68)],
        [CGPoint(x: 0.48, y: 0.31), CGPoint(x: 0.49, y: 0.42), CGPoint(x: 0.43, y: 0.49), CGPoint(x: 0.37, y: 0.55),
         CGPoint(x: 0.55, y: 0.49), CGPoint(x: 0.59, y: 0.57), CGPoint(x: 0.51, y: 0.56), CGPoint(x: 0.40, y: 0.67),
         CGPoint(x: 0.28, y: 0.78), CGPoint(x: 0.62, y: 0.65), CGPoint(x: 0.74, y: 0.78)],
        [CGPoint(x: 0.50, y: 0.17), CGPoint(x: 0.50, y: 0.31), CGPoint(x: 0.39, y: 0.34), CGPoint(x: 0.29, y: 0.33),
         CGPoint(x: 0.61, y: 0.34), CGPoint(x: 0.72, y: 0.32), CGPoint(x: 0.50, y: 0.51), CGPoint(x: 0.40, y: 0.64),
         CGPoint(x: 0.28, y: 0.78), CGPoint(x: 0.61, y: 0.64), CGPoint(x: 0.74, y: 0.78)]
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isActive || reduceMotion)) { context in
            let position = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.6) / 1.2
            let first = Int(position) % poses.count
            let second = (first + 1) % poses.count
            let fraction = position - floor(position)
            let current = zip(poses[first], poses[second]).map { a, b in
                CGPoint(x: a.x + (b.x - a.x) * fraction, y: a.y + (b.y - a.y) * fraction)
            }
            Canvas { context, size in
                let boardY = size.height * 0.82
                var board = Path()
                board.move(to: CGPoint(x: size.width * 0.12, y: boardY))
                board.addQuadCurve(to: CGPoint(x: size.width * 0.88, y: boardY), control: CGPoint(x: size.width * 0.5, y: boardY - 5))
                context.stroke(board, with: .color(Color.white.opacity(0.8)), style: StrokeStyle(lineWidth: 4, lineCap: .round))

                func p(_ index: Int) -> CGPoint {
                    CGPoint(x: size.width * current[index].x, y: size.height * current[index].y)
                }
                let head = p(0), shoulder = p(1), elbowL = p(2), wristL = p(3), elbowR = p(4), wristR = p(5)
                let hip = p(6), kneeL = p(7), ankleL = p(8), kneeR = p(9), ankleR = p(10)
                let segments = [(head, shoulder), (shoulder, hip), (shoulder, elbowL), (elbowL, wristL),
                                (shoulder, elbowR), (elbowR, wristR), (hip, kneeL), (kneeL, ankleL),
                                (hip, kneeR), (kneeR, ankleR)]
                for (a, b) in segments {
                    var path = Path(); path.move(to: a); path.addLine(to: b)
                    context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                }
                let headCircle = CGRect(x: head.x - 9, y: head.y - 9, width: 18, height: 18)
                context.fill(Path(ellipseIn: headCircle), with: .color(.white))
            }
        }
        .padding(8)
        .background(LinearGradient(colors: [SurflyTheme.forecastTeal, SurflyTheme.primaryTeal], startPoint: .topLeading, endPoint: .bottomTrailing))
        .overlay(alignment: .bottom) {
            Text("Lie down  →  Pop up  →  Surf stance")
                .font(.caption.weight(.semibold)).foregroundStyle(.white)
                .padding(.bottom, 10)
        }
        .accessibilityLabel("Side view of a surfer lying down, popping up and settling into a surf stance")
    }
}
