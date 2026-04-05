import Foundation
import Observation

@Observable
@MainActor
final class GameLibrary {
    var games: [Game] = []

    private let fileManager = FileManager.default
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init() {
        loadGames()
    }

    func addGame(_ game: Game) {
        games.append(game)
        games.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        saveGames()
    }

    func removeGame(_ game: Game) {
        games.removeAll { $0.id == game.id }
        saveGames()
    }

    func updateGame(_ game: Game) {
        guard let index = games.firstIndex(where: { $0.id == game.id }) else {
            return
        }
        games[index] = game
        games.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        saveGames()
    }

    func loadGames() {
        do {
            try ensureApplicationSupportDirectory()
            let fileURL = gamesFileURL()

            guard fileManager.fileExists(atPath: fileURL.path) else {
                games = []
                return
            }

            let data = try Data(contentsOf: fileURL)
            games = try decoder.decode([Game].self, from: data)
        } catch {
            games = []
            NSLog("GameOnMac: failed to load games: %@", error.localizedDescription)
        }
    }

    func saveGames() {
        do {
            try ensureApplicationSupportDirectory()
            let data = try encoder.encode(games)
            try data.write(to: gamesFileURL(), options: .atomic)
        } catch {
            NSLog("GameOnMac: failed to save games: %@", error.localizedDescription)
        }
    }

    private func applicationSupportDirectory() -> URL {
        fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GameOnMac", isDirectory: true)
    }

    private func gamesFileURL() -> URL {
        applicationSupportDirectory()
            .appendingPathComponent("games.json")
    }

    private func ensureApplicationSupportDirectory() throws {
        try fileManager.createDirectory(
            at: applicationSupportDirectory(),
            withIntermediateDirectories: true,
            attributes: nil
        )
    }
}
