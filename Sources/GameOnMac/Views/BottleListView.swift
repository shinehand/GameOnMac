import AppKit
import SwiftUI

struct BottleListView: View {
    @Environment(WineBottleManager.self) private var wineBottleManager
    @State private var showingAddBottle = false

    var body: some View {
        List {
            ForEach(wineBottleManager.bottles) { bottle in
                NavigationLink(destination: BottleDetailView(bottle: bottle)) {
                    BottleRow(bottle: bottle)
                }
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

private struct BottleRow: View {
    let bottle: WineBottle

    private var steamInstalled: Bool {
        FileManager.default.fileExists(
            atPath: bottle.path.appendingPathComponent(
                "drive_c/Program Files (x86)/Steam/Steam.exe").path
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(bottle.name).font(.headline)
                Spacer()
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
