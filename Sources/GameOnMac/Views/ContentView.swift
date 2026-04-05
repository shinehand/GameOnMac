import SwiftUI

struct ContentView: View {
    @Environment(GPTKManager.self) private var gptkManager
    @State private var selection: SidebarItem = .library
    @State private var showingSteamInstall = false
    @State private var dismissedOnboarding = false

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $selection)
                .safeAreaInset(edge: .bottom) {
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
        } detail: {
            NavigationStack {
                detailView
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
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
        .sheet(isPresented: $showingSteamInstall) {
            SteamInstallView()
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch selection {
        case .library:       LibraryView()
        case .bottles:       BottleListView()
        case .compatibility: CompatibilityView()
        case .settings:      SettingsView()
        }
    }
}

// MARK: - Sidebar

private struct SidebarView: View {
    @Binding var selection: SidebarItem

    var body: some View {
        List {
            ForEach(SidebarItem.allCases) { item in
                SidebarRow(item: item, isSelected: selection == item)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        print("[Sidebar] tapped: \(item.title)")
                        selection = item
                    }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("GameOnMac")
    }
}

private struct SidebarRow: View {
    let item: SidebarItem
    let isSelected: Bool

    var body: some View {
        Label(item.title, systemImage: item.systemImage)
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            .fontWeight(isSelected ? .semibold : .regular)
    }
}

// MARK: - Sidebar Items

private enum SidebarItem: String, CaseIterable, Hashable, Identifiable {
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
