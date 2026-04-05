import SwiftUI

@main
struct GameOnMacApp: App {
    @State private var gptkManager = GPTKManager()
    @State private var wineBottleManager = WineBottleManager()
    @State private var gameLibrary = GameLibrary()
    @State private var gameLauncher = GameLauncher()
    @State private var steamInstaller = SteamInstaller()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(gptkManager)
                .environment(wineBottleManager)
                .environment(gameLibrary)
                .environment(gameLauncher)
                .environment(steamInstaller)
        }
        Settings {
            SettingsView()
                .environment(gptkManager)
                .environment(wineBottleManager)
                .frame(width: 560)
        }
        .defaultSize(width: 1180, height: 760)
    }
}
