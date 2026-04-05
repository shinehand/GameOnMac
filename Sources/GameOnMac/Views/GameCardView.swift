import SwiftUI
import AppKit

struct GameCardView: View {
    @Environment(GPTKManager.self) private var gptkManager
    @Environment(WineBottleManager.self) private var wineBottleManager
    @Environment(GameLibrary.self) private var gameLibrary
    @Environment(GameLauncher.self) private var gameLauncher
    @Environment(ArtworkManager.self) private var artworkManager
    @Environment(GameLogManager.self) private var logManager

    let game: Game

    @State private var errorMessage: String?
    @State private var isHovered = false
    @State private var pulseAnimation = false
    @State private var showingLog = false
    @State private var preflightIssues: [GamePreflightCheck.Issue] = []
    @State private var showingPreflight = false

    private var isRunning: Bool { gameLauncher.isRunning(game: game) }
    private var artwork: NSImage? { artworkManager.image(for: game) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 아트워크 영역
            artworkSection
                .frame(height: 120)
                .clipped()

            // 정보 영역
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(game.name)
                            .font(.headline)
                            .lineLimit(1)
                        Text(lastPlayedText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isRunning {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)
                            .scaleEffect(pulseAnimation ? 1.4 : 1.0)
                            .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                                       value: pulseAnimation)
                            .onAppear { pulseAnimation = true }
                            .onDisappear { pulseAnimation = false }
                    }
                }

                // 옵션 배지
                if hasAnyOption {
                    HStack(spacing: 4) {
                        if game.launchOptions.showMetalHUD  { badge("HUD") }
                        if game.launchOptions.enableDXR     { badge("DXR") }
                        if game.launchOptions.enableAVX     { badge("AVX") }
                        if game.launchOptions.enableMetalFX { badge("MetalFX") }
                    }
                }

                // 버튼 행
                HStack(spacing: 6) {
                    // 로그 버튼
                    Button {
                        showingLog = true
                    } label: {
                        Image(systemName: "terminal")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("View game log")

                    Spacer()

                    // Play / Stop
                    if isRunning {
                        Button(action: toggleLaunch) {
                            Label("Stop", systemImage: "stop.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .tint(.red)
                        .controlSize(.regular)
                    } else {
                        Button(action: toggleLaunch) {
                            Label("Play", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.regular)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
        .background(cardBackground)
        .overlay(cardBorder)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.spring(duration: 0.2), value: isHovered)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button { toggleLaunch() } label: {
                Label(isRunning ? "Stop" : "Play",
                      systemImage: isRunning ? "stop.fill" : "play.fill")
            }
            Button { showingLog = true } label: {
                Label("View Log", systemImage: "terminal")
            }
            Divider()
            Button(role: .destructive) {
                gameLibrary.removeGame(game)
            } label: {
                Label("Remove from Library", systemImage: "trash")
            }
        }
        .task {
            await artworkManager.loadArtwork(for: game)
        }
        .alert("Unable to Launch", isPresented: errorBinding) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "Unknown error")
        }
        .sheet(isPresented: $showingPreflight) {
            PreflightView(
                issues: preflightIssues,
                gameName: game.name
            ) { performLaunch() }
        }
        .sheet(isPresented: $showingLog) {
            NavigationStack {
                GameLogView(game: game)
                    .navigationTitle("\(game.name) — Log")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { showingLog = false }
                        }
                    }
            }
            .frame(minWidth: 700, minHeight: 460)
        }
    }

    // MARK: - Artwork

    @ViewBuilder
    private var artworkSection: some View {
        if let img = artwork {
            Image(nsImage: img)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .overlay(
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.3)],
                        startPoint: .top, endPoint: .bottom
                    )
                )
        } else {
            // 플레이스홀더
            ZStack {
                LinearGradient(
                    colors: [Color.blue.opacity(0.3), Color.purple.opacity(0.3)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                Image(systemName: "gamecontroller.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(.white.opacity(0.3))
            }
        }
    }

    // MARK: - Helpers

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(isRunning ? Color.green.opacity(0.07) : Color.primary.opacity(isHovered ? 0.07 : 0.04))
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(
                isRunning ? Color.green.opacity(0.4) : Color.secondary.opacity(isHovered ? 0.30 : 0.14),
                lineWidth: isRunning ? 1.5 : 1
            )
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(Color.accentColor.opacity(0.15))
            .foregroundStyle(Color.accentColor)
            .clipShape(Capsule())
    }

    private var hasAnyOption: Bool {
        game.launchOptions.showMetalHUD || game.launchOptions.enableDXR ||
        game.launchOptions.enableAVX || game.launchOptions.enableMetalFX
    }

    private var lastPlayedText: String {
        guard let d = game.lastPlayed else { return "Never played" }
        return "Played \(d.formatted(.relative(presentation: .named)))"
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private func toggleLaunch() {
        if isRunning { gameLauncher.stop(game: game); return }

        let bottle = wineBottleManager.bottles.first(where: { $0.id == game.bottleID })
        let issues = GamePreflightCheck.run(
            game: game, bottle: bottle, gptkPath: gptkManager.gptkPath
        )

        if issues.isEmpty {
            performLaunch()
        } else {
            preflightIssues = issues
            showingPreflight = true
        }
    }

    private func performLaunch() {
        guard let bottle = wineBottleManager.bottles.first(where: { $0.id == game.bottleID }) else {
            errorMessage = "Bottle not found."; return
        }
        guard let gptkPath = gptkManager.gptkPath else {
            errorMessage = "Game Porting Toolkit is not installed."; return
        }

        Task {
            do {
                try await gameLauncher.launch(
                    game: game, bottle: bottle, gptkPath: gptkPath,
                    logManager: logManager
                )
                var updated = game
                updated.lastPlayed = Date()
                gameLibrary.updateGame(updated)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
