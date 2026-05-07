import Foundation
import Observation

@Observable
@MainActor
final class WineBottleManager {
    struct RepairResult {
        let backupPath: URL?
    }

    var bottles: [WineBottle] = []
    var lastOperationError: String?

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

    func createBottle(name: String, path: URL) async -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return false }

        lastOperationError = nil

        let existingBottle = bottles.first(where: { $0.path == path })
        let bottle = preparedBottle(
            name: trimmedName,
            path: path,
            existingBottle: existingBottle
        )

        do {
            try ensureApplicationSupportDirectory()
            try await initializeBottle(at: path, architecture: bottle.architecture)
            upsertBottle(bottle)
            return true
        } catch {
            lastOperationError = error.localizedDescription
            try? fileManager.removeItem(at: path)
            NSLog("GameOnMac: failed to create bottle at %@: %@", path.path, error.localizedDescription)
            return false
        }
    }

    func repairBottle(_ bottle: WineBottle) async -> RepairResult? {
        lastOperationError = nil

        let backupPath = makeBackupPath(for: bottle.path)
        let hadOriginalFiles = fileManager.fileExists(atPath: bottle.path.path)

        do {
            try ensureApplicationSupportDirectory()

            if hadOriginalFiles {
                try fileManager.moveItem(at: bottle.path, to: backupPath)
            }

            do {
                try await initializeBottle(at: bottle.path, architecture: bottle.architecture)
            } catch {
                try? fileManager.removeItem(at: bottle.path)
                if hadOriginalFiles {
                    try? fileManager.moveItem(at: backupPath, to: bottle.path)
                }
                throw error
            }

            upsertBottle(bottle)
            return RepairResult(backupPath: hadOriginalFiles ? backupPath : nil)
        } catch {
            lastOperationError = error.localizedDescription
            NSLog("GameOnMac: failed to repair bottle at %@: %@", bottle.path.path, error.localizedDescription)
            return nil
        }
    }

    func bottleIssue(for bottle: WineBottle) -> String? {
        BottleValidation.issue(for: bottle)?.localizedDescription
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

    private func preparedBottle(name: String, path: URL, existingBottle: WineBottle?) -> WineBottle {
        guard let existingBottle else {
            return WineBottle(name: name, path: path)
        }

        return WineBottle(
            id: existingBottle.id,
            name: name,
            path: path,
            windowsVersion: existingBottle.windowsVersion,
            architecture: existingBottle.architecture,
            createdAt: existingBottle.createdAt
        )
    }

    private func initializeBottle(at path: URL, architecture: String) async throws {
        try fileManager.createDirectory(at: path, withIntermediateDirectories: true, attributes: nil)

        guard let wine64 = RuntimePaths.resolvedWine64Path() else {
            throw NSError(
                domain: "WineBottleManager",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Unable to locate wine64."]
            )
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: wine64)
        process.currentDirectoryURL = path
        process.arguments = ["wineboot", "--init"]

        var environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": path.path,
            "WINEARCH": architecture,
            "WINEESYNC": "1",
            "WINEDEBUG": "-all"
        ]) { _, new in new }

        if let externalLibPath = RuntimePaths.resolvedGPTKExternalLibPath() {
            environment["DYLD_FALLBACK_LIBRARY_PATH"] = externalLibPath
        }

        process.environment = environment

        let outputPipe = Pipe()
        process.standardError = outputPipe
        process.standardOutput = outputPipe

        try process.run()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { process in
                if process.terminationStatus == 0 {
                    continuation.resume()
                    return
                }

                let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
                let outputText = String(decoding: outputData, as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let description = outputText.isEmpty
                    ? "Bottle initialization failed with exit code \(process.terminationStatus)."
                    : "Bottle initialization failed with exit code \(process.terminationStatus): \(outputText)"

                continuation.resume(throwing: NSError(
                    domain: "WineBottleManager",
                    code: Int(process.terminationStatus),
                    userInfo: [NSLocalizedDescriptionKey: description]
                ))
            }
        }

        try BottleValidation.validateInitializedBottle(at: path)
    }

    private func upsertBottle(_ bottle: WineBottle) {
        if let existingIndex = bottles.firstIndex(where: { $0.path == bottle.path }) {
            bottles[existingIndex] = bottle
        } else {
            bottles.append(bottle)
        }

        bottles.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        saveBottles()
    }

    private func makeBackupPath(for path: URL) -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"

        let backupBaseName = "\(path.lastPathComponent)-backup-\(formatter.string(from: Date()))"
        var candidate = path.deletingLastPathComponent()
            .appendingPathComponent(backupBaseName, isDirectory: true)
        var suffix = 2

        while fileManager.fileExists(atPath: candidate.path) {
            candidate = path.deletingLastPathComponent()
                .appendingPathComponent("\(backupBaseName)-\(suffix)", isDirectory: true)
            suffix += 1
        }

        return candidate
    }
}
