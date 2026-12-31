import AppKit
import SwiftUI

/// A disk beside the startup disk: a second one inside, a partition, or one on
/// a cable. Boost looks there only when somebody switched it on.
struct OtherDisk: Identifiable, Equatable, Sendable {
    /// Its own number, which stays the same whatever it is called or plugged into.
    let id: String
    let name: String
    let url: URL
    let room: DiskRoom
}

enum OtherDisks {
    /// The ones that are mounted now. Asking a disk that sleeps can take
    /// seconds, so not on the main actor.
    ///
    /// Hidden volumes belong to macOS. A read-only one, such as an installer,
    /// has nothing that could be moved, and a server is somebody else's.
    static func mounted() -> [OtherDisk] {
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeUUIDStringKey, .volumeIsBrowsableKey, .volumeIsLocalKey, .volumeIsReadOnlyKey,
                                         .volumeIsRootFileSystemKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: [.skipHiddenVolumes]) ?? []
        return urls.compactMap { url -> OtherDisk? in
            guard let v = try? url.resourceValues(forKeys: keys),
                  v.volumeIsBrowsable == true, v.volumeIsLocal == true, v.volumeIsReadOnly == false, v.volumeIsRootFileSystem != true,
                  let total = v.volumeTotalCapacity, total > 0,
                  !isBackup((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []) else { return nil }
            return OtherDisk(id: v.volumeUUIDString ?? url.path, name: v.volumeName ?? url.lastPathComponent, url: url,
                             room: DiskRoom(free: UInt64(max(0, v.volumeAvailableCapacity ?? 0)), total: UInt64(total)))
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Time Machine's disk. What is on it is the way back, and only Time Machine removes from it.
    static func isBackup(_ names: [String]) -> Bool {
        names.contains { name in
            name == "Backups.backupdb" || name == "backup_manifest.plist"
                || ["backup", "previous", "inprogress", "interrupted"].contains((name as NSString).pathExtension)
        }
    }

    /// At the top of a disk these are a system, its programs or other people's
    /// folders. Games too: a large file from there is part of a game.
    static let skipped: Set<String> = [
        "System", "Library", "Applications", "Users", "usr", "bin", "sbin", "opt", "etc", "dev", "private", "cores", "Volumes", "Network",
        "Windows", "Program Files", "Program Files (x86)", "ProgramData", "System Volume Information", "Recovery", "$RECYCLE.BIN",
        "FileHistory", "WindowsImageBackup",
        "SteamLibrary", "steamapps", "Epic Games", "GOG Games",
    ]

    /// The folders at the top of a disk that may hold projects.
    static func folders(on disk: URL) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: disk.path)) ?? []
        return names.filter { !$0.hasPrefix(".") && !$0.hasPrefix("$") && !skipped.contains($0) }.sorted().map { disk.appending(path: $0).path }
    }

    /// The startup disk and the chosen ones as one. Volumes that share a
    /// container each report its whole size, so that counts once.
    static func together(_ main: DiskRoom, main plainFree: UInt64, with others: [DiskRoom]) -> DiskRoom {
        var sum = main, met = [DiskRoom(free: plainFree, total: main.total)]
        for room in others where !met.contains(room) {
            met.append(room)
            sum.free += room.free
            sum.total += room.total
        }
        return sum
    }
}

/// Which other disks there are, and which of them Boost looks through.
@MainActor
final class DiskChoice: ObservableObject {
    static let shared = DiskChoice()
    nonisolated static let key = "otherDisks"

    @Published private(set) var disks: [OtherDisk] = []
    @Published private(set) var chosen: Set<String>
    private let store: UserDefaults
    private var observers: [NSObjectProtocol] = []

    init(store: UserDefaults = .standard) {
        self.store = store
        chosen = Set(store.stringArray(forKey: Self.key) ?? [])
    }

    var active: [OtherDisk] { disks.filter { chosen.contains($0.id) } }

    func room(with main: DiskRoom) -> DiskRoom {
        OtherDisks.together(main, main: main.free - min(main.free, main.clearable), with: active.map(\.room))
    }

    /// Reads them now, and again whenever one comes or goes.
    func watch() {
        read()
        guard observers.isEmpty else { return }
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                Task { @MainActor in DiskChoice.shared.read() }
            })
        }
    }

    func read() { Task { await load() } }

    private func load() async {
        let found = await Task.detached(priority: .utility) { OtherDisks.mounted() }.value
        if found != disks { disks = found }
    }

    /// The chosen disks that are here now, for a scan or a move. Right after a
    /// start nobody has read them yet, so this does.
    func places() async -> [URL] {
        guard !chosen.isEmpty else { return [] }
        await load()
        return active.map(\.url)
    }

    func choose(_ disk: OtherDisk, _ on: Bool) {
        if on { chosen.insert(disk.id) } else { chosen.remove(disk.id) }
        store.set(chosen.sorted(), forKey: Self.key)
        let projects = ProjectEngine.shared, files = LargeFileEngine.shared
        if projects.lastScan != nil, !projects.trashing { projects.scan(keepingTicks: true) }
        if files.lastScan != nil, !files.trashing { files.scan(keepingTicks: true) }
    }

    func sample(_ disks: [OtherDisk]) { self.disks = disks }
}

/// A line for each disk. The startup disk is always part of it.
struct DiskChoiceRows: View {
    @ObservedObject private var choice = DiskChoice.shared
    @ObservedObject private var drive = DiskSpaceWatch.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let main = drive.space {
                row("Startup disk", main) { Text("Always on").font(.system(size: 11)).foregroundStyle(.secondary) }
            }
            ForEach(choice.disks) { disk in
                row(disk.name, disk.room) {
                    Toggle(disk.name, isOn: Binding(get: { choice.chosen.contains(disk.id) }, set: { choice.choose(disk, $0) }))
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }
        }
    }

    private func row(_ name: String, _ room: DiskRoom, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Text("\(fmtDisk(room.used)) used of \(fmtDisk(room.total)), \(fmtDisk(room.free)) free")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            control()
        }
    }
}

/// On the overview, for somebody who has more than one disk.
struct DiskChoiceCard: View {
    @ObservedObject private var choice = DiskChoice.shared

    var body: some View {
        if !choice.disks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Disks").font(.system(size: 13, weight: .semibold))
                Text("Boost looks for large files and old builds on the ones you switch on. Systems, programs and backups there are left out.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                DiskChoiceRows()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .boostSurface(cornerRadius: Radius.large)
        }
    }
}

/// The same choice in Settings, Disk Cleaning.
struct OtherDisksSection: View {
    @ObservedObject private var choice = DiskChoice.shared

    var body: some View {
        Section {
            if choice.disks.isEmpty {
                Explained("Other disks", "Connect a disk, and you can choose here whether \(Edition.name) looks there too.")
            } else {
                Explained("Disks", "Where \(Edition.name) looks for large files and old builds. Systems, programs and backups on other disks are left out.")
                DiskChoiceRows()
            }
        }
        .onAppear { choice.watch() }
    }
}
