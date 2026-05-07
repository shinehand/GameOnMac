import AppKit
import SwiftUI

struct BottleListView: View {
    @Environment(WineBottleManager.self) private var wineBottleManager
    @Binding var activeSection: SidebarItem?
    @State private var showingAddBottle = false
    @State private var selectedBottleID: UUID?

    private var selectedBottle: WineBottle? {
        guard let selectedBottleID else { return nil }
        return wineBottleManager.bottles.first(where: { $0.id == selectedBottleID })
    }

    var body: some View {
        HSplitView {
            List(selection: $selectedBottleID) {
                ForEach(wineBottleManager.bottles) { bottle in
                    BottleRow(bottle: bottle)
                        .tag(Optional(bottle.id))
                        .contextMenu {
                            Button(role: .destructive) {
                                wineBottleManager.deleteBottle(bottle)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                }
                .onDelete(perform: deleteBottles)
            }
            .frame(minWidth: 280, idealWidth: 320, maxWidth: 420)

            Group {
                if let selectedBottle {
                    BottleDetailView(bottle: selectedBottle, activeSection: $activeSection)
                } else if wineBottleManager.bottles.isEmpty {
                    ContentUnavailableView(
                        "No Bottles",
                        systemImage: "shippingbox",
                        description: Text("Create a Wine bottle to isolate prefixes and per-game settings.")
                    )
                } else {
                    ContentUnavailableView(
                        "Select a Bottle",
                        systemImage: "shippingbox",
                        description: Text("Choose a bottle to inspect tools, runtimes, and installers.")
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(selectedBottle?.name ?? "Bottles")
        .toolbar {
            ToolbarItem {
                Button {
                    showingAddBottle = true
                } label: {
                    Label("Add Bottle", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingAddBottle) {
            AddBottleSheet()
                .frame(minWidth: 460, minHeight: 280)
        }
        .onAppear {
            synchronizeSelection()
        }
        .onChange(of: wineBottleManager.bottles) {
            synchronizeSelection()
        }
    }

    private func synchronizeSelection() {
        guard !wineBottleManager.bottles.isEmpty else {
            selectedBottleID = nil
            return
        }

        if let selectedBottleID,
           wineBottleManager.bottles.contains(where: { $0.id == selectedBottleID }) {
            return
        }

        selectedBottleID = wineBottleManager.bottles.first?.id
    }

    private func deleteBottles(at offsets: IndexSet) {
        let bottlesToDelete = offsets.map { wineBottleManager.bottles[$0] }
        let deletedIDs = bottlesToDelete.map(\.id)

        for bottle in bottlesToDelete {
            wineBottleManager.deleteBottle(bottle)
        }

        if let selectedBottleID, deletedIDs.contains(selectedBottleID) {
            self.selectedBottleID = nil
        }
    }
}

private struct BottleRow: View {
    let bottle: WineBottle

    private var steamInstalled: Bool {
        SteamSupport.isInstalled(in: bottle)
    }

    private var bottleIssue: BottleValidation.Issue? {
        BottleValidation.issue(for: bottle)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(bottle.name).font(.headline)
                Spacer()
                if let bottleIssue {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .help(bottleIssue.localizedDescription)
                }
                if steamInstalled {
                    Image(systemName: "s.circle.fill")
                        .foregroundStyle(.blue)
                        .help("Steam installed")
                }
                Text(bottle.architecture.uppercased())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.15))
                    .clipShape(Capsule())
            }
            Text(bottle.path.path)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.vertical, 4)
    }
}

private struct AddBottleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(WineBottleManager.self) private var wineBottleManager

    @AppStorage("defaultBottlesPath") private var defaultBottlesPath: String =
        (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GameOnMac/Bottles").path)

    @State private var bottleName = ""
    @State private var selectedDirectory: URL?
    @State private var isCreating = false

    private var effectiveDirectory: URL {
        selectedDirectory ?? URL(fileURLWithPath: defaultBottlesPath, isDirectory: true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Create Bottle")
                .font(.title2.bold())

            TextField("Bottle name", text: $bottleName)

            VStack(alignment: .leading, spacing: 8) {
                Text("Install location")
                    .font(.headline)

                Text(effectiveDirectory.path)
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                Button("Choose Folder…") {
                    selectedDirectory = selectDirectory()
                }
            }

            if let error = wineBottleManager.lastOperationError {
                Label(error, systemImage: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Spacer()

            HStack {
                Spacer()

                Button("Cancel", role: .cancel) {
                    dismiss()
                }

                Button(action: {
                    let sanitizedName = bottleName
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .replacingOccurrences(of: "/", with: "-")
                    let bottleURL = effectiveDirectory.appendingPathComponent(
                        sanitizedName,
                        isDirectory: true
                    )
                    isCreating = true
                    Task {
                        let didCreate = await wineBottleManager.createBottle(
                            name: sanitizedName,
                            path: bottleURL
                        )
                        isCreating = false
                        if didCreate {
                            dismiss()
                        }
                    }
                }) {
                    if isCreating {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Initializing…")
                        }
                    } else {
                        Text("Create")
                    }
                }
                .disabled(bottleName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isCreating)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
    }

    private func selectDirectory() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        return panel.runModal() == .OK ? panel.url : nil
    }
}
