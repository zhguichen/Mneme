import SwiftData
import SwiftUI

@main
struct MnemeApp: App {
#if os(macOS)
    @NSApplicationDelegateAdaptor(ApplicationDelegate.self) private var applicationDelegate
#endif
    private let modelContainer = MnemeModelContainer.make()

    var body: some Scene {
#if os(macOS)
        WindowGroup {
            AppRootView()
                .modelContainer(modelContainer)
        }
        .defaultSize(width: 1_180, height: 760)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unifiedCompact)
#else
        WindowGroup {
            AppRootView()
                .modelContainer(modelContainer)
        }
#endif
    }
}
