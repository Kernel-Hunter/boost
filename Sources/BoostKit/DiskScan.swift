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
                      + "`npx playwright install`.",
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
        if fm.fileExists(atPath: path + "/LocalHistory") { return true }
        return ((try? fm.contentsOfDirectory(atPath: path)) ?? [])
            .contains { fm.fileExists(atPath: "\(path)/\($0)/LocalHistory") }
    }

    // MARK: - Measuring

    /// Total size on disk of everything under `url`. See `FolderSize`.
    public static func size(of url: URL) -> UInt64 {
        size(of: url, links: FolderSize.LinkSet())
    }

    static func size(of url: URL, links: FolderSize.LinkSet, home overrideHome: URL? = nil,
                     besides others: Set<String> = []) -> UInt64 {
        let caches = (overrideHome ?? home).standardizedFileURL.appending(path: "Library/Caches").path + "/"
        // Runs for every folder, so it only looks at direct children of Caches.
        return FolderSize.bytes(of: url, links: links) { path in
            if others.contains(path) { return true }
            guard path.hasPrefix(caches) else { return false }
            let rest = path.dropFirst(caches.count)
            return !rest.contains("/")
                && (skippedCacheDirectories.contains(String(rest)) || holdsLocalHistory(path))
        }
    }

    /// Measures every target. Slow enough (seconds, on a large cache) that it
    /// must not be called on the main thread.
    public static func scan(home overrideHome: URL? = nil) -> [CleanupTarget] {
        let links = FolderSize.LinkSet()
        let measured = targets(home: overrideHome).map { target in
            var t = target
            t.bytes = target.paths.reduce(0) {
                $0 + size(of: $1, links: links, home: overrideHome, besides: target.besides)
            }
            return t
        }
        .filter { !$0.isEmpty }
        // User data always sorts after the caches, whatever order the catalog
        // is edited into.
        return measured.filter { !$0.userData } + measured.filter { $0.userData }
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
        /// Caches of apps that are open, left alone.
        public var inUse: [String] = []
    }

    /// Empties the contents of each target, leaving the directory itself in
    /// place — tools expect their cache directory to exist.
    ///
    /// `dryRun` reports what would go without touching anything.
    ///
    /// `running` holds the bundle ids and names of open apps. Pulling a cache
    /// from under a running app can crash it or lose what it was writing.
    public static func clean(_ targets: [CleanupTarget], dryRun: Bool = false,
                             home overrideHome: URL? = nil,
                             running: Set<String> = []) -> CleanResult {
        let fm = FileManager.default
        var result = CleanResult()

        for target in targets {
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
                    if isSkipped(child, home: overrideHome) || target.besides.contains(root.path + "/" + child.lastPathComponent) { continue }
                    if target.id == "app-caches" {
                        if holdsLocalHistory(child.path) { continue }
                        if running.contains(child.lastPathComponent) {
                            result.inUse.append(child.lastPathComponent)
                            continue
                        }
                    }
                    guard isSafeToDelete(child, home: overrideHome) else {
                        result.refused.append(child.path)
                        continue
                    }
                    let bytes = size(of: child)
                    if dryRun {
                        result.freed += bytes
                        result.removed += 1
                        continue
                    }
                    do {
                        // Caches are rebuilt by their owner, so they are removed
                        // outright. User data goes to the Trash so it can be put back.
                        if target.userData {
                            try fm.trashItem(at: child, resultingItemURL: nil)
                        } else {
                            try fm.removeItem(at: child)
                        }
                        result.freed += bytes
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
