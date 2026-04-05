import SwiftUI

struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GPTKManager.self) private var gptkManager
    @State private var isChecking = false

    var body: some View {
        VStack(spacing: 0) {
            // Hero
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.12, green: 0.08, blue: 0.28),
                             Color(red: 0.08, green: 0.18, blue: 0.52)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                VStack(spacing: 14) {
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(.white)
                        .shadow(color: .blue.opacity(0.6), radius: 20)
                    Text("GameOnMac")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Play Windows games on your Mac\nusing Apple's Game Porting Toolkit")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                }
            }
            .frame(height: 220)

            // 요구사항
            VStack(alignment: .leading, spacing: 0) {
                Text("Requirements")
                    .font(.title3.bold())
                    .padding(.horizontal, 32)
                    .padding(.top, 28)
                    .padding(.bottom, 16)

                VStack(spacing: 6) {
                    RequirementRow(icon: "cpu.fill", color: .orange,
                                   title: "Apple Silicon Mac",
                                   subtitle: "M1, M2, M3 or later required", met: true)
                    RequirementRow(icon: "externaldrive.fill", color: .blue,
                                   title: "macOS Sonoma 14.0+",
                                   subtitle: "Required for D3DMetal", met: true)
                    RequirementRow(
                        icon: "wrench.and.screwdriver.fill",
                        color: gptkManager.isInstalled ? .green : .red,
                        title: "Game Porting Toolkit",
                        subtitle: gptkManager.isInstalled
                            ? "Ready — \(gptkManager.gptkPath ?? "")"
                            : "Not installed — see commands below",
                        met: gptkManager.isInstalled
                    )
                }
                .padding(.horizontal, 24)

                if !gptkManager.isInstalled {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Install Game Porting Toolkit")
                            .font(.headline)
                        Text("Run these commands in Terminal:")
                            .font(.subheadline).foregroundStyle(.secondary)
                        CodeLine("arch -x86_64 /usr/local/bin/brew tap gcenx/wine")
                        CodeLine("arch -x86_64 /usr/local/bin/brew install --cask gcenx/wine/game-porting-toolkit")
                    }
                    .padding(.horizontal, 32)
                    .padding(.top, 20)
                }
            }

            Spacer()

            HStack(spacing: 12) {
                if !gptkManager.isInstalled {
                    Button {
                        isChecking = true
                        Task {
                            await gptkManager.checkInstallation()
                            isChecking = false
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isChecking { ProgressView().controlSize(.small) }
                            Text(isChecking ? "Checking…" : "Re-check")
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isChecking)
                }
                Spacer()
                Button(gptkManager.isInstalled ? "Get Started" : "Continue Anyway") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 28)
        }
        .frame(minWidth: 580, minHeight: 500)
    }
}

private struct RequirementRow: View {
    let icon: String; let color: Color
    let title: String; let subtitle: String; let met: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title3).foregroundStyle(color).frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: met ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(met ? .green : .red)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Color.primary.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct CodeLine: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.system(size: 10, design: .monospaced))
            .textSelection(.enabled)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
