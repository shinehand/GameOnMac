import Darwin
import Foundation
import Observation

struct VerificationError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@MainActor
@main
struct BattleNetInstallerVerification {
    static func main() async {
        setbuf(stdout, nil)

        do {
            try await run()
            print("VERIFY_BNET=CHECK_COMPLETE")
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            fputs("VERIFY_BNET=SCRIPT_FAIL \(message)\n", stderr)
            Darwin.exit(1)
        }
    }

    private static func run() async throws {
        let fileManager = FileManager.default
        let tempRoot = fileManager.temporaryDirectory
            .appendingPathComponent("GameOnMac-BattleNet-Verify-\(UUID().uuidString)", isDirectory: true)
        let bottlePath = tempRoot.appendingPathComponent("BattleNetBottle", isDirectory: true)
        let bottleName = "BattleNetVerify-\(UUID().uuidString.prefix(6))"

        let bottleManager = WineBottleManager()
        let installer = BattleNetInstaller()

        var createdBottle: WineBottle?

        do {
            print("VERIFY_BNET=BOTTLE_CREATING")
            try fileManager.createDirectory(at: tempRoot, withIntermediateDirectories: true)

            guard await bottleManager.createBottle(name: bottleName, path: bottlePath) else {
                throw VerificationError(message: bottleManager.lastOperationError ?? "Bottle creation failed")
            }

            guard let bottle = bottleManager.bottles.first(where: { $0.path == bottlePath }) else {
                throw VerificationError(message: "Bottle manager did not persist the verification bottle")
            }

            createdBottle = bottle
            print("VERIFY_BNET=BOTTLE_READY")

            let installTask = Task { @MainActor in
                await installer.install(into: bottle)
            }

            var printedWaiting = false
            var lastPercent = -1

            while true {
                switch installer.state {
                case .idle:
                    break
                case .downloading(let progress):
                    let percent = Int(progress * 100)
                    if percent != lastPercent {
                        lastPercent = percent
                        print("VERIFY_BNET=DOWNLOADING \(percent)")
                    }
                case .launchingInstaller:
                    if !printedWaiting {
                        printedWaiting = true
                        print("VERIFY_BNET=LAUNCHING")
                    }
                case .waitingForCompletion:
                    if printedWaiting {
                        print("VERIFY_BNET=WAITING")
                        printedWaiting = false
                    }
                case .done, .failed:
                    break
                }

                switch installer.state {
                case .done, .failed:
                    break
                default:
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                    continue
                }
                break
            }

            await installTask.value

            switch installer.state {
            case .done:
                print("VERIFY_BNET=INSTALL_DONE")
            case .failed(let message):
                print("VERIFY_BNET=INSTALL_FAILED")
                print(message)
            default:
                throw VerificationError(message: "Unexpected state: \(installer.state)")
            }
        } catch {
            try await cleanupVerificationArtifacts(
                bottleManager: bottleManager,
                bottle: createdBottle,
                bottlePath: bottlePath,
                tempRoot: tempRoot
            )
            throw error
        }

        try await cleanupVerificationArtifacts(
            bottleManager: bottleManager,
            bottle: createdBottle,
            bottlePath: bottlePath,
            tempRoot: tempRoot
        )
    }

    private static func cleanupVerificationArtifacts(
        bottleManager: WineBottleManager,
        bottle: WineBottle?,
        bottlePath: URL,
        tempRoot: URL
    ) async throws {
        if let bottle {
            bottleManager.deleteBottle(bottle)
        }

        if FileManager.default.fileExists(atPath: bottlePath.path),
           let wineserverPath = RuntimePaths.resolvedWineserverPath()
        {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: wineserverPath)
            process.arguments = ["-k"]
            process.environment = ProcessInfo.processInfo.environment.merging([
                "WINEPREFIX": bottlePath.path,
                "WINEARCH": "win64",
                "WINEESYNC": "1",
                "WINEDEBUG": "-all"
            ]) { _, new in new }

            if let externalLibPath = RuntimePaths.resolvedGPTKExternalLibPath() {
                process.environment?["DYLD_FALLBACK_LIBRARY_PATH"] = externalLibPath
            }

            try? process.run()
            process.waitUntilExit()
        }

        try? FileManager.default.removeItem(at: tempRoot)
    }
}
