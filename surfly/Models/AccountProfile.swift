import Foundation

enum AccountType: String, CaseIterable, Identifiable {
    case surfer, school
    var id: String { rawValue }
    var title: String { self == .surfer ? "I’m a surfer" : "I represent a surf school" }
    var profileTitle: String { self == .surfer ? "Surfer" : "Surf school" }
    var symbol: String { self == .surfer ? "figure.surfing" : "building.2" }
    var detail: String { self == .surfer ? "Learn to surf and track your progress" : "Organise lessons and follow surfers’ progress" }
}

enum SurfStance: String, CaseIterable, Identifiable {
    case regular, goofy

    var id: String { rawValue }
    var title: String { self == .regular ? "Regular" : "Goofy" }
    var detail: String {
        self == .regular
            ? "Left foot forward on the board"
            : "Right foot forward on the board"
    }
    var symbol: String { self == .regular ? "arrow.left" : "arrow.right" }
}

struct AccountProfile {
    let name: String
    let accountType: AccountType?
    let surfStance: SurfStance?
    let photo: Data?
}
