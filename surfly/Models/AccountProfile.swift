import Foundation

enum AccountType: String, CaseIterable, Identifiable {
    case surfer, school
    var id: String { rawValue }
    var title: String { self == .surfer ? "Sou surfista" : "Sou escola" }
    var profileTitle: String { self == .surfer ? "Surfer" : "Surf school" }
    var symbol: String { self == .surfer ? "figure.surfing" : "building.2" }
    var detail: String { self == .surfer ? "Aprender, surfar e acompanhar a evolução" : "Organizar aulas e acompanhar surfistas" }
}

enum SurfStance: String, CaseIterable, Identifiable {
    case regular, goofy

    var id: String { rawValue }
    var title: String { self == .regular ? "Regular" : "Goofy" }
    var detail: String {
        self == .regular
            ? "Pé esquerdo à frente na prancha"
            : "Pé direito à frente na prancha"
    }
    var symbol: String { self == .regular ? "arrow.left" : "arrow.right" }
}

struct AccountProfile {
    let name: String
    let accountType: AccountType?
    let surfStance: SurfStance?
    let photo: Data?
}
