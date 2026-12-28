import Foundation

// MARK: - What may be removed

/// A category of reclaimable disk space.
///
/// Everything here has to satisfy one rule: **deleting it loses no work**. Either
/// the owning tool rebuilds it on demand (a package manager's download cache) or
/// it is already refuse (the Trash). Anything that is a judgement call — your
/// Downloads folder, a project's `node_modules`, an iPhone backup — is
/// deliberately absent, however much space it would score. The one exception is
/// Xcode Archives, which are your own work: they appear as a separate row marked
/// `userData`, never ticked for you and never part of "Select all". An app that reclaims
/// 40 GB and takes one irreplaceable thing with it is a worse app than one that
/// reclaims 4 GB and never does.
public struct CleanupTarget: Identifiable, Sendable {
    public let id: String
    public let name: String
    /// Shown in the UI. Says what this is and what happens after it goes, so
    /// the decision is informed rather than trusting.
    public let detail: String
    public let paths: [URL]
    /// True when the owning tool simply rebuilds it. False for things that are
    /// merely finished with, like the Trash.
    public let regenerates: Bool
    /// True for things the user made rather than a tool cached, like Xcode
    /// Archives. These are never ticked for you, never part of "Select all",
    /// not counted in the reclaimable total, and listed after everything else.
    public var userData: Bool = false
    public var bytes: UInt64 = 0
    /// Paths inside this one that have a row of their own, so nothing is
    /// counted twice or removed by a row that did not name it.
    var besides: Set<String> = []

    public var isEmpty: Bool { bytes == 0 }

    /// What to think about before removing this, or nil when there is nothing:
    /// the tool that made it fetches or builds it again without being asked.
    /// Only rows without one are cleaned on a schedule or ticked as safe.
    public var caution: String? {
        switch id {
        case "trash":          return "Gone for good once emptied"
        case "xcode-archives": return "Your own builds, nothing rebuilds them"
        case "app-caches":     return "A few apps may ask you to sign in again"
        case "logs":           return "Useful if you are chasing a problem"
        case "test-browsers":  return "Tests fail until you install them again"
        case "device-support": return "Xcode copies it again from the device"
        default:               return userData || !regenerates ? "Check what is in it first" : nil
        }
    }
}

public enum DiskScan {

    // MARK: - The allowlist

    private static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    /// Every candidate. Paths that don't exist on a given Mac are dropped at
    /// scan time rather than listed as zero.
    public static func targets(home overrideHome: URL? = nil) -> [CleanupTarget] {
        let h = overrideHome ?? home
        var all = [
            CleanupTarget(
                id: "trash", name: "Trash",
                detail: "Files you already deleted. This is the only entry here that is not "
                      + "regenerable. If something in the Trash still matters, take it out first.",
                paths: [h.appending(path: ".Trash")],
                regenerates: false),

            CleanupTarget(
                id: "homebrew", name: "Homebrew downloads",
                detail: "Installer archives Homebrew keeps after installing. It re-downloads "
                      + "any it needs. Equivalent to `brew cleanup`.",
                paths: [h.appending(path: "Library/Caches/Homebrew")],
                regenerates: true),

            CleanupTarget(
                id: "xcode-derived", name: "Xcode DerivedData",
                detail: "Build intermediates and indexes. Xcode rebuilds them; the next build "
                      + "of each project will be a slow one.",
                paths: [h.appending(path: "Library/Developer/Xcode/DerivedData")],
                regenerates: true),

            CleanupTarget(
                id: "simulator-caches", name: "iOS Simulator caches",
                detail: "Cached simulator data. Does not touch the simulators themselves or "
                      + "anything installed in them.",
                paths: [h.appending(path: "Library/Developer/CoreSimulator/Caches")],
                regenerates: true),

            CleanupTarget(
                id: "device-support", name: "Xcode device support files",
                detail: "Debug symbols Xcode copied from iPhones, iPads, Apple Watches, Apple TVs "
                      + "and Apple Vision Pro devices you plugged in, one folder per OS version. "
                      + "Xcode makes a version's folder again the next time a device on that "
                      + "version is attached. Re-copying the symbols takes a few minutes.",
                paths: [h.appending(path: "Library/Developer/Xcode/iOS DeviceSupport"),
                        h.appending(path: "Library/Developer/Xcode/watchOS DeviceSupport"),
                        h.appending(path: "Library/Developer/Xcode/tvOS DeviceSupport"),
                        h.appending(path: "Library/Developer/Xcode/visionOS DeviceSupport")],
                regenerates: true),

            CleanupTarget(
                id: "swiftpm", name: "Swift Package Manager cache",
                detail: "Package sources and manifests SwiftPM keeps in ~/.swiftpm/cache. It "
                      + "fetches again what a build needs. The copy under ~/Library/Caches is "
                      + "part of Application caches below.",
                paths: [h.appending(path: ".swiftpm/cache")],
                regenerates: true),

            CleanupTarget(
                id: "js", name: "npm, Yarn, pnpm and Bun caches",
                detail: "Packages kept for reinstalls. All of them download again on demand. "
                      + "Does not touch any project's node_modules.",
                paths: [h.appending(path: ".npm/_cacache"),
                        h.appending(path: ".bun/install/cache"),
                        h.appending(path: "Library/Caches/Yarn"),
                        h.appending(path: "Library/Caches/pnpm")],
                regenerates: true),

            CleanupTarget(
                id: "python", name: "pip and uv caches",
                detail: "Downloaded wheels and build artefacts. Both re-download on demand. "
                      + "Does not touch any virtualenv.",
                paths: [h.appending(path: "Library/Caches/pip"),
                        h.appending(path: ".cache/uv"),
                        h.appending(path: "Library/Caches/uv")],
                regenerates: true),

            CleanupTarget(
                id: "rust", name: "Cargo registry cache",
                detail: "Downloaded crate sources and archives. Cargo re-fetches what a build "
                      + "needs.",
                paths: [h.appending(path: ".cargo/registry/cache"),
                        h.appending(path: ".cargo/registry/src")],
                regenerates: true),

            CleanupTarget(
                id: "go", name: "Go build cache",
                detail: "Compiled packages from earlier builds. The next build of each project "
                      + "compiles them again.",
                paths: [h.appending(path: "Library/Caches/go-build")],
                regenerates: true),

            CleanupTarget(
                id: "cocoapods", name: "CocoaPods cache",
                detail: "Downloaded pods. `pod install` fetches what it needs. Does not touch any "
                      + "project's Pods folder.",
                paths: [h.appending(path: "Library/Caches/CocoaPods")],
                regenerates: true),

            CleanupTarget(
                id: "test-browsers", name: "Playwright and Puppeteer browsers",
                detail: "Whole copies of Chromium, Firefox and WebKit used for automated tests. "
                      + "Tests fail until you install them again, for example with "
                      + "npx playwright install.",
                paths: [h.appending(path: "Library/Caches/ms-playwright"),
                        h.appending(path: ".cache/puppeteer")],
                regenerates: true),

            CleanupTarget(
                id: "gradle", name: "Gradle caches",
                detail: "Downloaded dependencies and build caches. Gradle re-fetches them.",
                paths: [h.appending(path: ".gradle/caches")],
                regenerates: true),

            CleanupTarget(
                id: "app-caches", name: "Application caches",
                detail: "What apps keep under ~/Library/Caches so they need not redo work: "
                      + "thumbnails, decoded images, fetched data. Apps rebuild it. Some will "
                      + "feel slow once, and a few may want signing in to again. Apps that are "
                      + "open now are left alone.",
                paths: [h.appending(path: "Library/Caches")],
                regenerates: true),

            CleanupTarget(
                id: "logs", name: "Logs",
                detail: "Diagnostic logs written by apps. Worth keeping if you are in the "
                      + "middle of debugging something.",
                paths: [h.appending(path: "Library/Logs")],
                regenerates: true),

            // Last, and kept apart from the caches above: this is not something
            // a tool rebuilds. See `CleanupTarget.userData`.
            CleanupTarget(
                id: "xcode-archives", name: "Xcode Archives",
                detail: "Archives of apps you built. They hold the debug symbols you need to read "
                      + "crash reports from released builds. Remove only ones you no longer ship.",
                paths: [h.appending(path: "Library/Developer/Xcode/Archives")],
                regenerates: false,
                userData: true),
        ]
        if let i = all.firstIndex(where: { $0.id == "app-caches" }) {
            let root = h.appending(path: "Library/Caches").path + "/"
            all[i].besides = Set(all.flatMap(\.paths).map(\.path).filter { $0.hasPrefix(root) })
        }
        return all
    }

    /// What "Select all" ticks: every row that is a cache, and never user data.
    public static func selectableIDs(_ targets: [CleanupTarget]) -> Set<String> {
        Set(targets.filter { !$0.userData }.map(\.id))
    }

    /// Rows that need no thought. See `CleanupTarget.caution`.
    static func safeIDs(_ targets: [CleanupTarget]) -> Set<String> {
        Set(targets.filter { $0.caution == nil }.map(\.id))
    }

    // MARK: - Safety

    /// The last line of defence before anything is removed.
    ///
    /// The allowlist above is the intended safety mechanism; this exists because
    /// an allowlist is only as good as the next edit to it. Every deletion is
    /// checked again, against the resolved path, immediately before it happens.
    ///
    /// Rejects anything that is not inside one of a few known-cache roots under
    /// the user's own home, and anything that resolves out of them — a symlink
    /// in a cache directory pointing at your documents is not hypothetical, it
    /// is how this kind of tool destroys data.
    public static func isSafeToDelete(_ url: URL, home overrideHome: URL? = nil) -> Bool {
        let h = (overrideHome ?? home).standardizedFileURL.resolvingSymlinksInPath()

        // Resolve before testing: the check must apply to where the path really
        // goes, not to what it is spelled as.
        let target = url.standardizedFileURL.resolvingSymlinksInPath()

        let homeParts = h.pathComponents
        let parts = target.pathComponents

        // Must be strictly inside the home directory.
        guard parts.count > homeParts.count, Array(parts.prefix(homeParts.count)) == homeParts else {
            return false
        }
        // No ".." survived standardisation.
        guard !parts.contains("..") else { return false }

        let rest = Array(parts.dropFirst(homeParts.count))

        // Never the home directory itself, and never a bare top-level folder:
        // "~/Library" or "~/Documents" must be unreachable however we got here.
        guard rest.count >= 2 else { return rest == [".Trash"] }

        let allowedRoots: [[String]] = [
            [".Trash"],
            ["Library", "Caches"],
            ["Library", "Logs"],
            ["Library", "Developer", "Xcode", "DerivedData"],
            ["Library", "Developer", "CoreSimulator", "Caches"],
            ["Library", "Developer", "Xcode", "iOS DeviceSupport"],
            ["Library", "Developer", "Xcode", "watchOS DeviceSupport"],
            ["Library", "Developer", "Xcode", "tvOS DeviceSupport"],
            ["Library", "Developer", "Xcode", "visionOS DeviceSupport"],
            // User data, not a cache. Allowed only because the Archives row is
            // opt-in; nothing else here may reach into Xcode's other folders.
            ["Library", "Developer", "Xcode", "Archives"],
            [".swiftpm", "cache"],
            [".npm", "_cacache"],
            [".cache", "uv"],
            [".cache", "puppeteer"],
            [".bun", "install", "cache"],
            [".cargo", "registry"],
            [".gradle", "caches"],
        ]
        return allowedRoots.contains { root in
            rest.count >= root.count && Array(rest.prefix(root.count)) == root
        }
    }

    // MARK: - Directories we decline to look inside

    /// Subdirectories of `~/Library/Caches` that are skipped entirely — not
    /// measured, not cleaned, not opened.
    ///
    /// These sit behind TCC. Merely *enumerating* one makes macOS put up
    /// "Boost.app would like to access Apple Music, your music and video
    /// activity, and your media library", which is both alarming and untrue:
    /// the scanner wants a byte count and has no interest in the contents. A
    /// disk cleaner that asks for your media library is indistinguishable from
    /// the ones that deserve the suspicion, and this app's security policy
    /// promises it reads no personal data. Costing a few hundred MB of
    /// reclaimable space to keep that promise is the right trade.
    ///
    /// Matched on the first path component under Caches, so
    /// `com.apple.Music/anything` is covered by the one entry.
    private static let skippedCacheDirectories: Set<String> = [
        "com.apple.Music",
        "com.apple.iTunes",
        "com.apple.itunescloudd",
        "com.apple.AMPLibraryAgent",
        "com.apple.amp.mediasharingd",
        "com.apple.AppleMediaServices",
        "com.apple.TV",
        "com.apple.photolibraryd",
        "com.apple.Photos",
        "com.apple.Safari",          // Full Disk Access territory
        "CloudKit",                  // may hold synced personal data
    ]

    /// True for a path we will not open. Checked before enumerating, because
    /// the prompt is triggered by the first access, not by a failure.
    static func isSkipped(_ url: URL, home overrideHome: URL? = nil) -> Bool {
        let h = (overrideHome ?? home).standardizedFileURL
        let cachesParts = h.appending(path: "Library/Caches").pathComponents
        let parts = url.standardizedFileURL.pathComponents
        guard parts.count > cachesParts.count,
              Array(parts.prefix(cachesParts.count)) == cachesParts else { return false }
        return skippedCacheDirectories.contains(parts[cachesParts.count])
    }

    /// True for a cache folder that also holds work. JetBrains IDEs and Android
    /// Studio keep Local History, the only copy of unsaved edits, inside theirs.
    static func holdsLocalHistory(_ path: String) -> Bool {
        let fm = FileManager.default
        var isFolder: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isFolder), isFolder.boolValue else { return false }
        if fm.fileExists(atPath: path + "/LocalHistory") { return true }
        // A folder that cannot be read might hold it, so it stays.
        guard let inside = try? fm.contentsOfDirectory(atPath: path) else { return true }
        return inside.contains { fm.fileExists(atPath: "\(path)/\($0)/LocalHistory") }
    }

    /// Whether a folder in Caches belongs to an app that is open. `running` holds
    /// bundle ids and names. Folders go by the id, the name, the id of a helper
    /// (`com.example.app.ShipIt`) or only the vendor (`Google`, `BraveSoftware`).
    /// A vendor's folder counts as open if any of its apps is.
    static func belongsToOpenApp(_ folder: String, running: Set<String>) -> Bool {
        let folder = folder.lowercased()
        return running.contains { app in
            let app = app.lowercased()
            if folder == app || folder.hasPrefix(app + ".") { return true }
            let parts = app.split(separator: ".")
            guard !folder.contains("."), parts.count >= 3 else { return false }
            let vendor = String(parts[1])
            return folder == vendor || (vendor.count >= 4 && folder.hasPrefix(vendor))
        }
    }

    private enum Verdict { case remove, leave, inUse }

    /// The one answer to "may this item inside a target go?", asked both when
    /// measuring and when removing, so a row never promises what it will not do.
    private static func verdict(_ name: String, in root: String, of target: CleanupTarget,
                                home: URL?, running: Set<String>) -> Verdict {
        let path = root + "/" + name
        if target.besides.contains(path) || isSkipped(URL(fileURLWithPath: path), home: home) { return .leave }
        switch target.id {
        case "app-caches":
            if holdsLocalHistory(path) { return .leave }
            return belongsToOpenApp(name, running: running) ? .inUse : .remove
        case "test-browsers":
            // Playwright's MCP server keeps browser profiles here, logins included.
            return name.hasPrefix("mcp-") ? .leave : .remove
        default:
            return .remove
        }
    }

    // MARK: - Measuring

    /// Total size on disk of everything under `url`. See `FolderSize`.
    public static func size(of url: URL) -> UInt64 {
        FolderSize.bytes(of: url)
    }

    /// Measures every target. Slow enough (seconds, on a large cache) that it
    /// must not be called on the main thread.
    ///
    /// `running` is as for `clean`: what it would leave is not counted.
    public static func scan(home overrideHome: URL? = nil, running: Set<String> = []) -> [CleanupTarget] {
        let links = FolderSize.LinkSet()
        let measured = targets(home: overrideHome).map { target in
            var t = target
            t.bytes = target.paths.reduce(0) { sum, url in
                let root = url.path
                return sum + FolderSize.bytes(of: url, links: links) { path in
                    // Asked about every folder; only the target's own items matter.
                    guard path.hasPrefix(root + "/") else { return false }
                    let name = String(path.dropFirst(root.count + 1))
                    return !name.contains("/")
                        && verdict(name, in: root, of: target, home: overrideHome, running: running) != .remove
                }
            }
            return t
        }
        .filter { !$0.isEmpty }
        // User data always sorts after the caches, whatever order the catalog
        // is edited into.
        let sorted = measured.sorted { $0.bytes > $1.bytes }
        return sorted.filter { !$0.userData } + sorted.filter { $0.userData }
    }

    // MARK: - Docker (information only)

    /// Where Docker Desktop keeps its virtual disk. Information only: nothing
    /// here is ever offered for deletion, and none of these paths is in the
    /// allowlist above.
    public struct DockerImage: Sendable, Equatable {
        public let path: URL
        public let bytes: UInt64
    }

    /// The command Docker documents for freeing that space from inside Docker.
    public static let dockerPruneCommand = "docker system prune"

    /// Size of Docker Desktop's disk image, or nil when it is not there.
    ///
    /// Stats the known file paths one at a time and never lists a directory.
    /// `~/Library/Containers` belongs to other apps, and listing inside one can
    /// make macOS ask for permission. A plain `attributesOfItem` on a single
    /// path is the whole read, and any failure means "do not show it".
    ///
    /// The size is what the file takes on disk now, not its sparse length.
    public static func dockerImage(home overrideHome: URL? = nil) -> DockerImage? {
        let h = overrideHome ?? home
        let base = "Library/Containers/com.docker.docker/Data"
        let candidates = [
            "\(base)/vms/0/data/Docker.raw",
            "\(base)/vms/0/Docker.raw",
            "\(base)/vms/0/data/Docker.qcow2",
            "\(base)/com.docker.driver.amd64-linux/Docker.qcow2",
        ]
        for relative in candidates {
            let url = h.appending(path: relative)
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
                  attrs[.type] as? FileAttributeType == .typeRegular,
                  let size = (attrs[.size] as? NSNumber)?.uint64Value, size > 0 else { continue }
            // The image is sparse: its length is the most it may grow to, often
            // hundreds of times what it takes on disk. The allocated size is the
            // space Docker is using now, which is the number worth showing.
            let values = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey])
            let used = UInt64(values?.totalFileAllocatedSize ?? values?.fileAllocatedSize ?? 0)
            guard used > 0 else { continue }
            return DockerImage(path: url, bytes: used)
        }
        return nil
    }

    // MARK: - Removing

    public struct CleanResult: Sendable {
        public var freed: UInt64 = 0
        public var removed: Int = 0
        public var refused: [String] = []
        public var failed: [String] = []
        /// The part of `freed` that was already in the Trash.
        public var emptied: UInt64 = 0
        /// Moved to the Trash: not free until it is emptied.
        public var trashed: UInt64 = 0
        /// Left alone because the app is open, or a file in it is.
        public var inUse: [String] = []
    }

    /// Empties the contents of each target, leaving the directory itself in
    /// place — tools expect their cache directory to exist.
    ///
    /// `dryRun` reports what would go without touching anything.
    ///
    /// `running` holds the bundle ids and names of open apps. Pulling a cache
    /// from under a running app can crash it or lose what it was writing.
    static func clean(_ targets: [CleanupTarget], dryRun: Bool = false,
                             home overrideHome: URL? = nil,
                             running: Set<String> = [],
                             openFiles: OpenFiles = .none, toTrash: Bool = false,
                             trash: (URL) throws -> Void = {
                                 try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
                             }) -> CleanResult {
        let fm = FileManager.default
        var result = CleanResult()
        let links = FolderSize.LinkSet()

        // The Trash is emptied before anything is put in it, and not at all
        // when the point was to be able to get things back.
        let ordered = (toTrash ? [] : targets.filter { $0.id == "trash" }) + targets.filter { $0.id != "trash" }
        for target in ordered {
            for root in target.paths {
                guard fm.fileExists(atPath: root.path) else { continue }
                guard isSafeToDelete(root, home: overrideHome) else {
                    result.refused.append(root.path)
                    continue
                }
                let children = (try? fm.contentsOfDirectory(at: root,
                                                            includingPropertiesForKeys: nil,
                                                            options: [])) ?? []
                for child in children {
                    switch verdict(child.lastPathComponent, in: root.path, of: target,
                                   home: overrideHome, running: running) {
                    case .remove: break
                    case .leave:  continue
                    case .inUse:
                        result.inUse.append(child.lastPathComponent)
                        continue
                    }
                    if target.id != "trash", openFiles.isUsed(child.path) {
                        result.inUse.append(child.lastPathComponent)
                        continue
                    }
                    guard isSafeToDelete(child, home: overrideHome) else {
                        result.refused.append(child.path)
                        continue
                    }
                    let bytes = FolderSize.bytes(of: child, links: links)
                    if dryRun {
                        result.freed += bytes
                        result.removed += 1
                        continue
                    }
                    do {
                        // Your own work always goes to the Trash. Caches do when
                        // asked. The Trash itself can only be emptied.
                        if target.userData || toTrash {
                            try trash(child)
                            result.trashed += bytes
                        } else {
                            try fm.removeItem(at: child)
                            result.freed += bytes
                            if target.id == "trash" { result.emptied += bytes }
                        }
                        result.removed += 1
                    } catch {
                        // In use, or owned by another user. Not worth failing
                        // the whole run over — report and carry on.
                        result.failed.append(child.lastPathComponent)
                    }
                }
            }
        }
        return result
    }
}
