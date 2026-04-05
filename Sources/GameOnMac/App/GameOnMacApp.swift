import SwiftUI

@main
struct GameOnMacApp: App {
    @State private var gptkManager = GPTKManager()
    @State private var wineBottleManager = WineBottleManager()
    @State private var gameLibrary = GameLibrary()
    @State private var gameLauncher = GameLauncher()
    @State private var steamInstaller = SteamInstaller()
    @State private var artworkManager = ArtworkManager()
    @State private var logManager = GameLogManager()
    @State private var updateChecker = UpdateChecker()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(gptkManager)
                .environment(wineBottleManager)
                .environment(gameLibrary)
                .environment(gameLauncher)
                .environment(steamInstaller)
                .environment(artworkManager)
                .environment(logManager)
                .environment(updateChecker)
        }
        .defaultSize(width: 1200, height: 780)

        Settings {
            SettingsView()
                .environment(gptkManager)
                .environment(wineBottleManager)
                .environment(updateChecker)
                .frame(width: 560)
        }
    }
}
