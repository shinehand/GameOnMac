import Foundation
import Observation

@Observable
@MainActor
final class GPTKManager {
    var isInstalled = false
    var gptkPath: String?

    // GPTK 3.0 (gcenx/wine cask)가 설치되는 경로
    private static let knownGPTKPaths = [
        "/Applications/Game Porting Toolkit.app/Contents/Resources/wine",
        "/usr/local/opt/game-porting-toolkit",
        "/opt/homebrew/opt/game-porting-toolkit"
    ]

    init() {
        // 앱 시작 시 동기적으로 알려진 경로만 빠르게 확인 (OnboardingView 불필요한 flash 방지)
        for path in Self.knownGPTKPaths {
            let wineBin = URL(fileURLWithPath: path).appendingPathComponent("bin/wine64").path
            if FileManager.default.fileExists(atPath: wineBin) {
                isInstalled = true
                gptkPath = path
                return
            }
        }
    }

    func checkInstallation() async {
        // 1. 알려진 경로 직접 확인 (cask 설치)
        for path in Self.knownGPTKPaths {
            let wineBinary = URL(fileURLWithPath: path).appendingPathComponent("bin/wine64").path
            if FileManager.default.fileExists(atPath: wineBinary) {
                isInstalled = true
                gptkPath = path
                return
            }
        }

        // 2. x86 brew --prefix로 확인
        for brewPath in ["/usr/local/bin/brew", "/opt/homebrew/bin/brew"] {
            guard FileManager.default.fileExists(atPath: brewPath) else { continue }
            do {
                let result = try await AsyncProcessRunner.run(
                    executablePath: brewPath,
                    arguments: ["--prefix", "game-porting-toolkit"]
                )
                let prefix = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                let wineBinary = URL(fileURLWithPath: prefix).appendingPathComponent("bin/wine64").path
                if !prefix.isEmpty, FileManager.default.fileExists(atPath: wineBinary) {
                    isInstalled = true
                    gptkPath = prefix
                    return
                }
            } catch { continue }
        }

        isInstalled = false
        gptkPath = nil
    }

    var installInstructions: String {
        """
        Game Porting Toolkit 3.0 설치 방법:

        1. x86_64 Homebrew 설치 (없는 경우):
           arch -x86_64 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

        2. gcenx/wine tap 추가:
           arch -x86_64 /usr/local/bin/brew tap gcenx/wine

        3. GPTK 3.0 설치:
           arch -x86_64 /usr/local/bin/brew install --cask gcenx/wine/game-porting-toolkit

        4. 설치 확인:
           ls /Applications/Game\\ Porting\\ Toolkit.app/Contents/Resources/wine/bin/wine64
        """
    }
}

struct ProcessResult {
    let terminationStatus: Int32
    let stdout: String
    let stderr: String
}

enum AsyncProcessRunnerError: LocalizedError {
    case failedToLaunch(Error)
    case nonZeroExit(status: Int32, stderr: String)

    var errorDescription: String? {
        switch self {
        case .failedToLaunch(let error):
            return "Failed to launch process: \(error.localizedDescription)"
        case .nonZeroExit(let status, let stderr):
            let message = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if message.isEmpty {
                return "Process exited with status \(status)."
            }
            return "Process exited with status \(status): \(message)"
        }
    }
}

enum AsyncProcessRunner {
    static func run(
        executablePath: String,
        arguments: [String],
        environment: [String: String] = [:],
        currentDirectoryURL: URL? = nil
    ) async throws -> ProcessResult {
        let process = Process()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()

        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        process.currentDirectoryURL = currentDirectoryURL
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }

        return try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { finishedProcess in
                let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                let stdout = String(decoding: stdoutData, as: UTF8.self)
                let stderr = String(decoding: stderrData, as: UTF8.self)

                if finishedProcess.terminationStatus == 0 {
                    continuation.resume(
                        returning: ProcessResult(
                            terminationStatus: finishedProcess.terminationStatus,
                            stdout: stdout,
                            stderr: stderr
                        )
                    )
                } else {
                    continuation.resume(
                        throwing: AsyncProcessRunnerError.nonZeroExit(
                            status: finishedProcess.terminationStatus,
                            stderr: stderr
                        )
                    )
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: AsyncProcessRunnerError.failedToLaunch(error))
            }
        }
    }
}
