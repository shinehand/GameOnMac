import Foundation
import Observation

@Observable
@MainActor
final class GameLauncher {
    var runningGames: [UUID: Process] = [:]

    func launch(game: Game, bottle: WineBottle, gptkPath: String) async throws {
        if isRunning(game: game) {
            return
        }

        let wineBinaryURL = URL(fileURLWithPath: gptkPath).appendingPathComponent("bin/wine64")
        let executableURL: URL

        if FileManager.default.fileExists(atPath: wineBinaryURL.path) {
            executableURL = wineBinaryURL
        } else {
            executableURL = URL(fileURLWithPath: "/usr/bin/env")
        }

        let process = Process()
        process.executableURL = executableURL
        process.currentDirectoryURL = bottle.path

        if executableURL.path == "/usr/bin/env" {
            process.arguments = ["wine64", game.executablePath]
        } else {
            process.arguments = [game.executablePath]
        }

        // D3DMetal.framework 경로 (GPTK 번들 내부)
        let externalLibPath = URL(fileURLWithPath: gptkPath)
            .appendingPathComponent("lib/external").path

        // DYLD_LIBRARY_PATH에 D3DMetal 경로 추가
        var dyldPaths = [externalLibPath]
        if let existing = ProcessInfo.processInfo.environment["DYLD_LIBRARY_PATH"] {
            dyldPaths.append(existing)
        }

        process.environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": bottle.path.path,
            "WINEARCH": bottle.architecture,
            "WINEESYNC": game.launchOptions.disableESync ? "0" : "1",
            "MTL_HUD_ENABLED": game.launchOptions.showMetalHUD ? "1" : "0",
            "D3DM_SUPPORT_DXR": game.launchOptions.enableDXR ? "1" : "0",
            "ROSETTA_ADVERTISE_AVX": game.launchOptions.enableAVX ? "1" : "0",
            "D3DM_ENABLE_METALFX": game.launchOptions.enableMetalFX ? "1" : "0",
            "DYLD_LIBRARY_PATH": dyldPaths.joined(separator: ":"),
            "DYLD_FALLBACK_LIBRARY_PATH": externalLibPath
        ]) { _, new in new }

        try process.run()
        runningGames[game.id] = process

        let gameID = game.id
        Task { @MainActor in
            await withCheckedContinuation { continuation in
                DispatchQueue.global().async {
                    process.waitUntilExit()
                    continuation.resume()
                }
            }
            self.runningGames.removeValue(forKey: gameID)
        }

        await Task.yield()
    }

    func stop(game: Game) {
        guard let process = runningGames[game.id] else {
            return
        }

        if process.isRunning {
            process.terminate()
        }

        runningGames.removeValue(forKey: game.id)
    }

    func isRunning(game: Game) -> Bool {
        runningGames[game.id]?.isRunning == true
    }
}
