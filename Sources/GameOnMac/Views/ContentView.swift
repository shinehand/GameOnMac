import AppKit
import SwiftUI

struct ContentView: View {
    @Environment(GPTKManager.self) private var gptkManager
    @State private var selection: SidebarItem? = .library
    @State private var detailRefreshID = UUID()
    @State private var showingBattleNetInstall = false
    @State private var showingSteamInstall = false
    @State private var dismissedOnboarding = false

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                SidebarView(selection: $selection, detailRefreshID: $detailRefreshID)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    Circle()
                        .fill(gptkManager.isInstalled ? Color.green : Color.red)
                        .frame(width: 7, height: 7)
                    Text(gptkManager.isInstalled ? "GPTK Ready" : "GPTK Missing")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .frame(minWidth: 220, idealWidth: 220, maxWidth: 240, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            detailView
                .id(detailRefreshID)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingBattleNetInstall = true
                } label: {
                    Label("Install Battle.net", systemImage: "sparkles.rectangle.stack")
                }
                .help("Download and install Battle.net into a bottle")

                Button {
                    showingSteamInstall = true
                } label: {
                    Label("Install Steam", systemImage: "arrow.down.circle")
                }
                .help("Download and install Steam into a bottle")
            }
        }
        .task {
            await gptkManager.checkInstallation()
        }
        .sheet(isPresented: Binding(
            get: { !gptkManager.isInstalled && !dismissedOnboarding },
            set: { isPresented in if !isPresented { dismissedOnboarding = true } }
        )) {
            OnboardingView()
                .frame(minWidth: 620, minHeight: 560)
        }
        .sheet(isPresented: $showingBattleNetInstall) {
            BattleNetInstallView()
        }
        .sheet(isPresented: $showingSteamInstall) {
            SteamInstallView()
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch selection ?? .library {
        case .library:
            LibraryView()
        case .bottles:
            BottleListView(activeSection: $selection)
        case .compatibility:
            CompatibilityView()
        case .settings:
            SettingsView()
        }
    }
}

// MARK: - Sidebar

private struct SidebarView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: SidebarItem?
    @Binding var detailRefreshID: UUID

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(SidebarItem.allCases) { item in
                    Button {
                        if item != .bottles {
                            _ = NSApp.sendAction(Selector(("goBack:")), to: nil, from: nil)
                            dismiss()
                        }
                        selection = item
                        detailRefreshID = UUID()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.systemImage)
                                .frame(width: 16)
                            Text(item.title)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .background {
                        if item == (selection ?? .library) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.accentColor.opacity(0.18))
                        }
                    }
                }
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            if selection == nil {
                selection = .library
            }
        }
    }
}

// MARK: - Sidebar Items

enum SidebarItem: String, CaseIterable, Hashable, Identifiable {
    case library
    case bottles
    case compatibility
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .library:       return "Library"
        case .bottles:       return "Bottles"
        case .compatibility: return "Compatibility"
        case .settings:      return "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .library:       return "gamecontroller"
        case .bottles:       return "shippingbox"
        case .compatibility: return "checklist"
        case .settings:      return "gear"
        }
    }
}
