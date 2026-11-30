import MapKit
import Combine

@MainActor
final class BeachDiscoveryService: ObservableObject {
    @Published private(set) var results: [SurfBeach] = []
    @Published private(set) var isSearching = false
    @Published private(set) var error: String?
    @Published private(set) var resultHeading = "Beaches"
    private var generation = UUID()
    private var operations: [MKLocalSearch] = []

    func cancel() {
        generation = UUID()
        operations.forEach { $0.cancel() }
        operations = []
        results = []
        error = nil
        isSearching = false
    }

    func find(_ query: String, region: MKCoordinateRegion? = nil) async {
        cancel()
        let token = generation
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isSearching = true
        resultHeading = "Beaches"
        defer { if generation == token { isSearching = false } }
        do {
            var searchRegion = region
            var city: MKMapItem?
            // Resolve cities separately. Address results are NEVER selectable beaches.
            if region == nil {
                let placeRequest = MKLocalSearch.Request()
                placeRequest.naturalLanguageQuery = text
                placeRequest.resultTypes = .address
                let places = try? await run(placeRequest)
                try Task.checkCancellation()
                guard token == generation else { return }
                city = places?.mapItems.first { item in
                    guard let locality = item.placemark.locality else { return false }
                    return Self.normalized(item.name ?? "") == Self.normalized(locality)
                        || Self.normalized(text) == Self.normalized(locality)
                }
                if let city {
                    searchRegion = MKCoordinateRegion(center: city.placemark.coordinate, latitudinalMeters: 40_000, longitudinalMeters: 40_000)
                    resultHeading = "Beaches near \(city.placemark.locality ?? text)"
                }
            }
            let request = Self.request(query: city != nil ? "beaches" : text, region: searchRegion)
            let response = try await run(request)
            try Task.checkCancellation()
            guard token == generation else { return }
            var beaches = response.mapItems.compactMap(Self.beach)
            // A second native beach query helps locales where names are indexed as 'Praia'.
            if beaches.isEmpty, city != nil {
                let local = try await run(Self.request(query: "praias", region: searchRegion))
                try Task.checkCancellation()
                guard token == generation else { return }
                beaches = local.mapItems.compactMap(Self.beach)
            }
            if let searchRegion {
                let centre = CLLocation(latitude: searchRegion.center.latitude, longitude: searchRegion.center.longitude)
                let radius = max(20_000, searchRegion.span.latitudeDelta * 111_000 / 2)
                beaches = beaches.filter { $0.location.distance(from: centre) <= radius }
                beaches.sort { $0.location.distance(from: centre) < $1.location.distance(from: centre) }
            }
            var seen = Set<String>()
            results = beaches.filter { seen.insert($0.id).inserted }
            if results.isEmpty { error = "No named beaches found. Try the city and country, a beach name, or choose a coastal point on the map." }
        } catch {
            guard generation == token, !Task.isCancelled else { return }
            self.error = "Beach search could not finish. Check your connection and try again."
        }
    }

    private func run(_ request: MKLocalSearch.Request) async throws -> MKLocalSearch.Response {
        let operation = MKLocalSearch(request: request)
        operations.append(operation)
        return try await operation.start()
    }
    private static func request(query: String, region: MKCoordinateRegion?) -> MKLocalSearch.Request {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = .pointOfInterest
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.beach])
        if let region { request.region = region }
        return request
    }
    static func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_PT"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static func beach(_ item: MKMapItem) -> SurfBeach? {
        let point = item.placemark.coordinate
        // Explicit POI category prevents a city centre from acquiring a marine forecast.
        guard item.pointOfInterestCategory == .beach, CLLocationCoordinate2DIsValid(point),
              let name = item.name, !name.isEmpty else { return nil }
        return SurfBeach(id: identifier(latitude: point.latitude, longitude: point.longitude), name: name,
                         region: [item.placemark.locality, item.placemark.country].compactMap { $0 }.joined(separator: ", "),
                         latitude: point.latitude, longitude: point.longitude, seawardBearing: nil,
                         timeZoneIdentifier: item.timeZone?.identifier, source: "Apple Maps beach")
    }
    static func identifier(latitude: Double, longitude: Double) -> String {
        String(format: "coordinate:%.5f:%.5f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)
    }
    static func nearby(_ location: CLLocation) async throws -> [SurfBeach] {
        let region = MKCoordinateRegion(center: location.coordinate, latitudinalMeters: 50_000, longitudinalMeters: 50_000)
        let response = try await MKLocalSearch(request: request(query: "beaches", region: region)).start()
        return response.mapItems.compactMap(beach).filter { $0.location.distance(from: location) <= 25_000 }
    }
}
