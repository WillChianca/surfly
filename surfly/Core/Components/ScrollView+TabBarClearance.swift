import SwiftUI

extension ScrollView {
    /// Keep the viewport inside the tab's safe area, including during a scroll.
    /// The small outer gap is separate from the system-managed bar height.
    func withTabBarClearance() -> some View {
        clipped()
            .padding(.bottom, 8)
    }
}
