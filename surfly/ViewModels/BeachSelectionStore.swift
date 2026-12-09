import Foundation
import Combine
internal import CoreLocation

@MainActor
final class BeachSelectionStore: ObservableObject {
    @Published private(set) var selected: SurfBeach?
    @Published private(set) var recent: [SurfBeach] = []
    @Published private(set) var favourites: [SurfBeach] = []
    @Published var followsLocation = false
    // Following GPS is a preference. Only a completed lookup can establish a match.
    private enum NearbySearch {
        case idle, searching, matched, offlineMatch, noMatches, failed
    }
    @Published private var search: NearbySearch = .idle
    var findingNearest: Bool { search == .searching }

    var selectionLabel: String {
        switch search {
        case .matched: "Closest beach found"
        case .offlineMatch: "Closest catalogue beach"
        default: selected == nil ? "Beach" : "Selected beach"
        }
    }

    var message: String? {
        switch search {
        case .idle, .matched: nil
        case .searching: selected == nil ? nil : "Looking for nearby beaches…"
        case .offlineMatch: "Online search failed. Showing a beach from the regional catalogue."
        case .noMatches:
            selected == nil
                ? "No matches within 25 km. Search by name or explore the map."
                : "Nearby search returned no matches. Your previous beach is still selected."
        case .failed:
            selected == nil
                ? "Nearby search failed. Try again or choose a beach on the map."
                : "Nearby search failed. Your previous beach is still selected."
        }
    }
    private var revision = UUID()
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        recent = Self.read([SurfBeach].self, key: "beaches.recent", defaults: defaults) ?? []
        favourites = Self.read([SurfBeach].self, key: "beaches.favourites", defaults: defaults) ?? []
        selected = Self.read(SurfBeach.self, key: "beaches.selected", defaults: defaults)
    }

    func select(_ beach: SurfBeach) {
        setSelection(beach, source: .idle)
    }

    private func setSelection(_ beach: SurfBeach, source: NearbySearch) {
        revision = UUID()
        selected = beach
        followsLocation = source == .matched || source == .offlineMatch
        search = source
        recent.removeAll { $0.id == beach.id }
        recent.insert(beach, at: 0)
        recent = Array(recent.prefix(20))
        save(beach, key: "beaches.selected")
        save(recent, key: "beaches.recent")
    }

    func toggleFavourite(_ beach: SurfBeach) {
        if favourites.contains(where: { $0.id == beach.id }) { favourites.removeAll { $0.id == beach.id } }
        else { favourites.append(beach) }
        save(favourites, key: "beaches.favourites")
    }

    func findNearest(to fix: CLLocation?,
                     lookup: @MainActor (CLLocation) async throws -> [SurfBeach] = BeachDiscoveryService.nearby) async {
        guard !Task.isCancelled, followsLocation else { return }
        let token = UUID()
        revision = token
        guard let fix else { search = .idle; return }
        search = .searching
        defer { if revision == token, search == .searching { search = .idle } }
        let local = SurfBeach.catalogue.filter { $0.location.distance(from: fix) <= 25_000 }
        do {
            let found = try await lookup(fix)
            guard revision == token, followsLocation, !Task.isCancelled else { return }
            if let nearest = (found + local).min(by: { $0.location.distance(from: fix) < $1.location.distance(from: fix) }) {
                setSelection(nearest, source: .matched)
            } else {
                search = .noMatches
            }
        } catch {
            guard revision == token, followsLocation, !Task.isCancelled else { return }
            if let nearest = local.min(by: { $0.location.distance(from: fix) < $1.location.distance(from: fix) }) {
                setSelection(nearest, source: .offlineMatch)
            } else { search = .failed }
        }
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
    private static func read<T: Decodable>(_ type: T.Type, key: String, defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
