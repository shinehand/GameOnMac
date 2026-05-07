import Foundation

enum BottleValidation {
    enum Issue: LocalizedError, Equatable {
        case missingInitialization
        case missing32BitSupport

        var errorDescription: String? {
            switch self {
            case .missingInitialization:
                return "This bottle is not initialized correctly. Repair or recreate the bottle and try again."
            case .missing32BitSupport:
                return "This bottle is missing 32-bit Wine support required by Windows launchers. Repair or recreate the bottle and try again."
            }
        }
    }

    static func issue(for bottle: WineBottle) -> Issue? {
        issue(at: bottle.path)
    }

    static func issue(at path: URL) -> Issue? {
        let fileManager = FileManager.default
        let driveC = path.appendingPathComponent("drive_c")
        let system32Kernel = path.appendingPathComponent("drive_c/windows/system32/kernel32.dll")
        let syswow64Kernel = path.appendingPathComponent("drive_c/windows/syswow64/kernel32.dll")

        guard fileManager.fileExists(atPath: driveC.path),
              fileManager.fileExists(atPath: system32Kernel.path) else {
            return .missingInitialization
        }

        guard fileManager.fileExists(atPath: syswow64Kernel.path) else {
            return .missing32BitSupport
        }

        return nil
    }

    static func validateSteamCompatible(_ bottle: WineBottle) throws {
        if let issue = issue(for: bottle) {
            throw issue
        }
    }

    static func validateInitializedBottle(at path: URL) throws {
        if let issue = issue(at: path) {
            throw issue
        }
    }
}
