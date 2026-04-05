import SwiftUI
import UniformTypeIdentifiers

struct AddGameView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameLibrary.self) private var gameLibrary
    @Environment(WineBottleManager.self) private var wineBottleManager

    @State private var gameName = ""
    @State private var executableURL: URL?
    @State private var selectedBottleID: UUID?
    @State private var launchOptions = LaunchOptions.default
    @State private var showingFileImporter = false

    // CompatibilityDB 매칭 결과
    @State private var compatEntry: CompatibilityDB.Entry? = nil
    @State private var didApplyRecommended = false

    var body: some View {
        NavigationStack {
            Form {
                // 게임 정보
                Section("Game") {
                    TextField("Game name", text: $gameName)
                        .onChange(of: gameName) { lookupCompatibility() }

                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(executableURL?.lastPathComponent ?? "No executable selected")
                                .font(.subheadline)
                            Text(executableURL?.path ?? "Choose a Windows .exe file.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Button("Choose .exe…") { showingFileImporter = true }
                            .buttonStyle(.bordered)
                    }

                    Picker("Bottle", selection: $selectedBottleID) {
                        Text("Select a bottle…").tag(nil as UUID?)
                        ForEach(wineBottleManager.bottles) { bottle in
                            Text(bottle.name).tag(Optional(bottle.id))
                        }
                    }
                }

                // CompatibilityDB 매칭 결과
                if let entry = compatEntry {
                    Section {
                        HStack(spacing: 12) {
                            Text(entry.rating.emoji)
                                .font(.title2)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(entry.rating.rawValue)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(ratingColor(entry.rating))
                                    Text("on \(entry.testedOn) / GPTK \(entry.gptkVersion)")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                                Text(entry.notes)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if !didApplyRecommended {
                                Button("Apply") {
                                    launchOptions = entry.recommendedOptions
                                    didApplyRecommended = true
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            } else {
                                Label("Applied", systemImage: "checkmark.circle.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.green)
                            }
                        }
                    } header: {
                        Text("Compatibility")
                    } footer: {
                        Text("Based on community reports. Tap Apply to use recommended settings.")
                            .font(.caption)
                    }
                }

                // 실행 옵션
                Section {
                    Toggle("Show Metal HUD", isOn: $launchOptions.showMetalHUD)
                    Toggle("Enable DXR (M3+ only)", isOn: $launchOptions.enableDXR)
                    Toggle("Advertise AVX (macOS 15+)", isOn: $launchOptions.enableAVX)
                    Toggle("Enable MetalFX Upscaling", isOn: $launchOptions.enableMetalFX)
                    Toggle("Disable ESync", isOn: $launchOptions.disableESync)
                } header: {
                    Text("Launch Options")
                } footer: {
                    Text("D3DMetal handles DX11/DX12. Install DXVK in the bottle for DX9/DX10 games.")
                        .font(.caption)
                }
            }
            .navigationTitle("Add Game")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { saveGame() }
                        .disabled(!canSave)
                }
            }
        }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.exe, .item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result {
                executableURL = urls.first
                // 파일명에서 게임 이름 자동 채우기
                if gameName.isEmpty, let name = urls.first?.deletingPathExtension().lastPathComponent {
                    gameName = name
                        .replacingOccurrences(of: "_", with: " ")
                        .replacingOccurrences(of: "-", with: " ")
                }
            }
        }
        .onAppear {
            // 첫 Bottle 자동 선택
            if selectedBottleID == nil {
                selectedBottleID = wineBottleManager.bottles.first?.id
            }
        }
    }

    // MARK: - Helpers

    private var canSave: Bool {
        !gameName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        executableURL != nil &&
        selectedBottleID != nil
    }

    private func lookupCompatibility() {
        let trimmed = gameName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else { compatEntry = nil; return }
        compatEntry = CompatibilityDB.find(name: trimmed)
            ?? CompatibilityDB.search(query: trimmed).first
        didApplyRecommended = false
    }

    private func saveGame() {
        guard let executableURL, let selectedBottleID else { return }

        let game = Game(
            name: gameName.trimmingCharacters(in: .whitespacesAndNewlines),
            executablePath: windowsPath(for: executableURL),
            bottleID: selectedBottleID,
            launchOptions: launchOptions
        )
        gameLibrary.addGame(game)
        dismiss()
    }

    private func windowsPath(for url: URL) -> String {
        "Z:" + url.path.replacingOccurrences(of: "/", with: "\\")
    }

    private func ratingColor(_ rating: CompatibilityDB.Rating) -> Color {
        switch rating {
        case .platinum: return .cyan
        case .gold:     return .yellow
        case .silver:   return .gray
        case .bronze:   return .orange
        case .broken:   return .red
        }
    }
}

private extension UTType {
    static var exe: UTType { UTType(filenameExtension: "exe") ?? .data }
}
