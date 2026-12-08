import AVFoundation
import AVKit
import Combine
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct PoseCoachView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @State private var stage: Stage = .tutorial
    @State private var stance: SurfStance?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var videoURL: URL?
    @State private var videoDuration: Double = 0
    @State private var player: AVPlayer?
    @State private var previewFrames: [PoseVideoFrame] = []
    @State private var analysisFrames: [PoseVideoFrame] = []
    @State private var analysis: PoseAnalysisResult?
    @State private var coachNote: String?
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
                case .preparing: processingScreen(title: "A preparar o vídeo", subtitle: "A detetar landmarks no iPhone…")
                case .review: reviewScreen
                case .analyzing: processingScreen(title: "A analisar o take-off", subtitle: progressMessage)
                case .results: resultsScreen
                }
            }
            .background(SurflyTheme.background.ignoresSafeArea())
            .navigationTitle("AI Pose Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if stage != .tutorial {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Voltar") { returnToTutorial() }
                    }
                }
            }
            .tint(SurflyTheme.primaryTeal)
            .sheet(isPresented: $showCamera) {
                PoseCameraPicker { picked in
                    guard let picked else { return }
                    Task { await loadVideo(picked, copyToAppStorage: true) }
                }.ignoresSafeArea()
            }
            .task {
                if stance == nil { stance = auth.surfStance }
            }
            .task(id: selectedPhoto) {
                guard let selectedPhoto else { return }
                do {
                    guard let video = try await selectedPhoto.loadTransferable(type: PoseVideoTransfer.self) else {
                        throw PoseCoachError.invalidVideo
                    }
                    await loadVideo(video.url, copyToAppStorage: false)
                } catch {
                    self.errorMessage = error.localizedDescription
                }
                self.selectedPhoto = nil
            }
            .onChange(of: auth.surfStance) { _, value in
                if stance == nil { stance = value }
            }
            .onReceive(clock) { _ in
                guard isPlayingPreview, let player else { return }
                let current = player.currentTime().seconds
                if current.isFinite, current >= trimEnd {
                    player.pause()
                    player.seek(to: CMTime(seconds: trimStart, preferredTimescale: 600))
                    isPlayingPreview = false
                }
            }
            .onDisappear { player?.pause() }
            .alert("Não foi possível preparar o vídeo", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "Tenta outro vídeo.")
            }
        }
    }

    private var tutorialScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                TakeoffGuideAnimation()
                    .frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 22))

                VStack(alignment: .leading, spacing: 8) {
                    Text("Filma o take-off de perfil")
                        .font(.title2.bold()).foregroundStyle(SurflyTheme.darkSlate)
                    Text("Mantém o telemóvel fixo e mostra o corpo inteiro, desde a cabeça até aos pés. Grava o movimento completo, desde a posição deitada até estares de pé.")
                        .font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                }

                SurflyCard {
                    Label("Ângulo lateral / perfil", systemImage: "figure.stand")
                        .font(.headline).foregroundStyle(SurflyTheme.darkSlate)
                    Text("Evita filmar de frente. O perfil ajuda o MediaPipe a acompanhar o tronco, os joelhos e a posição final.")
                        .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    Divider()
                    Label("Corpo inteiro visível", systemImage: "viewfinder")
                        .font(.headline).foregroundStyle(SurflyTheme.darkSlate)
                    Text("Deixa espaço à volta da cabeça e dos pés e tenta ter boa luz.")
                        .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                }

                stancePicker

                HStack(spacing: 12) {
                    Button {
                        guard stance != nil else { return }
                        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                            errorMessage = PoseCoachError.cameraUnavailable.localizedDescription
                            return
                        }
                        showCamera = true
                    } label: {
                        Label("Gravar vídeo", systemImage: "video.fill")
                            .frame(maxWidth: .infinity).padding(.vertical, 15)
                    }
                    .buttonStyle(ForecastPrimaryButton())
                    .disabled(!auth.profileReady || stance == nil || isSavingStance)

                    PhotosPicker(selection: $selectedPhoto, matching: .videos, photoLibrary: .shared()) {
                        Label("Escolher vídeo", systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity).padding(.vertical, 15)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(SurflyTheme.forecastTeal)
                    .disabled(!auth.profileReady || stance == nil || isSavingStance)
                }

                Text("Vídeos até 1 minuto. Depois escolhes um excerto de até 10 segundos. O vídeo é analisado neste iPhone e não é enviado para a cloud.")
                    .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
    }

    private var stancePicker: some View {
        SurflyCard {
            HStack {
                Text("Posição na prancha").font(.headline).foregroundStyle(SurflyTheme.darkSlate)
                Spacer()
                if isSavingStance { ProgressView() }
            }
            Text("Regular: pé esquerdo à frente. Goofy: pé direito à frente.")
                .font(.caption).foregroundStyle(SurflyTheme.mutedText)
            if auth.profileReady {
                HStack(spacing: 10) {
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
                                    errorMessage = auth.errorMessage ?? "Não foi possível guardar a posição."
                                }
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: option.symbol)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.title).font(.subheadline.weight(.semibold))
                                    Text(option == .regular ? "Pé esquerdo" : "Pé direito").font(.caption2)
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
                    Text("A carregar o teu perfil…").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(auth.profileMessage ?? "Não foi possível carregar o teu perfil.")
                        .font(.caption).foregroundStyle(SurflyTheme.mutedText)
                    Button("Tentar carregar novamente") {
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
                Text("Confirma o excerto")
                    .font(.title2.bold()).foregroundStyle(SurflyTheme.darkSlate)
                Text("O vídeo mostra os landmarks do corpo. Ajusta o início e o fim para incluir o take-off completo, até 10 segundos.")
                    .font(.subheadline).foregroundStyle(SurflyTheme.mutedText)

                if let player {
                    PoseVideoPreview(player: player, frames: previewFrames, regionStatuses: [:])
                        .frame(height: 245)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .overlay(alignment: .topLeading) {
                            Label("33 landmarks", systemImage: "figure.stand")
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
                        Label(isPlayingPreview ? "Pausar excerto" : "Ver excerto", systemImage: isPlayingPreview ? "pause.fill" : "play.fill")
                    }.buttonStyle(.bordered)
                }

                SurflyCard {
                    HStack {
                        Text("Início").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(timeLabel(trimStart)).monospacedDigit().foregroundStyle(SurflyTheme.mutedText)
                    }
                    Slider(value: $trimStart, in: startRange) { editing in
                        if editing { player?.pause(); isPlayingPreview = false }
                    }
                    .tint(SurflyTheme.forecastTeal)
                    .onChange(of: trimStart) { _, value in
                        let latestEnd = min(videoDuration, value + PoseVideoStore.maximumAnalysisDuration)
                        if trimEnd > latestEnd { trimEnd = latestEnd }
                        if trimEnd <= value { trimEnd = min(videoDuration, value + 0.25) }
                    }
                    HStack {
                        Text("Fim").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(timeLabel(trimEnd)).monospacedDigit().foregroundStyle(SurflyTheme.mutedText)
                    }
                    Slider(value: $trimEnd, in: endRange) { editing in
                        if editing { player?.pause(); isPlayingPreview = false }
                    }
                    .tint(SurflyTheme.forecastTeal)
                    HStack {
                        Text("Duração do excerto").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                        Spacer()
                        Text(timeLabel(max(0, trimEnd - trimStart))).font(.caption.weight(.semibold))
                    }
                }

                Button {
                    Task { await startAnalysis() }
                } label: {
                    Label("Iniciar análise", systemImage: "sparkles")
                        .frame(maxWidth: .infinity).padding(.vertical, 15)
                }
                .buttonStyle(ForecastPrimaryButton())
                .disabled(trimEnd <= trimStart || trimEnd - trimStart > PoseVideoStore.maximumAnalysisDuration + 0.01)

                Button("Escolher outro vídeo", systemImage: "arrow.uturn.backward") { returnToTutorial() }
                    .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
            }
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            player?.pause()
            player?.seek(to: CMTime(seconds: trimStart, preferredTimescale: 600))
        }
    }

    private var startRange: ClosedRange<Double> { 0...max(0, videoDuration - 0.25) }
    private var endRange: ClosedRange<Double> {
        let lower = min(videoDuration, trimStart + 0.25)
        return lower...max(lower, min(videoDuration, trimStart + PoseVideoStore.maximumAnalysisDuration))
    }

    private var resultsScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Resultado do pop-up").font(.title2.bold())
                    Text("Estimativa baseada nos movimentos visíveis no vídeo.").font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                }
                .foregroundStyle(SurflyTheme.darkSlate)

                if let player {
                    PoseVideoPreview(player: player, frames: analysisFrames,
                                     regionStatuses: analysis?.regionStatuses ?? [:])
                        .frame(height: 245)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .overlay(alignment: .topLeading) {
                            Label("Verde: bom   Amarelo: melhorar   Vermelho: rever", systemImage: "circle.lefthalf.filled")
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
                        Label(isPlayingPreview ? "Pausar análise" : "Ver análise", systemImage: isPlayingPreview ? "pause.fill" : "play.fill")
                    }.buttonStyle(.bordered)
                }

                SurflyCard {
                    HStack(alignment: .center, spacing: 18) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Pontuação estimada").font(.headline)
                            Text("Rubrica inicial, não validada por treinadores.").font(.caption).foregroundStyle(SurflyTheme.mutedText)
                        }
                        Spacer()
                        if let score = analysis?.score {
                            Text("\(score)%").font(.system(size: 40, weight: .bold, design: .rounded)).foregroundStyle(scoreColor(score))
                        } else {
                            Text("—").font(.system(size: 40, weight: .bold, design: .rounded)).foregroundStyle(SurflyTheme.mutedText)
                        }
                    }
                    if analysis?.score == nil {
                        Text("Não foi possível calcular uma percentagem fiável. Filma de perfil e mantém cabeça, tronco e pés no enquadramento.")
                            .font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                    }
                }

                SurflyCard {
                    Label("Feedback do Coach", systemImage: "sparkles")
                        .font(.headline).foregroundStyle(SurflyTheme.darkSlate)
                    Text(coachNote ?? localFeedback)
                        .font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                ForEach(analysis?.checks ?? []) { check in
                    checkCard(check)
                }

                Button {
                    resetForNewVideo()
                } label: {
                    Label("Analisar outro vídeo", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity).padding(.vertical, 15)
                }.buttonStyle(ForecastPrimaryButton())
            }
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            player?.pause()
            player?.seek(to: CMTime(seconds: trimStart, preferredTimescale: 600))
            isPlayingPreview = false
        }
    }

    private func checkCard(_ check: PoseCheck) -> some View {
        SurflyCard {
            HStack(alignment: .top, spacing: 12) {
                Circle().fill(color(for: check.status)).frame(width: 13, height: 13).padding(.top, 4)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(check.title).font(.headline).foregroundStyle(SurflyTheme.darkSlate)
                        Spacer()
                        Text(statusTitle(check.status)).font(.caption.weight(.semibold)).foregroundStyle(color(for: check.status))
                    }
                    Text(check.detail).font(.subheadline).foregroundStyle(SurflyTheme.mutedText)
                }
            }
        }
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
            ProgressView(value: progress).tint(SurflyTheme.forecastTeal).padding(.horizontal, 40)
            Text("\(Int(progress * 100))%").font(.caption.monospacedDigit()).foregroundStyle(SurflyTheme.mutedText)
            Text("O vídeo fica neste iPhone. Só alguns landmarks são enviados para gerar o feedback textual.")
                .font(.caption).foregroundStyle(SurflyTheme.mutedText).multilineTextAlignment(.center).padding(.horizontal, 36)
            Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func loadVideo(_ incoming: URL, copyToAppStorage: Bool) async {
        var candidateURL: URL?
        do {
            let selectedURL = copyToAppStorage ? try PoseVideoStore.copyIntoTemporaryDirectory(incoming) : incoming
            candidateURL = selectedURL
            let duration = try await PoseVideoStore.duration(of: selectedURL)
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
            let frames = try await landmarker.detectFrames(videoURL: selectedURL, from: 0, through: duration, interval: 0.5) { value in
                progress = value
            }
            guard !frames.isEmpty else { throw PoseCoachError.noUsableFrames }
            previewFrames = frames
            await player?.seek(to: .zero)
            stage = .review
        } catch {
            if let candidateURL, videoURL != candidateURL { PoseVideoStore.remove(candidateURL) }
            stage = .tutorial
            errorMessage = error.localizedDescription
        }
    }

    private func startAnalysis() async {
        guard let videoURL, let stance, trimEnd > trimStart else { return }
        player?.pause()
        isPlayingPreview = false
        await player?.seek(to: CMTime(seconds: trimStart, preferredTimescale: 600))
        stage = .analyzing
        progress = 0
        progressMessage = "A detetar o movimento no iPhone…"
        do {
            let frames = try await landmarker.detectFrames(videoURL: videoURL, from: trimStart, through: trimEnd,
                                                           interval: 0.2) { value in
                progress = value * 0.85
            }
            guard !frames.isEmpty else { throw PoseCoachError.noUsableFrames }
            analysisFrames = frames
            analysis = scorer.analyze(frames: frames, stance: stance)
            progress = 0.90
            progressMessage = "A preparar feedback a partir dos landmarks…"
            coachNote = await feedback.coachingNote(frames: frames, stance: stance)
            progress = 1
            stage = .results
        } catch {
            stage = .review
            errorMessage = error.localizedDescription
        }
    }

    private func resetForNewVideo() {
        clearCurrentVideo(keeping: nil)
        stage = .tutorial
        progress = 0
        coachNote = nil
        analysis = nil
        analysisFrames = []
        previewFrames = []
    }

    private func returnToTutorial() {
        player?.pause()
        isPlayingPreview = false
        if stage == .results || stage == .preparing { resetForNewVideo() }
        else { stage = .tutorial }
    }

    private func clearCurrentVideo(keeping keep: URL?) {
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
        guard let analysis else { return "Não foi possível concluir a análise deste vídeo." }
        let suggestions = analysis.checks.filter { $0.status == .poor || $0.status == .improve }.map(\.detail)
        if suggestions.isEmpty { return "Os pontos avaliados ficaram dentro dos intervalos desta rubrica inicial. Continua a praticar e compara vários take-offs." }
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
        case .good: "Bom"
        case .improve: "A melhorar"
        case .poor: "Rever"
        case .unavailable: "Não avaliado"
        }
    }

    private func timeLabel(_ seconds: Double) -> String { String(format: "%.1fs", seconds) }

    private enum Stage: Equatable { case tutorial, preparing, review, analyzing, results }
}

private struct PoseVideoPreview: View {
    let player: AVPlayer
    let frames: [PoseVideoFrame]
    let regionStatuses: [PoseRegion: PoseTrafficLight]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            ZStack {
                Color.black
                PosePlayerLayerView(player: player)
                PoseLandmarkOverlay(frames: frames, timeSeconds: player.currentTime().seconds,
                                    regionStatuses: regionStatuses)
            }
        }.background(Color.black)
    }
}

private struct TakeoffGuideAnimation: View {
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
        TimelineView(.animation(minimumInterval: 1 / 30, paused: false)) { context in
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
            Text("Deitado  →  pop-up  →  posição de surf")
                .font(.caption.weight(.semibold)).foregroundStyle(.white)
                .padding(.bottom, 10)
        }
        .accessibilityLabel("Animação de um take-off em três fases, filmado de perfil")
    }
}