import SwiftUI

struct SettingsView: View {
    @Environment(GPTKManager.self) private var gptkManager
    @Environment(WineBottleManager.self) private var wineBottleManager
    @Environment(UpdateChecker.self) private var updateChecker

    @AppStorage("defaultBottlesPath") private var defaultBottlesPath: String =
        (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GameOnMac/Bottles").path)

    @State private var showingInstallInstructions = false

    var body: some View {
        Form {
            // GPTK 상태
            Section("Game Porting Toolkit") {
                HStack {
                    Label(
                        gptkManager.isInstalled ? "Installed" : "Not Installed",
                        systemImage: gptkManager.isInstalled
                            ? "checkmark.circle.fill" : "xmark.circle.fill"
                    )
                    .foregroundStyle(gptkManager.isInstalled ? .green : .red)

                    Spacer()

                    Button("Re-check") {
                        Task { await gptkManager.checkInstallation() }
                    }
                    .buttonStyle(.bordered)
                }

                if let path = gptkManager.gptkPath {
                    LabeledContent("Path") {
                        Text(path)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }

                if !gptkManager.isInstalled {
                    Button("Show Install Instructions") {
                        showingInstallInstructions = true
                    }
                }
            }

            Section("Runtime Helpers") {
                let ntlmAuthPath = RuntimePaths.resolvedNTLMAuthPath()

                HStack {
                    Label(
                        ntlmAuthPath == nil ? "NTLM helper missing" : "NTLM helper ready",
                        systemImage: ntlmAuthPath == nil
                            ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
                    )
                    .foregroundStyle(ntlmAuthPath == nil ? .orange : .green)

                    Spacer()

                    if let ntlmAuthPath {
                        Text(ntlmAuthPath)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }

                if ntlmAuthPath == nil {
                    Text("Steam and Battle.net logins can fail when `ntlm_auth` is unavailable. Install the Samba/Winbind helper on macOS, for example with `brew install samba`, so Wine can provide NTLM authentication.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // 기본 경로
            Section("Default Bottle Location") {
                HStack {
                    Text(defaultBottlesPath)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .textSelection(.enabled)

                    Spacer()

                    Button("Change…") {
                        if let url = selectDirectory() {
                            defaultBottlesPath = url.path
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }

            // Bottles 요약
            Section("Bottles (\(wineBottleManager.bottles.count))") {
                if wineBottleManager.bottles.isEmpty {
                    Text("No bottles yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(wineBottleManager.bottles) { bottle in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bottle.name).font(.subheadline)
                                Text(bottle.path.path)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(bottle.architecture.uppercased())
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            // 업데이트
            Section("Updates") {
                HStack {
                    switch updateChecker.state {
                    case .idle, .upToDate:
                        Label("Up to date", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    case .checking:
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Checking…")
                        }
                    case .updateAvailable(let release):
                        VStack(alignment: .leading, spacing: 4) {
                            Label("Update available: \(release.tagName)", systemImage: "arrow.down.circle.fill")
                                .foregroundStyle(.blue)
                            Text(release.name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    case .failed:
                        Label("Check failed", systemImage: "xmark.circle")
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if case .updateAvailable(let release) = updateChecker.state {
                        Button("Download") {
                            updateChecker.openReleasePage(release)
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button("Check Now") {
                            Task { await updateChecker.checkForUpdates() }
                        }
                        .buttonStyle(.bordered)
                        .disabled({
                            if case .checking = updateChecker.state { return true }
                            return false
                        }())
                    }
                }

                if let checked = updateChecker.lastChecked {
                    Text("Last checked: \(checked.formatted(.relative(presentation: .named)))")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            // 정보
            Section("About") {
                LabeledContent("Version", value: "0.1.0")
                LabeledContent("Wine", value: "7.7 (GPTK 1.1)")
                LabeledContent("D3DMetal", value: gptkManager.isInstalled ? "Available" : "Unavailable")
                LabeledContent("DXVK", value: "1.10.3 (macOS async build)")
                LabeledContent("winetricks", value: "20260125")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .sheet(isPresented: $showingInstallInstructions) {
            ScrollView {
                Text(gptkManager.installInstructions)
                    .font(.body.monospaced())
                    .padding(24)
                    .textSelection(.enabled)
            }
            .frame(minWidth: 520, minHeight: 320)
        }
    }

    private func selectDirectory() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        return panel.runModal() == .OK ? panel.url : nil
    }
}
