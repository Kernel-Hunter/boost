import SwiftUI
import AppKit

struct DiskView: View {
    @ObservedObject var engine: DiskEngine

    var body: some View {
        VStack(spacing: 0) {
            header
            if let docker = engine.dockerImage {
                DockerInfoRow(image: docker)
            }
            content
                .boostBottomBar { footer }
        }
        .boostBackdrop()
        .confirmationDialog("Delete \(fmtSize(engine.selectedBytes))?",
                            isPresented: $engine.confirming) {
            Button("Delete and Free the Space", role: .destructive) { engine.clean() }
            if !engine.selection.contains("trash"), engine.selectedTargets.contains(where: { !$0.userData }) {
                Button("Move to Trash") { engine.clean(toTrash: true) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(confirmMessage)
        }
        .onAppear { if engine.lastScan == nil { engine.scan() } }
    }

    private var confirmMessage: String {
        let chosen = engine.selectedTargets
        if chosen.contains(where: \.userData) {
            return "This includes Xcode Archives, which are your own builds and their debug "
                 + "symbols. Nothing rebuilds them. They go to the Trash, so you can put them "
                 + "back until you empty it. Without the symbols, crash reports from those "
                 + "releases can not be read."
        }
        if chosen.contains(where: { !$0.regenerates }) {
            return "This includes your Trash, which is not regenerable. Everything else "
                 + "will be rebuilt by the app that owns it."
        }
        return "These are caches. The apps that own them will rebuild what they need."
    }

    // MARK: - Header

    private var header: some View {
        ReclaimHeader(
            symbol: "internaldrive.fill",
            value: engine.scanning ? "-" : fmtSize(engine.totalBytes),
            unit: "reclaimable", subtitle: subtitle, busy: engine.scanning || engine.cleaning
        ) {
            Button {
                engine.confirming = true
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "trash.fill")
                    Text(engine.cleaning ? "Cleaning…" : "Clean").fontWeight(.semibold)
                }
                .frame(minWidth: 116)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(.red)
            .disabled(engine.selection.isEmpty || engine.cleaning || engine.scanning)

            Button {
                engine.scan()
            } label: {
                Label("Rescan", systemImage: "arrow.clockwise")
                    .font(.caption)
            }
            .buttonStyle(QuietButtonStyle())
            // Clean already re-scans when it finishes (see DiskEngine.clean);
            // a manual rescan started mid-clean would race that one and get
            // silently dropped by scan()'s own re-entrancy guard, leaving the
            // list stale with nothing telling you why.
            .disabled(engine.scanning || engine.cleaning)
        }
    }

    private var subtitle: String {
        if engine.scanning { return "Measuring…" }
        if engine.targets.isEmpty { return "Nothing worth reclaiming." }
        return engine.selection.isEmpty
            ? "Nothing ticked. Pick what to remove."
            : "\(engine.selectedTargets.count) selected · \(fmtSize(engine.selectedBytes))"
    }

    // MARK: - List

    @ViewBuilder private var content: some View {
        if engine.scanning && engine.targets.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text("Measuring caches…").font(.callout).foregroundStyle(.secondary)
                Text("Walking a few hundred thousand files. A moment.")
                    .font(.caption).foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if engine.targets.isEmpty {
            EmptyStateView(symbol: "internaldrive", title: "Nothing to clean.",
                           detail: "No caches large enough to bother with.")
        } else {
            List {
                ForEach(engine.targets) { target in
                    DiskRow(engine: engine, target: target)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
        }
    }

    // MARK: - Footer

    private var footer: some View {
        FloatingBar {
            // `allSafeSelected` is false when there is nothing to select, so a
            // disabled button never reads "Select none". "Select all" leaves
            // user data (Xcode Archives) alone; that row is ticked by hand.
            Button("Select Safe") { engine.selection = DiskScan.safeIDs(engine.targets) }
                .boostButton()
                .disabled(engine.safeBytes == 0)
                .help("Ticks only what comes back by itself")
            Button(engine.allSafeSelected ? "Select None" : "Select All") {
                engine.setAll(!engine.allSafeSelected)
            }
            .boostButton()
            .disabled(engine.targets.isEmpty)

            Spacer()

            InfoPill {
                Text("You choose: delete now, or move to the Trash.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Row

private struct DiskRow: View {
    @ObservedObject var engine: DiskEngine
    let target: CleanupTarget
    // Scoped per row so hovering repaints that row alone, and an
    // ObservableObject rather than @State for the reason in Views.swift.
    @StateObject private var hover = RowHover()

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Toggle("", isOn: Binding(
                get: { engine.selection.contains(target.id) },
                set: { _ in engine.toggle(target) }
            ))
            .labelsHidden().toggleStyle(.checkbox)
            .padding(.top, 1)
            .accessibilityLabel("Select \(target.name)")
            .accessibilityValue(fmtSize(target.bytes))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(target.name).font(.system(size: 13, weight: .medium))
                    if let caution = target.caution {
                        Tag("Check first", .orange).help(caution)
                    } else {
                        Tag("Safe", .green).help("Comes back by itself when it is needed")
                    }
                }
                Text(target.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            Text(fmtSize(target.bytes))
                .font(.system(size: 13, weight: .medium, design: .rounded)).monospacedDigit()
                .frame(width: 78, alignment: .trailing)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .boostRow(hovered: hover.on)
        .overlay {
            if target.userData {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Color.orange.opacity(hover.on ? 0.55 : 0.30), lineWidth: 1)
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 4)
        .contentShape(Rectangle())
        .onHover { hover.on = $0 }
        .onTapGesture { engine.toggle(target) }
    }
}

// MARK: - Docker (information only)

/// Docker keeps everything in one large file. Boost reads its size and shows it,
/// and has no way to delete it: the row has no checkbox and the path is not in
/// the allowlist. Freeing the space is Docker's job.
private struct DockerInfoRow: View {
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
                .buttonStyle(.bordered)
                .controlSize(.small)

            Text(fmtSize(image.bytes))
                .font(.system(size: 13, weight: .medium, design: .rounded)).monospacedDigit()
                .frame(width: 110, alignment: .trailing)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.028)))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.primary.opacity(0.05), lineWidth: 1)
        }
        .padding(.horizontal, 30).padding(.vertical, 4)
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
