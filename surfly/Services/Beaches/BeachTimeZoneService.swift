import Foundation
internal import CoreLocation

enum BeachTimeZoneError: LocalizedError {
    case unavailable
    var errorDescription: String? { "The beach's local time could not be verified. Check your connection and retry before saving the lesson." }
}

@MainActor
final class BeachTimeZoneService {
    static let shared = BeachTimeZoneService()
    private var cache: [String: TimeZone] = [:]

    func resolve(_ beach: SurfBeach) async throws -> TimeZone {
        let key = BeachDiscoveryService.identifier(latitude: beach.latitude, longitude: beach.longitude)
        if let zone = cache[key] { return zone }
        // Coordinates determine the place's timezone, not Calendar's event timezone or the device.
        let coder = CLGeocoder()
        if let places = try? await coder.reverseGeocodeLocation(beach.location), let zone = places.first?.timeZone {
            try Task.checkCancellation()
            cache[key] = zone
            return zone
        }
        let forecast = try await OpenMeteoService().forecast(for: beach)
        guard let zone = TimeZone(identifier: forecast.timeZoneIdentifier) else { throw BeachTimeZoneError.unavailable }
        cache[key] = zone
        return zone
    }

    static func label(_ zone: TimeZone, at date: Date) -> String {
        let name = zone.localizedName(for: .generic, locale: Locale(identifier: "en_GB")) ?? zone.identifier
        let minutes = zone.secondsFromGMT(for: date) / 60
        let offset = String(format: "%@%02d:%02d", minutes >= 0 ? "+" : "−", abs(minutes) / 60, abs(minutes) % 60)
        return "Beach local time · \(name) (UTC\(offset))"
    }
}
