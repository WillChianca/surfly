import SwiftUI

/// Display bands for the existing planning index; the score formula is unchanged.
enum SurfingLevel: String, CaseIterable {
    case beginner = "Beginner", intermediary = "Intermediary", pro = "Pro"
    case notRecommended = "Surf not recommended"

    static func classify(_ score: Int) -> Self {
        switch score {
        case 75...: .beginner
        case 60..<75: .intermediary
        case 30..<60: .pro
        default: .notRecommended
        }
    }
    var color: Color {
        switch self {
        case .beginner: Color(red: 0.12, green: 0.52, blue: 0.33)
        case .intermediary: Color(red: 0.96, green: 0.77, blue: 0.27)
        case .pro: Color(red: 0.76, green: 0.23, blue: 0.24)
        case .notRecommended: Color(red: 0.38, green: 0.43, blue: 0.45)
        }
    }
    var foreground: Color { self == .intermediary ? SurflyTheme.darkSlate : .white }
    var symbol: String {
        switch self {
        case .beginner: "leaf"
        case .intermediary: "water.waves"
        case .pro: "bolt"
        case .notRecommended: "hand.raised"
        }
    }
    var explanation: String {
        switch self {
        case .beginner: "Gentler forecast conditions for an instructor-led beginner session."
        case .intermediary: "Mixed conditions. Experience and a local assessment are important."
        case .pro: "Demanding forecast conditions. This label is not a recommendation to enter the water."
        case .notRecommended: "The planning index does not recommend a surf session in these conditions."
        }
    }
}
