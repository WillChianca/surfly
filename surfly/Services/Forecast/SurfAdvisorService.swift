import Foundation
import FirebaseAILogic
import FirebaseAppCheck
import OSLog

enum SurfAdvisorError: LocalizedError {
    case invalidResponse, appVerification
    var errorDescription: String? {
        switch self {
        case .invalidResponse: "The AI selection could not be verified. Your forecast-based suggestion is still available."
        case .appVerification: "AI access could not verify this app. Your forecast-based suggestion is still available."
        }
    }
}

/// Gemini selects IDs, never generates displayed measurements, percentages or times.
@MainActor
final class SurfAdvisorService {
    static let modelName = "gemini-3.5-flash-lite"
    private var cached: (key: String, date: Date, advice: SurfAdvice)?
    private static let logger = Logger(subsystem: "com.surfly", category: "SurfAdvisor")

    func advise(beach: SurfBeach, windows: [SurfWindow], nearby: String?) async throws -> SurfAdvice {
        let candidates = Array(windows.prefix(6))
        guard !candidates.isEmpty else { return SurfAdvice(window: nil, gear: [], isAI: false) }
        let schema = Schema.object(properties: [
            "windowID": .enumeration(values: candidates.map(\.id))
        ])
        let model = FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true).generativeModel(
            modelName: Self.modelName,
            generationConfig: GenerationConfig(responseMIMEType: "application/json", responseSchema: schema),
            requestOptions: RequestOptions(timeout: 30))
        let input = candidates.map { window in
            AdvisorCandidate(id: window.id, score: window.score,
                             hours: window.hours.map(AdvisorHour.init),
                             allowedGearIDs: ForecastEngine.gear(for: window.hours).map(\.rawValue))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let payload = String(decoding: try encoder.encode(input), as: UTF8.self)
        let key = "\(beach.latitude),\(beach.longitude):\(payload):\(nearby ?? "")"
        if let cached, cached.key == key, Date().timeIntervalSince(cached.date) < 900 { return cached.advice }
        do { _ = try await AppCheck.appCheck().token(forcingRefresh: false) }
        catch {
            Self.logger.error("App Check verification failed; register the app/provider or this simulator's debug token in Firebase. Domain: \((error as NSError).domain, privacy: .public), code: \((error as NSError).code)")
            throw SurfAdvisorError.appVerification
        }
        let prompt = """
        Help a beginner plan an instructor-led surf lesson at \(beach.name).
        Select the most suitable candidate from this real Open-Meteo forecast JSON.
        Consider wave height and period, wind and gusts, air/water temperature and UV.
        The score is an unvalidated planning heuristic, never a safety guarantee.
        Do not infer tides, currents, lifeguards, local breaking waves or missing values.
        Return only one supplied windowID. Equipment is calculated by the app from the selected forecast.
        No free text, new measurements, dates, equipment sizes or invented values.
        Verified nearby comparison: \(nearby ?? "No verified better alternative available").
        Candidates: \(payload)
        """
        let response = try await model.generateContent(prompt)
        try Task.checkCancellation()
        guard let text = response.text, let data = text.data(using: .utf8) else { throw SurfAdvisorError.invalidResponse }
        let selection = try JSONDecoder().decode(AdvisorSelection.self, from: data)
        let advice = try Self.validate(selection, candidates: candidates)
        cached = (key, Date(), advice)
        return advice
    }

    static func validate(_ selection: AdvisorSelection, candidates: [SurfWindow]) throws -> SurfAdvice {
        guard let window = candidates.first(where: { $0.id == selection.windowID }) else { throw SurfAdvisorError.invalidResponse }
        let allowed = ForecastEngine.gear(for: window.hours)
        if let ids = selection.gearIDs {
            guard ids.count == allowed.count, Set(ids) == Set(allowed.map(\.rawValue)) else { throw SurfAdvisorError.invalidResponse }
        }
        return SurfAdvice(window: window, gear: allowed, isAI: true)
    }

    static func failureMessage(_ error: Error) -> String {
        if let known = error as? SurfAdvisorError { return known.localizedDescription }
        if let generate = error as? GenerateContentError, case .internalError(let underlying) = generate {
            return failureMessage(underlying)
        }
        let ns = error as NSError
        let description = ns.localizedDescription.lowercased()
        logger.error("AI request failed. Domain: \(ns.domain, privacy: .public), code: \(ns.code)")
        if ns.domain == NSURLErrorDomain { return "AI could not connect. Check your connection and retry; the forecast suggestion remains available." }
        if description.contains("429") || description.contains("quota") || description.contains("resource_exhausted") {
            return "The AI request limit has been reached. Try again later; the forecast suggestion remains available."
        }
        if description.contains("403") || description.contains("permission") || description.contains("api has not been") {
            return "AI access is not enabled for this app yet. The forecast-based suggestion remains available."
        }
        if description.contains("404") || description.contains("not found") {
            return "The configured AI model is unavailable. The forecast-based suggestion remains available."
        }
        return "AI could not complete this selection. Retry or use the forecast-based suggestion."
    }
}

struct AdvisorSelection: Decodable {
    let windowID: String
    var gearIDs: [String]? = nil
}

private struct AdvisorCandidate: Encodable {
    let id: String
    let score: Int
    let hours: [AdvisorHour]
    let allowedGearIDs: [String]
}

private struct AdvisorHour: Encodable {
    let unixTime: Double
    let waveMetres: Double?
    let periodSeconds: Double?
    let waveDirectionDegrees: Double?
    let swellMetres: Double?
    let swellPeriodSeconds: Double?
    let swellDirectionDegrees: Double?
    let windKmh: Double?
    let windDirectionDegrees: Double?
    let gustKmh: Double?
    let waterCelsius: Double?
    let airCelsius: Double?
    let uvIndex: Double?
    init(_ hour: ForecastHour) {
        unixTime = hour.time.timeIntervalSince1970
        waveMetres = hour.waveHeight
        periodSeconds = hour.wavePeriod
        waveDirectionDegrees = hour.waveDirection
        swellMetres = hour.swellHeight
        swellPeriodSeconds = hour.swellPeriod
        swellDirectionDegrees = hour.swellDirection
        windKmh = hour.windSpeed
        windDirectionDegrees = hour.windDirection
        gustKmh = hour.windGusts
        waterCelsius = hour.waterTemperature
        airCelsius = hour.airTemperature
        uvIndex = hour.uvIndex
    }
}
