import SwiftUI

struct BottleDetailView: View {
    @Environment(GPTKManager.self) private var gptkManager
    @Environment(WineBottleManager.self) private var wineBottleManager

    let bottle: WineBottle

    @State private var dxvkInstaller = DXVKInstaller()
    @State private var isLaunchingSteam = false
    @State private var steamError: String?
    @State private var showingDeleteConfirm = false

    private static let wine64 = "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/bin/wine64"
    private static let gptkLib = "/Applications/Game Porting Toolkit.app/Contents/Resources/wine/lib/external"

    var body: some View {
        Form {
            // 기본 정보
            Section("Bottle") {
                LabeledContent("Name", value: bottle.name)
                LabeledContent("Architecture", value: bottle.architecture.uppercased())
                LabeledContent("Windows Version", value: bottle.windowsVersion)
                LabeledContent("Path") {
                    Text(bottle.path.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                LabeledContent("Created", value: bottle.createdAt.formatted(date: .abbreviated, time: .shortened))
            }

            // Steam
            Section("Steam") {
                let steamInstalled = FileManager.default.fileExists(
                    atPath: bottle.path.appendingPathComponent(
                        "drive_c/Program Files (x86)/Steam/Steam.exe").path
                )

                if steamInstalled {
                    HStack {
                        Label("Steam is installed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Spacer()
                        Button(action: launchSteam) {
                            if isLaunchingSteam {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Launching…")
                                }
                            } else {
                                Label("Launch Steam", systemImage: "play.fill")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isLaunchingSteam)
                    }
                } else {
                    Label("Steam not installed", systemImage: "xmark.circle")
                        .foregroundStyle(.secondary)
                }

                if let err = steamError {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            }

            // DXVK
            Section {
                let installed = dxvkInstaller.isInstalled(in: bottle)

                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("DXVK")
                            .font(.headline)
                        Text(installed
                             ? "DX9/DX10/DX11 → Vulkan → Metal (설치됨)"
                             : "DX9/DX10/DX11 지원 — D3DMetal 미지원 게임용")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    switch dxvkInstaller.state {
                    case .idle:
                        if installed {
                            Button("Remove") {
                                Task { await dxvkInstaller.remove(from: bottle) }
                            }
                            .buttonStyle(.bordered)
                            .tint(.red)
                        } else {
                            Button("Install DXVK") {
                                Task { await dxvkInstaller.install(into: bottle) }
                            }
                            .buttonStyle(.borderedProminent)
                        }

                    case .downloading(let p):
                        HStack(spacing: 8) {
                            ProgressView(value: p)
                                .frame(width: 100)
                            Text("\(Int(p * 100))%")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                    case .installing:
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Installing…")
                                .font(.caption)
                        }

                    case .done:
                        Label("Done", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.caption.weight(.semibold))

                    case .failed(let msg):
                        VStack(alignment: .trailing, spacing: 4) {
                            Label("Failed", systemImage: "xmark.circle.fill")
                                .foregroundStyle(.red)
                                .font(.caption.weight(.semibold))
                            Text(msg)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                            Button("Retry") { dxvkInstaller.reset() }
                                .font(.caption)
                        }
                    }
                }
            } header: {
                Text("Graphics Layer")
            } footer: {
                Text("DXVK는 DirectX 9/10/11 게임을 Vulkan을 통해 Metal로 실행합니다. D3DMetal(DX11/12)과 병행 사용 가능합니다.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // Winetricks
            Section("Tools") {
                Button {
                    openWinetricks()
                } label: {
                    Label("Open Winetricks", systemImage: "wrench.and.screwdriver")
                }

                Button {
                    openWineExplorer()
                } label: {
                    Label("Open Wine Explorer", systemImage: "folder")
                }

                Button {
                    NSWorkspace.shared.open(bottle.path)
                } label: {
                    Label("Show in Finder", systemImage: "folder.badge.magnifyingglass")
                }
            }

            // 위험 구역
            Section {
                Button(role: .destructive) {
                    showingDeleteConfirm = true
                } label: {
                    Label("Delete Bottle", systemImage: "trash.fill")
                }
            } header: {
                Text("Danger Zone")
            }
        }
        .formStyle(.grouped)
        .navigationTitle(bottle.name)
        .confirmationDialog(
            "Delete \"\(bottle.name)\"?",
            isPresented: $showingDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete Bottle & Files", role: .destructive) {
                try? FileManager.default.removeItem(at: bottle.path)
                wineBottleManager.deleteBottle(bottle)
            }
            Button("Remove from List Only", role: .destructive) {
                wineBottleManager.deleteBottle(bottle)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone.")
        }
    }

    // MARK: - Actions

    private func launchSteam() {
        isLaunchingSteam = true
        steamError = nil

        let steamExe = bottle.path
            .appendingPathComponent("drive_c/Program Files (x86)/Steam/Steam.exe")
        let windowsSteamPath = "C:\\Program Files (x86)\\Steam\\Steam.exe"

        Task {
            do {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: Self.wine64)
                process.arguments = [windowsSteamPath]
                process.environment = ProcessInfo.processInfo.environment.merging([
                    "WINEPREFIX": bottle.path.path,
                    "WINEARCH": bottle.architecture,
                    "WINEESYNC": "1",
                    "MTL_HUD_ENABLED": "0",
                    "DYLD_FALLBACK_LIBRARY_PATH": Self.gptkLib,
                    "WINEDEBUG": "-all"
                ]) { _, new in new }
                _ = steamExe  // suppress unused warning
                try process.run()
                await MainActor.run { isLaunchingSteam = false }
            } catch {
                await MainActor.run {
                    isLaunchingSteam = false
                    steamError = error.localizedDescription
                }
            }
        }
    }

    private func openWinetricks() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/local/bin/winetricks")
        process.environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": bottle.path.path,
            "WINE": Self.wine64,
            "DYLD_FALLBACK_LIBRARY_PATH": Self.gptkLib
        ]) { _, new in new }
        try? process.run()
    }

    private func openWineExplorer() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Self.wine64)
        process.arguments = ["explorer"]
        process.environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": bottle.path.path,
            "DYLD_FALLBACK_LIBRARY_PATH": Self.gptkLib,
            "WINEDEBUG": "-all"
        ]) { _, new in new }
        try? process.run()
    }
}
