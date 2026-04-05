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

    var body: some View {
        NavigationStack {
            Form {
                Section("Game") {
                    TextField("Game name", text: $gameName)

                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(executableURL?.lastPathComponent ?? "No executable selected")
                            Text(executableURL?.path ?? "Choose a Windows executable.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }

                        Spacer()

                        Button("Choose .exe") {
                            showingFileImporter = true
                        }
                    }

                    Picker("Bottle", selection: $selectedBottleID) {
                        Text("Select a bottle").tag(nil as UUID?)
                        ForEach(wineBottleManager.bottles) { bottle in
                            Text(bottle.name).tag(Optional(bottle.id))
                        }
                    }
                }

                Section("Launch Options") {
                    Toggle("Show Metal HUD", isOn: $launchOptions.showMetalHUD)
                    Toggle("Enable DXR", isOn: $launchOptions.enableDXR)
                    Toggle("Advertise AVX", isOn: $launchOptions.enableAVX)
                    Toggle("Enable MetalFX", isOn: $launchOptions.enableMetalFX)
                    Toggle("Disable ESync", isOn: $launchOptions.disableESync)
                }
            }
            .navigationTitle("Add Game")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveGame()
                    }
                    .disabled(!canSave)
                }
            }
        }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.exe, .item],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                executableURL = urls.first
            case .failure:
                executableURL = nil
            }
        }
    }

    private var canSave: Bool {
        !gameName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        executableURL != nil &&
        selectedBottleID != nil
    }

    private func saveGame() {
        guard let executableURL, let selectedBottleID else {
            return
        }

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
        let normalizedPath = url.path.replacingOccurrences(of: "/", with: "\\")
        return #"Z:\#(normalizedPath)"#
    }
}

private extension UTType {
    static var exe: UTType {
        UTType(filenameExtension: "exe") ?? .data
    }
}
