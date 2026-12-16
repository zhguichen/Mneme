import SwiftUI

struct AppRootView: View {
    var body: some View {
#if os(macOS)
        LibraryRootView()
            .frame(minWidth: 860, minHeight: 560)
            .tint(MnemeTheme.accent)
#else
        LibraryRootView()
            .tint(MnemeTheme.accent)
#endif
    }
}
