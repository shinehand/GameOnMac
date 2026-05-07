import SwiftUI

struct BattleNetInstallView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(WineBottleManager.self) private var wineBottleManager

    @State private var installer = BattleNetInstaller()
    @State private var selectedBottleID: UUID?
    @State private var isRepairingBottle = false
    @State private var repairMessage: String?

    private var selectedBottle: WineBottle? {
        guard let selectedBottleID else { return nil }
        return wineBottleManager.bottles.first(where: { $0.id == selectedBottleID })
    }

    var body: some View {
        VStack(spacing: 24) {
            HStack(spacing: 14) {
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Install Battle.net")
                        .font(.title2.bold())
                    Text("Downloads Blizzard's Windows installer and waits for the launcher to finish installing in a bottle.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            if wineBottleManager.bottles.isEmpty {
                ContentUnavailableView(
                    "No Bottles",
                    systemImage: "shippingbox",
                    description: Text("Create a bottle first from the Bottles tab.")
                )
                .frame(height: 140)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Install into bottle")
                        .font(.headline)

                    Picker("Bottle", selection: $selectedBottleID) {
                        Text("Select a bottle…").tag(nil as UUID?)
                        ForEach(wineBottleManager.bottles) { bottle in
                            HStack {
                                Text(bottle.name)
                                if battleNetAlreadyInstalled(bottle) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                }
                            }
                            .tag(Optional(bottle.id))
                        }
                    }
                    .pickerStyle(.menu)

                    if let bottle = selectedBottle, battleNetAlreadyInstalled(bottle) {
                        Label("Battle.net is already installed in this bottle.", systemImage: "checkmark.circle")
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
                    } else {
                        Text("Battle.net uses Blizzard's interactive Windows installer. When the setup window opens, leave it running until GameOnMac detects the launcher in the bottle.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            switch installer.state {
            case .idle:
                EmptyView()
            case .downloading(let progress):
                VStack(alignment: .leading, spacing: 6) {
                    Text("Downloading Battle.net Setup…")
                        .font(.subheadline)
                    ProgressView(value: progress)
                    Text("\(Int(progress * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            case .launchingInstaller:
                VStack(spacing: 8) {
                    ProgressView()
                    Text("Opening Blizzard's installer…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            case .waitingForCompletion:
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Waiting for Battle.net Setup to finish…")
                            .font(.subheadline)
                    }
                    Text("If the installer stalls on “Updating Battle.net Update Agent”, GameOnMac will report that failure when the setup window closes.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            case .done:
                Label("Battle.net installed successfully!", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.subheadline.weight(.semibold))
            case .failed(let message):
                Label(message, systemImage: "xmark.circle.fill")
                    .foregroundStyle(.red)
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
            }

            Spacer()

            HStack {
                Button("Cancel") {
                    installer.cancelInstall()
                    dismiss()
                }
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
        .frame(minWidth: 520, minHeight: 340)
        .onChange(of: selectedBottleID) {
            installer.reset()
            repairMessage = nil
        }
    }

    private var canInstall: Bool {
        guard let bottle = selectedBottle else { return false }
        guard !isRepairingBottle else { return false }
        switch installer.state {
        case .downloading, .launchingInstaller, .waitingForCompletion, .done:
            return false
        case .idle, .failed:
            break
        }
        guard installer.installationIssue(in: bottle) == nil else { return false }
        return !battleNetAlreadyInstalled(bottle)
    }

    private var installButtonTitle: String {
        switch installer.state {
        case .failed:
            return "Retry Install"
        default:
            return "Install"
        }
    }

    private func battleNetAlreadyInstalled(_ bottle: WineBottle) -> Bool {
        installer.isBattleNetInstalled(in: bottle)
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
