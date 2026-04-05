import SwiftUI

struct SteamInstallView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(WineBottleManager.self) private var wineBottleManager

    @State private var installer = SteamInstaller()
    @State private var selectedBottleID: UUID?

    var body: some View {
        VStack(spacing: 24) {
            // Header
            HStack(spacing: 14) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Install Steam")
                        .font(.title2.bold())
                    Text("Downloads and installs Steam into a Wine bottle.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            // Bottle picker
            if wineBottleManager.bottles.isEmpty {
                ContentUnavailableView(
                    "No Bottles",
                    systemImage: "shippingbox",
                    description: Text("Create a bottle first from the Bottles tab.")
                )
                .frame(height: 140)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Install into bottle")
                        .font(.headline)

                    Picker("Bottle", selection: $selectedBottleID) {
                        Text("Select a bottle…").tag(nil as UUID?)
                        ForEach(wineBottleManager.bottles) { bottle in
                            HStack {
                                Text(bottle.name)
                                if steamAlreadyInstalled(bottle) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                }
                            }.tag(Optional(bottle.id))
                        }
                    }
                    .pickerStyle(.menu)

                    if let id = selectedBottleID,
                       let bottle = wineBottleManager.bottles.first(where: { $0.id == id }),
                       steamAlreadyInstalled(bottle) {
                        Label("Steam is already installed in this bottle.", systemImage: "checkmark.circle")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
            }

            // Progress / status
            switch installer.state {
            case .idle:
                EmptyView()
            case .downloading(let progress):
                VStack(alignment: .leading, spacing: 6) {
                    Text("Downloading Steam…")
                        .font(.subheadline)
                    ProgressView(value: progress)
                    Text("\(Int(progress * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            case .installing:
                VStack(spacing: 8) {
                    ProgressView()
                    Text("Installing Steam into bottle…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            case .done:
                Label("Steam installed successfully!", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.subheadline.weight(.semibold))
            case .failed(let msg):
                Label(msg, systemImage: "xmark.circle.fill")
                    .foregroundStyle(.red)
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
            }

            Spacer()

            // Buttons
            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)

                Spacer()

                if installer.state == .done {
                    Button("Done") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Install") {
                        Task {
                            guard let id = selectedBottleID,
                                  let bottle = wineBottleManager.bottles.first(where: { $0.id == id })
                            else { return }
                            await installer.install(into: bottle)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canInstall)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(28)
        .frame(minWidth: 480, minHeight: 320)
    }

    private var canInstall: Bool {
        guard let id = selectedBottleID,
              let bottle = wineBottleManager.bottles.first(where: { $0.id == id })
        else { return false }
        guard case .idle = installer.state else { return false }
        return !steamAlreadyInstalled(bottle)
    }

    private func steamAlreadyInstalled(_ bottle: WineBottle) -> Bool {
        installer.isSteamInstalled(in: bottle)
    }
}
