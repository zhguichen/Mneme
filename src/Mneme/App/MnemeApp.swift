import SwiftData
import SwiftUI

@main
struct MnemeApp: App {
    private let modelContainer = MnemeModelContainer.make()

    var body: some Scene {
        WindowGroup {
            AppRootView()
                .modelContainer(modelContainer)
        }
        .defaultSize(width: 1_180, height: 760)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unifiedCompact)
    }
}
