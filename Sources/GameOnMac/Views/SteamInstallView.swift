import SwiftUI

struct SteamInstallView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(WineBottleManager.self) private var wineBottleManager

    @State private var installer = SteamInstaller()
    @State private var selectedBottleID: UUID?
    @State private var isRepairingBottle = false
    @State private var repairMessage: String?

    private var selectedBottle: WineBottle? {
        guard let selectedBottleID else { return nil }
        return wineBottleManager.bottles.first(where: { $0.id == selectedBottleID })
    }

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

                    if let bottle = selectedBottle, steamAlreadyInstalled(bottle) {
                        Label("Steam is already installed in this bottle.", systemImage: "checkmark.circle")
                            .font(.caption)
                            .foregroundStyle(.green)
                    } else if let bottle = selectedBottle,
                              let issue = installer.installationIssue(in: bottle) {
                        VStack(alignment: .leading, spacing: 10) {
                            Label(issue, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)

                            Button(action: {
                                Task {
                                    await repair(bottle)
                                }
                            }) {
                                if isRepairingBottle {
                                    HStack(spacing: 6) {
                                        ProgressView().controlSize(.small)
                                        Text("Repairing…")
                                    }
                                } else {
                                    Label("Repair Bottle", systemImage: "wrench.and.screwdriver.fill")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(isRepairingBottle)

                            if let repairMessage {
                                Label(repairMessage, systemImage: "checkmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.green)
                            }
                        }
                    } else if let repairMessage {
                        Label(repairMessage, systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }

                    if let runtimeMessage = SteamSupport.runtimeRequirementMessage() {
                        Label(runtimeMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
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
            case .configuring(let message):
                VStack(spacing: 8) {
                    ProgressView()
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("GameOnMac is rolling Steam back to a known-compatible client build and pinning updates before first launch.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            case .done:
                VStack(spacing: 8) {
                    Label("Steam installed successfully!", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.subheadline.weight(.semibold))
                    Text("Steam will launch in compatibility mode to reduce `steamwebhelper` crashes. The first window can still take a little while to appear.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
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
                    Button(installButtonTitle) {
                        Task {
                            guard let bottle = selectedBottle else { return }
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
        .onChange(of: selectedBottleID) {
            installer.reset()
            repairMessage = nil
        }
    }

    private var canInstall: Bool {
        guard let bottle = selectedBottle
        else { return false }
        guard !isRepairingBottle else { return false }
        switch installer.state {
        case .downloading, .installing, .configuring, .done:
            return false
        case .idle, .failed:
            break
        }
        guard installer.installationIssue(in: bottle) == nil else { return false }
        return !steamAlreadyInstalled(bottle)
    }

    private var installButtonTitle: String {
        switch installer.state {
        case .failed:
            return "Retry Install"
        default:
            return "Install"
        }
    }

    private func steamAlreadyInstalled(_ bottle: WineBottle) -> Bool {
        installer.isSteamInstalled(in: bottle)
    }

    private func repair(_ bottle: WineBottle) async {
        isRepairingBottle = true
        repairMessage = nil
        installer.reset()

        let result = await wineBottleManager.repairBottle(bottle)
        isRepairingBottle = false

        guard let result else { return }

        if let backupPath = result.backupPath {
            repairMessage = "Bottle repaired. Previous contents were moved to \(backupPath.lastPathComponent)."
        } else {
            repairMessage = "Bottle repaired successfully."
        }
    }
}
