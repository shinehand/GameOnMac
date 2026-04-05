import Foundation
import Observation

/// DXVK-macOS를 Wine bottle에 설치합니다.
/// DX9/DX10/DX11 → Vulkan → Metal(MoltenVK) 경로로 D3DMetal 미지원 게임을 커버합니다.
@Observable
@MainActor
final class DXVKInstaller {

    enum State: Equatable {
        case idle
        case downloading(progress: Double)
        case installing
        case done
        case failed(String)
    }

    var state: State = .idle

    private static let dxvkRelease = "v1.10.3-20230507-repack"
    private static let dxvkURL = "https://github.com/Gcenx/DXVK-macOS/releases/download/\(dxvkRelease)/dxvk-macOS-async-\(dxvkRelease)-builtin.tar.gz"
    private static let wine64 = "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/bin/wine64"
    private static let gptkLib = "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/lib/external"

    // 캐시 경로
    private static var cacheDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GameOnMac/dxvk", isDirectory: true)
    }

    func isInstalled(in bottle: WineBottle) -> Bool {
        // system32에 dxvk d3d11.dll이 있으면 설치된 것
        let dll = bottle.path
            .appendingPathComponent("drive_c/windows/system32/d3d11.dll")
        return FileManager.default.fileExists(atPath: dll.path)
    }

    func install(into bottle: WineBottle) async {
        state = .downloading(progress: 0)
        do {
            let tarball = try await ensureDXVK { [weak self] p in
                Task { @MainActor in self?.state = .downloading(progress: p) }
            }
            state = .installing
            let dxvkDir = try extractDXVK(tarball: tarball)
            try await runSetupDXVK(dxvkDir: dxvkDir, bottle: bottle)
            state = .done
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func remove(from bottle: WineBottle) async {
        state = .installing
        do {
            try await runSetupDXVK(dxvkDir: nil, bottle: bottle, uninstall: true)
            state = .idle
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func reset() { state = .idle }

    // MARK: - Private

    /// 캐시에 없으면 다운로드, 있으면 재사용
    private func ensureDXVK(progress: @escaping (Double) -> Void) async throws -> URL {
        let dest = Self.cacheDir.appendingPathComponent("dxvk-builtin.tar.gz")
        try FileManager.default.createDirectory(at: Self.cacheDir, withIntermediateDirectories: true)

        if FileManager.default.fileExists(atPath: dest.path) {
            return dest
        }

        guard let url = URL(string: Self.dxvkURL) else { throw URLError(.badURL) }
        let (asyncBytes, response) = try await URLSession.shared.bytes(from: url)
        let total = response.expectedContentLength
        var downloaded: Int64 = 0
        var buffer = Data()

        for try await byte in asyncBytes {
            buffer.append(byte)
            downloaded += 1
            if downloaded % 65536 == 0, total > 0 {
                progress(Double(downloaded) / Double(total))
            }
        }
        try buffer.write(to: dest)
        return dest
    }

    /// tarball 압축 해제 → dxvk 폴더 URL 반환
    private func extractDXVK(tarball: URL) throws -> URL {
        let extractDir = Self.cacheDir.appendingPathComponent("extracted", isDirectory: true)
        try? FileManager.default.removeItem(at: extractDir)
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["xzf", tarball.path, "-C", extractDir.path, "--strip-components=1"]
        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw NSError(domain: "DXVKInstaller", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "tar extraction failed"])
        }
        return extractDir
    }

    /// DXVK DLL을 Wine prefix에 복사 (builtin 방식 - setup_dxvk.sh 불필요)
    private func runSetupDXVK(dxvkDir: URL?, bottle: WineBottle, uninstall: Bool = false) async throws {
        let fm = FileManager.default

        let system32 = bottle.path.appendingPathComponent("drive_c/windows/system32")
        let syswow64 = bottle.path.appendingPathComponent("drive_c/windows/syswow64")

        // 디렉토리 확인
        guard fm.fileExists(atPath: system32.path) else {
            throw NSError(domain: "DXVKInstaller", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: "Wine prefix not initialized (system32 missing). Create and initialize the bottle first."])
        }

        let dlls64 = ["d3d11.dll", "d3d10core.dll"]
        let dlls32 = ["d3d11.dll", "d3d10core.dll"]

        if uninstall {
            // DLL 삭제
            for dll in dlls64 { try? fm.removeItem(at: system32.appendingPathComponent(dll)) }
            if fm.fileExists(atPath: syswow64.path) {
                for dll in dlls32 { try? fm.removeItem(at: syswow64.appendingPathComponent(dll)) }
            }
            return
        }

        guard let dir = dxvkDir else {
            throw NSError(domain: "DXVKInstaller", code: 4,
                          userInfo: [NSLocalizedDescriptionKey: "DXVK directory not found"])
        }

        let x64Dir = dir.appendingPathComponent("x86_64-windows")
        let x32Dir = dir.appendingPathComponent("i386-windows")

        // 64비트 DLL → system32
        for dll in dlls64 {
            let src = x64Dir.appendingPathComponent(dll)
            let dst = system32.appendingPathComponent(dll)
            if fm.fileExists(atPath: src.path) {
                try? fm.removeItem(at: dst)
                try fm.copyItem(at: src, to: dst)
            }
        }

        // 32비트 DLL → syswow64 (존재하는 경우)
        if fm.fileExists(atPath: syswow64.path) {
            for dll in dlls32 {
                let src = x32Dir.appendingPathComponent(dll)
                let dst = syswow64.appendingPathComponent(dll)
                if fm.fileExists(atPath: src.path) {
                    try? fm.removeItem(at: dst)
                    try fm.copyItem(at: src, to: dst)
                }
            }
        }

        // Wine registry에 dlloverride 등록 (native,builtin 순서)
        try await registerDXVKInRegistry(bottle: bottle, dlls: dlls64 + dlls32)
    }

    /// Wine reg 명령으로 DXVK DLL override 등록
    private func registerDXVKInRegistry(bottle: WineBottle, dlls: [String]) async throws {
        let wine64 = FileManager.default.fileExists(atPath: Self.wine64)
            ? Self.wine64 : "/usr/local/bin/wine64"

        // reg add로 DllOverrides 키 설정
        for dll in Set(dlls) {
            let dllName = (dll as NSString).deletingPathExtension
            let process = Process()
            process.executableURL = URL(fileURLWithPath: wine64)
            process.arguments = [
                "reg", "add",
                "HKEY_CURRENT_USER\\Software\\Wine\\DllOverrides",
                "/v", dllName, "/d", "native,builtin", "/f"
            ]
            process.environment = ProcessInfo.processInfo.environment.merging([
                "WINEPREFIX": bottle.path.path,
                "DYLD_FALLBACK_LIBRARY_PATH": Self.gptkLib,
                "WINEDEBUG": "-all"
            ]) { _, new in new }
            try process.run()
            process.waitUntilExit()
        }
    }
}
