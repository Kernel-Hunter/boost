import SwiftUI
import AppKit

struct DiskView: View {
    @ObservedObject var engine: DiskEngine

    var body: some View {
        content
            .boostBottomBar {
                if !engine.targets.isEmpty {
                    BoardBar(chosen: engine.selection.isEmpty ? nil : "\(engine.selectedTargets.count) chosen, \(fmtSize(engine.selectedBytes))",
                             hint: "Click what you want to remove", action: engine.cleaning ? "Cleaning…" : "Remove…",
                             busy: engine.cleaning || engine.scanning, go: { engine.confirming = true }) {
                        Button("Choose Safe") { engine.selection = DiskScan.safeIDs(engine.targets) }
                            .boostButton().disabled(engine.safeBytes == 0).help("Only what comes back by itself")
                        Button(engine.allSafeSelected ? "Choose None" : "Choose All") { engine.setAll(!engine.allSafeSelected) }.boostButton()
                    }
                }
            }
        .boostBackdrop()
        .confirmationDialog("Delete \(fmtSize(engine.selectedBytes))?",
                            isPresented: $engine.confirming) {
            Button("Delete and Free the Space", role: .destructive) { engine.clean() }
            if engine.selectedTargets.contains(where: { !$0.userData && $0.id != "trash" }) {
                Button("Move to Trash") { engine.clean(toTrash: true) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(confirmMessage)
        }
        .onAppear { if engine.lastScan == nil { engine.scan() } }
    }

    private var confirmMessage: String { Self.question(for: engine.selectedTargets) }

    /// Everything the choice includes that is not a plain cache is named.
    nonisolated static func question(for chosen: [CleanupTarget]) -> String {
        var parts: [String] = []
        if chosen.contains(where: { $0.id == "trash" }) {
            parts.append("Delete also empties your Trash, and those files can not be brought back.")
            if chosen.count > 1 { parts.append("Move to Trash leaves what is in it alone.") }
        }
        if chosen.contains(where: { $0.id == "npx" }) {
            parts.append("AI tools may keep their notes in the npx folders, and nothing makes those again. "
                + "The folders go to the Trash, so you can put them back until you empty it.")
        }
        if chosen.contains(where: { $0.id == "worktrees" }) {
            parts.append("The worktrees go to the Trash. Their commits and branches stay in the project.")
        }
        if chosen.contains(where: { $0.id == "xcode-archives" }) {
            parts.append("This includes Xcode Archives, which are your own builds and their debug symbols. "
                + "Nothing rebuilds them. They go to the Trash, so you can put them back until you empty it. "
                + "Without the symbols, crash reports from those releases can not be read.")
        }
        if parts.isEmpty {
            parts.append("The apps that own these caches make what they need again. Anything in use right now stays.")
        }
        return parts.joined(separator: " ")
    }

    // MARK: - Board

    private static let symbols = ["trash": "trash", "homebrew": "mug", "xcode-derived": "hammer", "simulator-caches": "iphone",
                                  "device-support": "cable.connector", "swiftpm": "swift", "js": "shippingbox", "npx": "terminal", "npx-tools": "terminal", "browsers": "safari", "rust-versions": "gearshape.2", "python": "shippingbox",
                                  "rust": "gearshape.2", "go": "hare", "go-modules": "hare.fill", "modules": "puzzlepiece", "hooks": "checkmark.shield", "other-tools": "wrench.and.screwdriver", "inside-apps": "macwindow", "aerials": "mountain.2", "system-caches": "apple.logo", "yarn-berry": "shippingbox", "worktrees": "arrow.triangle.branch", "cocoapods": "cube", "test-browsers": "globe", "gradle": "square.stack.3d.up",
                                  "app-caches": "square.grid.2x2", "logs": "doc.plaintext", "xcode-archives": "archivebox"]

    private var items: [BoardItem] {
        engine.targets.map { target in
            // The first sentence says what it is. The rest is in the tooltip.
            let about = target.detail.components(separatedBy: ". ").first.map { $0.hasSuffix(".") ? $0 : $0 + "." } ?? target.detail
            let kept = DiskEngine.kept(target.held).map { " " + $0.replacingOccurrences(of: "Kept", with: "Keeps") } ?? ""
            return BoardItem(id: target.id, name: target.name, detail: about + kept, bytes: target.isEmpty ? target.heldBytes : target.bytes,
                             picture: .symbol(Self.symbols[target.id] ?? "shippingbox"), caution: target.isEmpty ? nil : target.caution, locked: target.isEmpty,
                             path: target.paths.first { FileManager.default.fileExists(atPath: $0.path) }?.path)
        }
    }

    private var subtitle: String {
        if engine.scanning { return "Measuring again…" }
        let safe = engine.safeBytes
        return safe > 0 ? "\(fmtSize(safe)) of it comes back by itself when needed." + (engine.safeHeld > 0 ? " Another \(fmtSize(engine.safeHeld)) does too, but is in use now." : "")
            : engine.safeHeld > 0 ? "\(fmtSize(engine.safeHeld)) more comes back by itself, but open apps are using it."
            : "Read the orange notes before you remove these."
    }

    @ViewBuilder private var content: some View {
        if engine.scanning && engine.targets.isEmpty {
            BoardWaiting(text: "Measuring caches…")
        } else if engine.targets.isEmpty {
            EmptyStateView(symbol: "internaldrive", title: "Nothing to clean", detail: "No caches large enough to bother with.")
        } else {
            Board(title: "\(fmtSize(engine.targets.reduce(0) { $0 + $1.bytes })) to look through", subtitle: subtitle, items: items,
                  selection: engine.selection, color: DiskSection.caches.color,
                  click: { id in engine.targets.first { $0.id == id }.map(engine.toggle) }) {
                RescanButton(busy: engine.scanning || engine.cleaning) { DiskSpaceScan.run() }
            } notice: {
                ForEach(engine.simulators) { SimulatorRow(runtime: $0, engine: engine) }
                if let docker = engine.dockerImage { DockerInfoRow(image: docker) }
            }
        }
    }
}

// MARK: - Docker (information only)

/// Docker keeps everything in one large file. Boost reads its size and shows it,
/// and has no way to delete it: the row has no checkbox and the path is not in
/// the allowlist. Freeing the space is Docker's job.
struct DockerInfoRow: View {
    let image: DiskScan.DockerImage
    @StateObject private var copied = RowHover()

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                Text("Docker disk image").font(.system(size: 13, weight: .medium))
                Text("Docker keeps its images in one large file. Free that space from Docker "
                     + "itself: docker system prune.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            Button(copied.on ? "Copied" : "Copy Command") { copy() }
                .boostButton()
                .controlSize(.small)

            Text(fmtSize(image.bytes))
                .font(.system(size: 13, weight: .medium)).monospacedDigit()
                .frame(width: 110, alignment: .trailing)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .boostSurface(cornerRadius: Radius.medium)
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(DiskScan.dockerPruneCommand, forType: .string)
        copied.on = true
        let flag = copied
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            flag.on = false
        }
    }
}
