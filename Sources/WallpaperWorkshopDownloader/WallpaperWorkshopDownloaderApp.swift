import SwiftUI

private enum StorefrontWindow {
    static let id = "storefront"
}

@main
struct WallpaperWorkshopDownloaderApp: App {
    @StateObject private var model = WorkshopViewModel()
    @StateObject private var player = WallpaperPlayerController()

    var body: some Scene {
        WindowGroup(id: StorefrontWindow.id) {
            ContentView()
                .environmentObject(model)
                .environmentObject(player)
                .frame(minWidth: 980, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1240, height: 790)
        .commands {
            StorefrontCommands()
        }
    }
}

private struct StorefrontCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Открыть витрину") {
                openWindow(id: StorefrontWindow.id)
            }
            .keyboardShortcut("n")
        }
    }
}
