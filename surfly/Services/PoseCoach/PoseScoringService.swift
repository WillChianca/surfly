import Foundation

struct PoseScoringService {
    private static let requiredLandmarks = [11, 12, 23, 24, 25, 26, 27, 28]

    func analyze(frames: [PoseVideoFrame], stance: SurfStance) -> PoseAnalysisResult {
        guard !frames.isEmpty else { return unavailableResult }
        let visibleFrames = frames.filter { frame in
            Self.requiredLandmarks.allSatisfy { Self.visibility(of: $0, in: frame) >= 0.45 }
        }
        let ratio = Double(visibleFrames.count) / Double(frames.count)
        guard ratio >= 0.55, visibleFrames.count >= 4 else {
            return PoseAnalysisResult(
                score: nil,
                checks: Self.unavailableChecks,
                regionStatuses: Dictionary(uniqueKeysWithValues: PoseRegion.allCases.map { ($0, .unavailable) }),
                usableFrameRatio: ratio
            )
        }

        let ordered = visibleFrames.sorted { $0.timeSeconds < $1.timeSeconds }
        let start = ordered.first!
        let finishStartIndex = max(0, ordered.count - max(4, ordered.count / 4))
        let finish = Array(ordered[finishStartIndex...])
        let startAngle = Self.torsoAngle(in: start)
        let finalAngle = Self.mean(finish.compactMap(Self.torsoAngle))
        let riseChange = startAngle - finalAngle

        let rise = Self.check(
            id: "rise",
            title: "Subida do tronco",
            region: .torso,
            value: riseChange,
            goodAt: 30,
            improveAt: 12,
            higherIsBetter: true,
            goodText: "O tronco sobe de forma clara durante o pop-up.",
            improveText: "A subida do tronco está presente, mas podia ser mais marcada.",
            poorText: "Neste excerto quase não se deteta a subida do tronco."
        )

        let kneeAngles = finish.compactMap(Self.meanKneeAngle)
        let meanKneeAngle = Self.mean(kneeAngles)
        let kneeStatus: PoseTrafficLight = {
            guard !kneeAngles.isEmpty else { return .unavailable }
            if (90...150).contains(meanKneeAngle) { return .good }
            if (70...165).contains(meanKneeAngle) { return .improve }
            return .poor
        }()
        let knees = PoseCheck(
            id: "knees",
            title: "Flexão dos joelhos",
            detail: Self.detail(for: kneeStatus,
                                good: "Manténs os joelhos flexionados na posição final.",
                                improve: "Experimenta terminar com os joelhos um pouco mais soltos.",
                                poor: "A posição final parece demasiado estendida ou demasiado compacta.",
                                unavailable: "Os joelhos não ficaram visíveis o suficiente para avaliar."),
            status: kneeStatus,
            region: .legs
        )

        let finalTorsoAngle = Self.mean(finish.compactMap(Self.torsoAngle))
        let hipDrift = Self.hipDrift(in: finish)
        let balanceStatus: PoseTrafficLight = {
            guard finalTorsoAngle.isFinite, hipDrift.isFinite else { return .unavailable }
            if finalTorsoAngle <= 25, hipDrift <= 0.045 { return .good }
            if finalTorsoAngle <= 42, hipDrift <= 0.10 { return .improve }
            return .poor
        }()
        let balance = PoseCheck(
            id: "balance",
            title: "Equilíbrio na posição final",
            detail: Self.detail(for: balanceStatus,
                                good: "O tronco e a bacia mantêm-se estáveis no final.",
                                improve: "Tenta estabilizar o tronco e a bacia depois de te levantares.",
                                poor: "O tronco ou a bacia continuam a oscilar no final do excerto.",
                                unavailable: "Não houve landmarks suficientes para avaliar o equilíbrio."),
            status: balanceStatus,
            region: .balance
        )

        let armValues = finish.compactMap(Self.armHeightDeviation)
        let armDeviation = Self.mean(armValues)
        let armStatus: PoseTrafficLight = {
            guard armDeviation.isFinite else { return .unavailable }
            if armDeviation <= 0.38 { return .good }
            if armDeviation <= 0.75 { return .improve }
            return .poor
        }()
        let arms = PoseCheck(
            id: "arms",
            title: "Posição dos braços",
            detail: Self.detail(for: armStatus,
                                good: "Os braços ficam próximos da linha dos ombros para ajudar no equilíbrio.",
                                improve: "Experimenta manter os braços mais perto da altura dos ombros.",
                                poor: "Os braços ficam muito afastados da altura dos ombros.",
                                unavailable: "Os braços não ficaram visíveis o suficiente para avaliar."),
            status: armStatus,
            region: .arms
        )

        // Stance is retained as context for coaching. Side-profile landmarks alone cannot prove
        // which foot is on the board's nose, so the first rubric does not score that claim.
        _ = stance
        let checks = [rise, knees, balance, arms]
        let scored = checks.compactMap { $0.status.points }
        let score = scored.isEmpty ? nil : Int((Double(scored.reduce(0, +)) / Double(scored.count)).rounded())
        var regions: [PoseRegion: PoseTrafficLight] = [:]
        for region in PoseRegion.allCases {
            let statuses = checks.filter { $0.region == region }.map(\.status).filter { $0 != .unavailable }
            regions[region] = Self.worst(statuses)
        }
        return PoseAnalysisResult(score: score, checks: checks, regionStatuses: regions, usableFrameRatio: ratio)
    }

    private var unavailableResult: PoseAnalysisResult {
        PoseAnalysisResult(score: nil,
                           checks: Self.unavailableChecks,
                           regionStatuses: Dictionary(uniqueKeysWithValues: PoseRegion.allCases.map { ($0, .unavailable) }),
                           usableFrameRatio: 0)
    }

    private static let unavailableChecks = [
        PoseCheck(id: "rise", title: "Subida do tronco", detail: "Não houve landmarks suficientes para avaliar.", status: .unavailable, region: .torso),
        PoseCheck(id: "knees", title: "Flexão dos joelhos", detail: "Não houve landmarks suficientes para avaliar.", status: .unavailable, region: .legs),
        PoseCheck(id: "balance", title: "Equilíbrio na posição final", detail: "Não houve landmarks suficientes para avaliar.", status: .unavailable, region: .balance),
        PoseCheck(id: "arms", title: "Posição dos braços", detail: "Não houve landmarks suficientes para avaliar.", status: .unavailable, region: .arms)
    ]

    private static func check(id: String, title: String, region: PoseRegion, value: Double,
                              goodAt: Double, improveAt: Double, higherIsBetter: Bool,
                              goodText: String, improveText: String, poorText: String) -> PoseCheck {
        let status: PoseTrafficLight
        if !value.isFinite { status = .unavailable }
        else if higherIsBetter {
            status = value >= goodAt ? .good : value >= improveAt ? .improve : .poor
        } else {
            status = value <= goodAt ? .good : value <= improveAt ? .improve : .poor
        }
        return PoseCheck(id: id, title: title,
                         detail: detail(for: status, good: goodText, improve: improveText, poor: poorText,
                                        unavailable: "Não houve landmarks suficientes para avaliar."),
                         status: status, region: region)
    }

    private static func detail(for status: PoseTrafficLight, good: String, improve: String, poor: String, unavailable: String) -> String {
        switch status {
        case .good: good
        case .improve: improve
        case .poor: poor
        case .unavailable: unavailable
        }
    }

    private static func worst(_ statuses: [PoseTrafficLight]) -> PoseTrafficLight {
        if statuses.contains(.poor) { return .poor }
        if statuses.contains(.improve) { return .improve }
        if statuses.contains(.good) { return .good }
        return .unavailable
    }

    private static func visibility(of index: Int, in frame: PoseVideoFrame) -> Double {
        guard frame.landmarks.indices.contains(index) else { return 0 }
        return min(frame.landmarks[index].visibility, frame.landmarks[index].presence)
    }

    private static func point(_ index: Int, in frame: PoseVideoFrame) -> PoseLandmarkPoint? {
        guard frame.landmarks.indices.contains(index), visibility(of: index, in: frame) >= 0.30 else { return nil }
        return frame.landmarks[index]
    }

    private static func midpoint(_ a: Int, _ b: Int, in frame: PoseVideoFrame) -> (x: Double, y: Double)? {
        guard let first = point(a, in: frame), let second = point(b, in: frame) else { return nil }
        return ((first.x + second.x) / 2, (first.y + second.y) / 2)
    }

    private static func torsoAngle(in frame: PoseVideoFrame) -> Double {
        guard let shoulder = midpoint(11, 12, in: frame), let hip = midpoint(23, 24, in: frame) else { return .nan }
        return atan2(abs(hip.x - shoulder.x), abs(hip.y - shoulder.y)) * 180 / .pi
    }

    private static func meanKneeAngle(in frame: PoseVideoFrame) -> Double? {
        let left = angle(hip: 23, knee: 25, ankle: 27, in: frame)
        let right = angle(hip: 24, knee: 26, ankle: 28, in: frame)
        return mean([left, right].compactMap { $0 })
    }

    private static func angle(hip: Int, knee: Int, ankle: Int, in frame: PoseVideoFrame) -> Double? {
        guard let h = point(hip, in: frame), let k = point(knee, in: frame), let a = point(ankle, in: frame) else { return nil }
        let v1 = (h.x - k.x, h.y - k.y)
        let v2 = (a.x - k.x, a.y - k.y)
        let dot = v1.0 * v2.0 + v1.1 * v2.1
        let mag1 = hypot(v1.0, v1.1)
        let mag2 = hypot(v2.0, v2.1)
        guard mag1 > 0, mag2 > 0 else { return nil }
        let cosine = min(1, max(-1, dot / (mag1 * mag2)))
        return acos(cosine) * 180 / .pi
    }

    private static func armHeightDeviation(in frame: PoseVideoFrame) -> Double? {
        var deviations: [Double] = []
        for (shoulderIndex, wristIndex) in [(11, 15), (12, 16)] {
            guard let shoulder = point(shoulderIndex, in: frame), let wrist = point(wristIndex, in: frame) else { continue }
            guard let hip = midpoint(23, 24, in: frame) else { continue }
            let torsoLength = hypot(shoulder.x - hip.x, shoulder.y - hip.y)
            guard torsoLength > 0 else { continue }
            deviations.append(abs(wrist.y - shoulder.y) / torsoLength)
        }
        return mean(deviations)
    }

    private static func hipDrift(in frames: [PoseVideoFrame]) -> Double {
        let centers = frames.compactMap { midpoint(23, 24, in: $0) }
        guard centers.count >= 2 else { return .nan }
        let meanX = mean(centers.map(\.x))
        let meanY = mean(centers.map(\.y))
        return mean(centers.map { hypot($0.x - meanX, $0.y - meanY) })
    }

    private static func mean(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return .nan }
        return values.reduce(0, +) / Double(values.count)
    }
}
