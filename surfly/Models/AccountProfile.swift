import Foundation

enum AccountType: String, CaseIterable, Identifiable {
    case surfer, school
    var id: String { rawValue }
    var title: String { self == .surfer ? "Sou surfista" : "Sou escola" }
    var profileTitle: String { self == .surfer ? "Surfer" : "Surf school" }
    var symbol: String { self == .surfer ? "figure.surfing" : "building.2" }
    var detail: String { self == .surfer ? "Aprender, surfar e acompanhar a evolução" : "Organizar aulas e acompanhar surfistas" }
}

struct AccountProfile {
    let name: String
    let accountType: AccountType?
    let photo: Data?
}
