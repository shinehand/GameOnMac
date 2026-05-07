import SwiftUI

struct BottleDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GPTKManager.self) private var gptkManager
    @Environment(GameLibrary.self) private var gameLibrary
    @Environment(WineBottleManager.self) private var wineBottleManager

    let bottle: WineBottle
    @Binding var activeSection: SidebarItem?

    @State private var dxvkInstaller = DXVKInstaller()
    @State private var isLaunchingBattleNet = false
    @State private var isLaunchingSteam = false
    @State private var isRepairingBottle = false
    @State private var isRepairingSteam = false
    @State private var battleNetError: String?
    @State private var battleNetMessage: String?
    @State private var repairMessage: String?
    @State private var steamError: String?
    @State private var steamMessage: String?
    @State private var showingDeleteConfirm = false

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

                if let issue = wineBottleManager.bottleIssue(for: bottle) {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(issue, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .font(.caption)

                        Button(action: {
                            Task {
                                await repairBottle()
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
                    }
                } else {
                    Label("Bottle is ready for 32-bit and 64-bit Wine apps.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                }

                if let repairMessage {
                    Label(repairMessage, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                }
            }

            Section("Battle.net") {
                let battleNetInstalled = BattleNetSupport.isInstalled(in: bottle)

                if battleNetInstalled {
                    HStack {
                        Label("Battle.net is installed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Spacer()
                        Button(action: launchBattleNet) {
                            if isLaunchingBattleNet {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Launching…")
                                }
                            } else {
                                Label("Launch Battle.net", systemImage: "play.fill")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isLaunchingBattleNet)
                    }

                    if let diabloIV = BattleNetSupport.diabloIVInstallation(in: bottle) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Diablo IV detected")
                                    .font(.subheadline.weight(.semibold))
                                Text(diabloIV.notes)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if diabloIVAlreadyInLibrary(diabloIV) {
                                Label("In Library", systemImage: "checkmark.circle.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.green)
                            } else {
                                Button("Add Diablo IV") {
                                    addDiabloIVToLibrary(diabloIV)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    } else {
                        Label("Diablo IV was not found in this bottle yet.", systemImage: "magnifyingglass")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                    }
                } else if BattleNetSupport.hasPartialUpdateAgentInstall(in: bottle) {
                    Label(
                        "\(BattleNetSupport.partialInstallDescription()) Retry the installer after Battle.net support is available in this Wine environment.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(.orange)
                    .font(.caption)
                } else {
                    Label("Battle.net not installed", systemImage: "xmark.circle")
                        .foregroundStyle(.secondary)
                }

                if let message = battleNetMessage {
                    Label(message, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                }

                if let error = battleNetError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            }

            // Steam
            Section("Steam") {
                let steamInstalled = SteamSupport.isInstalled(in: bottle)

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

                    Label(SteamSupport.compatibilityStatus(in: bottle), systemImage: "gearshape.2.fill")
                        .foregroundStyle(.secondary)
                        .font(.caption)

                    if SteamSupport.needsCompatibilityRepair(in: bottle) {
                        Button(action: {
                            Task {
                                await repairSteam()
                            }
                        }) {
                            if isRepairingSteam {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Repairing Steam…")
                                }
                            } else {
                                Label("Repair Steam UI", systemImage: "cross.case.fill")
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(isRepairingSteam || isLaunchingSteam)
                    }
                } else {
                    Label("Steam not installed", systemImage: "xmark.circle")
                        .foregroundStyle(.secondary)
                }

                if let runtimeMessage = SteamSupport.runtimeRequirementMessage() {
                    Label(runtimeMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.caption)
                }

                if let steamMessage {
                    Label(steamMessage, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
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
        .onChange(of: activeSection) {
            if activeSection != .bottles {
                dismiss()
            }
        }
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

    private func launchBattleNet() {
        isLaunchingBattleNet = true
        battleNetError = nil

        Task {
            do {
                guard let wine64Path = RuntimePaths.resolvedWine64Path(
                    explicitGPTKPath: gptkManager.gptkPath
                ) else {
                    throw NSError(
                        domain: "BottleDetailView",
                        code: 10,
                        userInfo: [NSLocalizedDescriptionKey: "Unable to locate wine64."]
                    )
                }

                let process = Process()
                process.executableURL = URL(fileURLWithPath: wine64Path)
                process.arguments = [BattleNetSupport.launcherWindowsPath]
                var environment = ProcessInfo.processInfo.environment.merging([
                    "WINEPREFIX": bottle.path.path,
                    "WINEARCH": bottle.architecture,
                    "WINEESYNC": "1",
                    "WINEDEBUG": "-all"
                ]) { _, new in new }

                if let externalLibPath = RuntimePaths.resolvedGPTKExternalLibPath(
                    explicitGPTKPath: gptkManager.gptkPath
                ) {
                    environment["DYLD_FALLBACK_LIBRARY_PATH"] = externalLibPath
                }

                process.environment = environment
                try process.run()
                await MainActor.run { isLaunchingBattleNet = false }
            } catch {
                await MainActor.run {
                    isLaunchingBattleNet = false
                    battleNetError = error.localizedDescription
                }
            }
        }
    }

    private func launchSteam() {
        isLaunchingSteam = true
        steamError = nil
        steamMessage = nil

        Task {
            do {
                try await SteamSupport.prepareForLaunch(
                    in: bottle,
                    explicitGPTKPath: gptkManager.gptkPath
                )
                let process = try SteamSupport.launchProcess(
                    in: bottle,
                    explicitGPTKPath: gptkManager.gptkPath
                )
                try process.run()
                await MainActor.run {
                    isLaunchingSteam = false
                    steamMessage = "Steam is opening in compatibility mode. The window can take a little while to appear."
                }
            } catch {
                await MainActor.run {
                    isLaunchingSteam = false
                    steamError = error.localizedDescription
                }
            }
        }
    }

    private func repairSteam() async {
        isRepairingSteam = true
        steamError = nil
        steamMessage = nil

        do {
            try await SteamSupport.repairCompatibility(
                in: bottle,
                explicitGPTKPath: gptkManager.gptkPath
            )
            steamMessage = "Steam compatibility files were refreshed. Try launching Steam again."
        } catch {
            steamError = error.localizedDescription
        }

        isRepairingSteam = false
    }

    private func openWinetricks() {
        guard let winetricksPath = RuntimePaths.resolvedWinetricksPath() else {
            steamError = "Unable to locate winetricks."
            return
        }
        guard let wine64Path = RuntimePaths.resolvedWine64Path(
            explicitGPTKPath: gptkManager.gptkPath
        ) else {
            steamError = "Unable to locate wine64."
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: winetricksPath)

        var environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": bottle.path.path,
            "WINE": wine64Path
        ]) { _, new in new }

        if let externalLibPath = RuntimePaths.resolvedGPTKExternalLibPath(
            explicitGPTKPath: gptkManager.gptkPath
        ) {
            environment["DYLD_FALLBACK_LIBRARY_PATH"] = externalLibPath
        }

        process.environment = environment
        do {
            try process.run()
        } catch {
            steamError = error.localizedDescription
        }
    }

    private func openWineExplorer() {
        guard let wine64Path = RuntimePaths.resolvedWine64Path(
            explicitGPTKPath: gptkManager.gptkPath
        ) else {
            steamError = "Unable to locate wine64."
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: wine64Path)
        process.arguments = ["explorer"]
        var environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": bottle.path.path,
            "WINEDEBUG": "-all"
        ]) { _, new in new }

        if let externalLibPath = RuntimePaths.resolvedGPTKExternalLibPath(
            explicitGPTKPath: gptkManager.gptkPath
        ) {
            environment["DYLD_FALLBACK_LIBRARY_PATH"] = externalLibPath
        }

        process.environment = environment
        do {
            try process.run()
        } catch {
            steamError = error.localizedDescription
        }
    }

    private func repairBottle() async {
        isRepairingBottle = true
        repairMessage = nil
        battleNetMessage = nil
        steamError = nil

        let result = await wineBottleManager.repairBottle(bottle)
        isRepairingBottle = false

        guard let result else {
            steamError = wineBottleManager.lastOperationError
            return
        }

        if let backupPath = result.backupPath {
            repairMessage = "Bottle repaired. Previous contents were moved to \(backupPath.lastPathComponent)."
        } else {
            repairMessage = "Bottle repaired successfully."
        }
    }

    private func diabloIVAlreadyInLibrary(_ diabloIV: BattleNetSupport.InstalledGame) -> Bool {
        gameLibrary.games.contains {
            $0.bottleID == bottle.id &&
            ($0.name == diabloIV.name || $0.executablePath == diabloIV.executableWindowsPath)
        }
    }

    private func addDiabloIVToLibrary(_ diabloIV: BattleNetSupport.InstalledGame) {
        guard !diabloIVAlreadyInLibrary(diabloIV) else {
            battleNetMessage = "Diablo IV is already in your library."
            return
        }

        gameLibrary.addGame(
            Game(
                name: diabloIV.name,
                executablePath: diabloIV.executableWindowsPath,
                bottleID: bottle.id,
                launchOptions: diabloIV.recommendedOptions
            )
        )
        battleNetError = nil
        battleNetMessage = "Diablo IV was added to your library with recommended launch options."
    }
}
