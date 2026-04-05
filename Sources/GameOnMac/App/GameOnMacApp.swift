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
    @State private var compatSync = RemoteCompatibilitySync()

    var body: some Scene {
        // 메인 윈도우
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
                .environment(compatSync)
                .task {
                    // 앱 시작 시 원격 호환성 DB 동기화 (백그라운드)
                    await compatSync.sync()
                }
        }
        .defaultSize(width: 1200, height: 780)

        // 메뉴바 아이템
        MenuBarExtra("GameOnMac", systemImage: "gamecontroller.fill") {
            GameOnMacMenuBar()
                .environment(gptkManager)
                .environment(wineBottleManager)
                .environment(gameLibrary)
                .environment(gameLauncher)
        }
        .menuBarExtraStyle(.window)

        // 설정 창
        Settings {
            SettingsView()
                .environment(gptkManager)
                .environment(wineBottleManager)
                .environment(updateChecker)
                .frame(width: 560)
        }
    }
}
