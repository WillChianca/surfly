import FirebaseAILogic
import FirebaseAppCheck
import Foundation
import OSLog

@MainActor
final class PoseFeedbackService {
    private static let logger = Logger(subsystem: "com.surfly", category: "PoseCoachFeedback")
    private let modelName = "gemini-3.5-flash-lite"

    func coachingNote(frames: [PoseVideoFrame], stance: SurfStance) async -> String? {
        guard !frames.isEmpty else { return nil }
        do {
            _ = try await AppCheck.appCheck().token(forcingRefresh: false)
            let model = FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)
                .generativeModel(modelName: modelName, requestOptions: RequestOptions(timeout: 30))
            let sampled = Self.sample(frames)
            let payload = FeedbackPayload(stance: stance.rawValue, camera: "side-profile", frames: sampled)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            let json = String(decoding: try encoder.encode(payload), as: UTF8.self)
            let prompt = """
            És um assistente de treino de surf. Analisa apenas esta sequência de landmarks MediaPipe, captada de perfil.
            Devolve até três frases curtas em português europeu, dirigidas à pessoa. Fala apenas de movimentos que os pontos mostram (subida do tronco, joelhos, equilíbrio ou braços).
            Não atribuas pontuação nem cores. Não digas que viste a prancha, a onda, as mãos a tocar no chão ou qualquer coisa que não esteja representada nos landmarks.
            Se os pontos estiverem incompletos ou pouco visíveis, diz que não há dados suficientes. Mantém o feedback construtivo e prudente.
            Posição: \(payload.stance). IDs de pontos por frame: 11/12 ombros, 13/14 cotovelos, 15/16 pulsos, 23/24 ancas, 25/26 joelhos, 27/28 tornozelos, 31/32 pés.
            Devolve apenas texto simples, sem markdown.
            Landmarks JSON: \(json)
            """
            guard let text = try await model.generateContent(prompt).text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else { return nil }
            return String(text.prefix(600))
        } catch {
            let ns = error as NSError
            Self.logger.error("Coach feedback request failed. Domain: \(ns.domain, privacy: .public), code: \(ns.code)")
            return nil
        }
    }

    private static func sample(_ frames: [PoseVideoFrame]) -> [FeedbackFrame] {
        let ids = [11, 12, 13, 14, 15, 16, 23, 24, 25, 26, 27, 28, 31, 32]
        let stride = max(1, Int(ceil(Double(frames.count) / 24)))
        return frames.enumerated().compactMap { index, frame in
            guard index.isMultiple(of: stride) else { return nil }
            let points = ids.compactMap { id -> FeedbackPoint? in
                guard frame.landmarks.indices.contains(id) else { return nil }
                return FeedbackPoint(id: id, values: frame.landmarks[id])
            }
            return FeedbackFrame(time: frame.timeSeconds, points: points)
        }
    }
}

private struct FeedbackPayload: Encodable {
    let stance: String
    let camera: String
    let frames: [FeedbackFrame]
}

private struct FeedbackFrame: Encodable {
    let time: Double
    let points: [FeedbackPoint]
}

private struct FeedbackPoint: Encodable {
    let id: Int
    let x: Double
    let y: Double
    let z: Double
    let visibility: Double

    init(id: Int, values: PoseLandmarkPoint) {
        self.id = id
        x = values.x
        y = values.y
        z = values.z
        visibility = values.visibility
    }
}
