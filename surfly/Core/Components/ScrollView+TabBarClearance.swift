import SwiftUI

extension ScrollView {
    /// Leave room after the last item without clipping content as it passes under the bar.
    func withTabBarClearance() -> some View {
        contentMargins(.bottom, 12, for: .scrollContent)
    }
}
