import Foundation

/// Steam 라이브러리에서 설치된 게임을 스캔합니다.
struct SteamGameScanner {

    struct SteamGame {
        let appID: String
        let name: String
        let installDir: String   // Steam 내 폴더명
        let executablePath: String  // Windows 경로 (wine용)
    }

    /// bottle 안의 Steam 라이브러리를 스캔해서 설치된 게임 목록 반환
    func scan(bottle: WineBottle) -> [SteamGame] {
        let steamPath = bottle.path
            .appendingPathComponent("drive_c/Program Files (x86)/Steam")

        // steamapps 폴더들 수집 (기본 + 추가 라이브러리)
        var steamAppsDirs: [URL] = []

        let defaultApps = steamPath.appendingPathComponent("steamapps")
        if FileManager.default.fileExists(atPath: defaultApps.path) {
            steamAppsDirs.append(defaultApps)
        }

        // libraryfolders.vdf 에서 추가 라이브러리 경로 파싱
        let libraryVDF = defaultApps.appendingPathComponent("libraryfolders.vdf")
        if let extraPaths = parseLibraryFolders(vdf: libraryVDF) {
            steamAppsDirs += extraPaths.map { $0.appendingPathComponent("steamapps") }
        }

        var games: [SteamGame] = []
        for dir in steamAppsDirs {
            games += scanSteamAppsDir(dir, bottlePath: bottle.path)
        }
        return games
    }

    // MARK: - Private

    private func scanSteamAppsDir(_ dir: URL, bottlePath: URL) -> [SteamGame] {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: nil
        ) else { return [] }

        return contents.compactMap { url -> SteamGame? in
            guard url.pathExtension == "acf" else { return nil }
            return parseACF(at: url, bottlePath: bottlePath, steamAppsDir: dir)
        }
    }

    /// appmanifest_XXXXX.acf 파싱
    private func parseACF(at url: URL, bottlePath: URL, steamAppsDir: URL) -> SteamGame? {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return nil }

        let appID    = extractVDFValue(content, key: "appid")    ?? ""
        let name     = extractVDFValue(content, key: "name")     ?? url.lastPathComponent
        let installDir = extractVDFValue(content, key: "installdir") ?? ""

        guard !appID.isEmpty, !installDir.isEmpty else { return nil }

        // 실제 실행파일 찾기
        let installPath = steamAppsDir.appendingPathComponent("common/\(installDir)")
        let exePath = findMainExecutable(in: installPath)

        // Windows 경로로 변환 (Z: = 맥 루트)
        let windowsInstallPath = "Z:" + installPath.path.replacingOccurrences(of: "/", with: "\\")
        let windowsExePath = exePath.map {
            "Z:" + $0.path.replacingOccurrences(of: "/", with: "\\")
        } ?? windowsInstallPath + "\\\(installDir).exe"

        return SteamGame(
            appID: appID,
            name: name,
            installDir: installDir,
            executablePath: windowsExePath
        )
    }

    /// libraryfolders.vdf에서 추가 Steam 라이브러리 경로 추출
    private func parseLibraryFolders(vdf: URL) -> [URL]? {
        guard let content = try? String(contentsOf: vdf, encoding: .utf8) else { return nil }
        var paths: [URL] = []

        // "path"  "/some/path" 패턴 매칭
        let pattern = #""path"\s+"([^"]+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let matches = regex.matches(in: content, range: NSRange(content.startIndex..., in: content))

        for match in matches {
            if let range = Range(match.range(at: 1), in: content) {
                let path = String(content[range])
                    .replacingOccurrences(of: "\\\\", with: "/")
                paths.append(URL(fileURLWithPath: path))
            }
        }
        return paths.isEmpty ? nil : paths
    }

    /// 게임 폴더에서 메인 .exe 파일 추측
    private func findMainExecutable(in dir: URL) -> URL? {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.fileSizeKey]
        ) else { return nil }

        // 최상위 폴더의 exe 중 가장 큰 파일 (런처/게임 본체)
        let exes = contents.filter { $0.pathExtension.lowercased() == "exe" }
        return exes.max {
            let s1 = (try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let s2 = (try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return s1 < s2
        }
    }

    /// VDF 파일에서 key에 해당하는 값 추출
    private func extractVDFValue(_ content: String, key: String) -> String? {
        let pattern = "\"\(key)\"\\s+\"([^\"]+)\""
        guard let regex = try? NSRegularExpression(
            pattern: pattern, options: .caseInsensitive
        ) else { return nil }

        let range = NSRange(content.startIndex..., in: content)
        guard let match = regex.firstMatch(in: content, range: range),
              let valueRange = Range(match.range(at: 1), in: content)
        else { return nil }

        return String(content[valueRange])
    }
}
