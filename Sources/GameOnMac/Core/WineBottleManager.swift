import Foundation
import Observation

@Observable
@MainActor
final class WineBottleManager {
    var bottles: [WineBottle] = []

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
        loadBottles()
    }

    // GPTK wine64 경로 (앱 번들 우선, fallback: PATH)
    private static let wine64Path =
        "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/bin/wine64"
    private static let gptkExternalLibPath =
        "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/lib/external"

    func createBottle(name: String, path: URL) async {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }

        let bottle = WineBottle(name: trimmedName, path: path)

        do {
            try ensureApplicationSupportDirectory()
            try fileManager.createDirectory(at: path, withIntermediateDirectories: true, attributes: nil)

            // wineboot --init 으로 prefix 초기화 (GUI 없음)
            let wine64 = fileManager.fileExists(atPath: Self.wine64Path)
                ? Self.wine64Path : "/usr/local/bin/wine64"

            let process = Process()
            process.executableURL = URL(fileURLWithPath: wine64)
            process.arguments = ["wineboot", "--init"]
            process.environment = ProcessInfo.processInfo.environment.merging([
                "WINEPREFIX": path.path,
                "WINEARCH": bottle.architecture,
                "WINEESYNC": "1",
                "DYLD_FALLBACK_LIBRARY_PATH": Self.gptkExternalLibPath,
                "WINEDEBUG": "-all"   // 초기화 중 로그 억제
            ]) { _, new in new }

            do {
                try process.run()
                await withCheckedContinuation { continuation in
                    DispatchQueue.global().async {
                        process.waitUntilExit()
                        continuation.resume()
                    }
                }
            } catch {
                NSLog("GameOnMac: bottle init failed for %@: %@", path.path, error.localizedDescription)
            }

            if let existingIndex = bottles.firstIndex(where: { $0.path == path }) {
                bottles[existingIndex] = bottle
            } else {
                bottles.append(bottle)
                bottles.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            }
            saveBottles()
        } catch {
            NSLog("GameOnMac: failed to create bottle at %@: %@", path.path, error.localizedDescription)
        }
    }

    func deleteBottle(_ bottle: WineBottle) {
        bottles.removeAll { $0.id == bottle.id }
        saveBottles()
    }

    func loadBottles() {
        do {
            try ensureApplicationSupportDirectory()
            let fileURL = bottlesFileURL()

            guard fileManager.fileExists(atPath: fileURL.path) else {
                bottles = []
                return
            }

            let data = try Data(contentsOf: fileURL)
            bottles = try decoder.decode([WineBottle].self, from: data)
        } catch {
            bottles = []
            NSLog("GameOnMac: failed to load bottles: %@", error.localizedDescription)
        }
    }

    func saveBottles() {
        do {
            try ensureApplicationSupportDirectory()
            let data = try encoder.encode(bottles)
            try data.write(to: bottlesFileURL(), options: .atomic)
        } catch {
            NSLog("GameOnMac: failed to save bottles: %@", error.localizedDescription)
        }
    }

    private func applicationSupportDirectory() -> URL {
        fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GameOnMac", isDirectory: true)
    }

    private func bottlesFileURL() -> URL {
        applicationSupportDirectory()
            .appendingPathComponent("bottles.json")
    }

    private func ensureApplicationSupportDirectory() throws {
        try fileManager.createDirectory(
            at: applicationSupportDirectory(),
            withIntermediateDirectories: true,
            attributes: nil
        )
    }
}
