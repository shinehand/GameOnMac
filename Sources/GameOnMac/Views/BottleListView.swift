import AppKit
import SwiftUI

struct BottleListView: View {
    @Environment(WineBottleManager.self) private var wineBottleManager
    @State private var showingAddBottle = false

    var body: some View {
        List {
            ForEach(wineBottleManager.bottles) { bottle in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(bottle.name)
                            .font(.headline)
                        Spacer()
                        Text(bottle.architecture.uppercased())
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    Text(bottle.path.path)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)

                    Text("Windows version: \(bottle.windowsVersion)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .contextMenu {
                    Button("Delete", role: .destructive) {
                        wineBottleManager.deleteBottle(bottle)
                    }
                }
            }
            .onDelete(perform: deleteBottles)
        }
        .overlay {
            if wineBottleManager.bottles.isEmpty {
                ContentUnavailableView(
                    "No Bottles",
                    systemImage: "shippingbox",
                    description: Text("Create a Wine bottle to isolate prefixes and per-game settings.")
                )
            }
        }
        .navigationTitle("Bottles")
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
    }

    private func deleteBottles(at offsets: IndexSet) {
        for index in offsets {
            wineBottleManager.deleteBottle(wineBottleManager.bottles[index])
        }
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
                        await wineBottleManager.createBottle(name: sanitizedName, path: bottleURL)
                        isCreating = false
                        dismiss()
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
