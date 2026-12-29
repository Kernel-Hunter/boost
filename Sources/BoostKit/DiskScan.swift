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

    /// Chromium's own disk caches. It opens files in them all day, and makes a
    /// folder again when it is gone, so an app that is open does not matter:
    /// pages load, logins stay, and the next visit fills the cache.
    var fineWhileOpen: Bool { ["browsers", "inside-apps"].contains(id) }

    /// Asked for by hand: tools go although a program runs from them. It may
    /// need a restart, so they always go to the Trash.
    var evenInUse = false
    var canGoInUse: Bool { id == "npx-tools" }

    /// What stays because a program is using it. Not part of `bytes`.
    public struct Held: Equatable, Sendable {
        public var bytes: UInt64
        public var by: String
    }
    public internal(set) var held: [Held] = []

    public var isEmpty: Bool { bytes == 0 }
    public var heldBytes: UInt64 { held.reduce(0) { $0 + $1.bytes } }
    /// A row with nothing to remove still shows when a lot is in use, so what
    /// was found and kept is never a mystery.
    var isShown: Bool { !isEmpty || heldBytes >= 10_000_000 }

    /// What to think about before removing this, or nil when there is nothing:
    /// the tool that made it fetches or builds it again without being asked.
    /// Only rows without one are cleaned on a schedule or ticked as safe.
    public var caution: String? {
        switch id {
        case "trash":          return "Gone for good once emptied"
        case "xcode-archives": return "Your own builds, nothing rebuilds them"
        case "app-caches":     return "A few apps may ask you to sign in again"
        case "logs":           return "Useful if you are chasing a problem"
        case "yarn-berry":     return "Some projects need \"yarn install\" before they run"
        case "test-browsers":  return "Tests fail until you install them again"
        case "device-support": return "Xcode copies it again from the device"
        case "go-modules":     return "Every Go project downloads what it needs again"
        case "hooks":          return "The next commit in each project sets them up again"
        case "npx":            return "Some AI tools keep what they remember in here"
        case "rust-versions":  return "A project set to one of these downloads it again"
        case "dart":           return "Dart and Flutter projects need \"pub get\" before they build"
        case "worktrees":      return "Its commits stay, the folder goes to the Trash"
        case "aerials":        return "macOS downloads the ones you use again"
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
                        h.appending(path: ".npm/_logs"),
                        h.appending(path: ".cache/node/corepack"),
                        h.appending(path: ".bun/install/cache"),
                        h.appending(path: "Library/Caches/Yarn"),
                        h.appending(path: "Library/Caches/pnpm")],
                regenerates: true),

            // Its own row: with Plug'n'Play a project runs straight from here.
            CleanupTarget(
                id: "yarn-berry", name: "Yarn 2 and later packages",
                detail: "Packages shared by projects that use a newer Yarn. Yarn downloads them again.",
                paths: [h.appending(path: ".yarn/berry/cache")],
                regenerates: true),

            // Its own row: a server can keep its data beside its code, as the
            // memory server of the Model Context Protocol does.
            CleanupTarget(
                id: "npx-tools", name: "Tools run with npx",
                detail: "Each downloads again when you run it. Only folders with nothing in them "
                      + "but the download. The ones in use stay.",
                paths: [h.appending(path: ".npm/_npx")],
                regenerates: true),

            CleanupTarget(
                id: "npx", name: "npx tools with files of their own",
                detail: "Something was written here after the download, or it was updated since. AI tools "
                      + "can keep their notes in these folders, and those do not come back.",
                paths: [h.appending(path: ".npm/_npx")],
                regenerates: false, userData: true),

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
                detail: "Downloaded crate sources, archives and Git copies. Cargo re-fetches what "
                      + "a build needs. Your installed tools stay.",
                paths: [h.appending(path: ".cargo/git"),
                        h.appending(path: ".cargo/registry/cache"),
                        h.appending(path: ".cargo/registry/src"),
                        h.appending(path: ".cargo/registry/index")],
                regenerates: true),

            CleanupTarget(
                id: "rust-versions", name: "Extra Rust versions",
                detail: "Compilers rustup installed beside your default one. Your default one and any set for a folder stay. "
                      + "A project with its own rust-toolchain file downloads the version it names again.",
                paths: [h.appending(path: ".rustup/toolchains")],
                regenerates: true),

            CleanupTarget(
                id: "go", name: "Go build cache",
                detail: "Compiled packages from earlier builds. The next build of each project "
                      + "compiles them again.",
                paths: [h.appending(path: "Library/Caches/go-build")],
                regenerates: true),

            CleanupTarget(
                id: "go-modules", name: "Go modules",
                detail: "The source of every package your Go projects ever used, all versions. "
                      + "The next build downloads what it needs, so it takes a connection.",
                paths: [h.appending(path: "go/pkg/mod")],
                regenerates: true),

            CleanupTarget(
                id: "modules", name: "Compiled Clang modules",
                detail: "Headers that clang and swiftc keep ready for builds in the Terminal. The "
                      + "next one makes them again.",
                paths: [moduleCache(home: overrideHome)],
                regenerates: true),

            CleanupTarget(
                id: "hooks", name: "Commit hook tools",
                detail: "What pre-commit and prek set up to check your commits. Changes they put "
                      + "aside for you stay.",
                paths: [h.appending(path: ".cache/pre-commit")]
                    + ["repos", "hooks", "tools", "cache"].map { h.appending(path: ".cache/prek/\($0)") },
                regenerates: true),

            CleanupTarget(
                id: "dart", name: "Dart and Flutter packages",
                detail: "The packages your Dart projects point at. Each project fetches its own "
                      + "again with pub get. Tools you installed with Dart stay.",
                paths: [h.appending(path: ".pub-cache/hosted"), h.appending(path: ".pub-cache/git")],
                regenerates: true),

            CleanupTarget(
                id: "other-tools", name: "Other developer tools",
                detail: "Downloads kept by Composer, Bundler, pyenv, rbenv, nvm, opam, Expo, "
                      + "Prisma, Firebase, Codex, Claude Code and Android's tools. Each fetches what it needs again.",
                paths: otherTools.map { h.appending(path: $0) },
                regenerates: true),

            CleanupTarget(
                id: "cocoapods", name: "CocoaPods cache",
                detail: "Downloaded pods. `pod install` fetches what it needs. Does not touch any "
                      + "project's Pods folder.",
                paths: [h.appending(path: "Library/Caches/CocoaPods")],
                regenerates: true),

            CleanupTarget(
                id: "test-browsers", name: "Test browsers",
                detail: "Whole browsers that Playwright, Puppeteer and Cypress downloaded for automated tests. "
                      + "Tests fail until you install them again, for example with "
                      + "npx playwright install.",
                paths: [h.appending(path: "Library/Caches/ms-playwright"),
                        h.appending(path: ".cache/puppeteer"),
                        h.appending(path: "Library/Caches/Cypress")],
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
                id: "system-caches", name: "macOS caches",
                detail: "What macOS keeps for its help pages, maps, tips, App Store and on-device models. "
                      + "It makes or fetches them again by itself. None of it holds a sign-in.",
                paths: systemCaches.map { h.appending(path: "Library/Caches/" + $0) },
                regenerates: true),

            CleanupTarget(
                id: "browsers", name: "Browser caches",
                detail: "Web pages and scripts that Chrome, Comet, Edge, Brave and others keep to load "
                      + "sites faster. Logins, history and bookmarks are kept elsewhere. An open browser can stay open.",
                paths: browsers.keys.sorted().map { h.appending(path: "Library/Caches/" + $0) },
                regenerates: true),

            CleanupTarget(
                id: "inside-apps", name: "Caches inside apps",
                detail: "Browsers and apps built like one (Slack, Discord, VS Code) keep web pages, "
                      + "scripts and shaders among their own files. Open apps can stay open. "
                      + "Logins, chats and settings are never part of it.",
                paths: appCaches(home: h),
                regenerates: true),

            CleanupTarget(
                id: "aerials", name: "Aerial wallpaper videos",
                detail: "The moving wallpapers and screen savers macOS downloaded, often a few "
                      + "hundred megabytes each. The one in use stays.",
                paths: [h.appending(path: aerials.joined(separator: "/"))],
                regenerates: true),

            CleanupTarget(
                id: "logs", name: "Logs",
                detail: "Diagnostic logs written by apps. Worth keeping if you are in the "
                      + "middle of debugging something.",
                paths: [h.appending(path: "Library/Logs")],
                regenerates: true),

            CleanupTarget(
                id: "worktrees", name: "Finished agent worktrees",
                detail: "Copies of a project that Claude Code made to work in. Listed only when every change in them "
                      + "is committed. The commits and branches stay in the project.",
                paths: Worktrees.folders(home: h),
                regenerates: false,
                userData: true),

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

    /// Browsers built on Chromium, by their folder in Caches, with the name each
    /// goes by when it is open.
    private static let browsers = [
        "Comet": "Comet", "Google/Chrome": "Google Chrome", "Google/Chrome Beta": "Google Chrome Beta",
        "Google/Chrome Canary": "Google Chrome Canary", "Microsoft Edge": "Microsoft Edge", "BraveSoftware/Brave-Browser": "Brave Browser",
        "Vivaldi": "Vivaldi", "Chromium": "Chromium", "Arc": "Arc", "com.operasoftware.Opera": "Opera",
    ]

    /// A cache folder itself, a profile with one, or a folder of such profiles.
    private static func holdsWebCache(_ path: String) -> Bool {
        let fm = FileManager.default, names = ["Cache", "Code Cache"]
        func has(_ folder: String) -> Bool { names.contains { fm.fileExists(atPath: folder + "/" + $0) } }
        if names.contains((path as NSString).lastPathComponent) || has(path) { return true }
        return ((try? fm.contentsOfDirectory(atPath: path)) ?? []).contains { has(path + "/" + $0) }
    }

    private static func browser(at root: String) -> String? {
        root.range(of: "/Library/Caches/").flatMap { browsers[String(root[$0.upperBound...])] }
    }

    /// Parts of macOS whose cache is known to hold nothing but copies. A name that
    /// is not here stays under Application caches, with its warning.
    private static let systemCaches = [
        "com.apple.helpd", "GeoServices", "com.apple.e5rt.e5bundlecache", "com.apple.intelligenceflow.intelligenceflowd",
        "com.apple.ctcategories.service", "com.apple.amsengagementd", "com.apple.appstoreagent", "com.apple.tipsd",
        "com.apple.FeatureAccessAgent", "com.apple.geoanalyticsd",
    ]

    private static let aerials = ["Library", "Application Support", "com.apple.wallpaper", "aerials", "videos"]

    /// Folders inside tools' own ones, never the parent: next to them are
    /// installed programs, signing keys and settings.
    private static let otherTools = [
        ".dartServer/.analysis-driver", ".composer/cache", ".bundle/cache",
        ".pyenv/cache", ".rbenv/cache", ".nvm/.cache", ".opam/download-cache", ".expo/android-apk-cache", ".expo/ios-simulator-app-cache",
        ".cache/prisma", ".cache/firebase/emulators", ".cache/giget", ".android/cache", ".android/build-cache",
        "Library/Caches/Codex", "Library/Caches/com.openai.codex", "Library/Caches/claude-cli-nodejs",
    ]

    /// Where clang keeps compiled modules: in the user's part of /var/folders,
    /// not in the home folder.
    static func moduleCache(home overrideHome: URL?) -> URL {
        let base: URL
        if let overrideHome {
            base = overrideHome.appending(path: "DarwinCache")
        } else {
            var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
            guard confstr(_CS_DARWIN_USER_CACHE_DIR, &buffer, buffer.count) > 1 else { return home.appending(path: ".no-module-cache") }
            base = URL(fileURLWithPath: String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self))
        }
        return base.appending(path: "clang/ModuleCache")
    }

    // MARK: - Caches inside apps

    /// The names Chromium gives its caches. Apps built on it are recognised by
    /// these and by the files that always sit beside them, not by a list.
    private static let shapes: Set<String> = [
        "Cache", "Code Cache", "GPUCache", "ShaderCache", "GrShaderCache", "DawnCache", "DawnWebGPUCache",
        "DawnGraphiteCache", "GraphiteDawnCache", "CachedData", "component_crx_cache",
    ]

    /// Not web caches but code made ready for the app itself. These wait until it
    /// is closed.
    private static let waiting: Set<String> = ["CachedData", "component_crx_cache"]

    /// Folders of macOS and of people's own things. Opening some of them makes
    /// macOS ask about contacts or calls.
    private static func isPrivate(_ app: String) -> Bool {
        app.hasPrefix("com.apple.") || app.hasPrefix(".") || ["AddressBook", "CallHistoryDB", "CallHistoryTransactions", "MobileSync",
            "SyncServices", "Knowledge", "CloudDocs", "iCloud", "FileProvider", "JetBrains", "Dock"].contains(app)
    }

    private static func appCaches(home: URL) -> [URL] {
        let fm = FileManager.default
        func folders(in url: URL) -> [URL] {
            ((try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])) ?? []).filter {
                let v = try? $0.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                return v?.isDirectory == true && v?.isSymbolicLink != true
            }
        }
        func has(_ name: String, _ url: URL) -> Bool { fm.fileExists(atPath: url.path + "/" + name) }
        func look(_ url: URL, _ depth: Int, _ found: inout [URL]) {
            let inside = folders(in: url)
            if isChromium(url.path) {
                found += inside.filter {
                    guard shapes.contains($0.lastPathComponent) else { return false }
                    // A plain name, so it takes proof: an app of another kind may
                    // keep your only copy in a folder called Cache.
                    return $0.lastPathComponent != "Cache" || has("Cache_Data", $0) || (has("index", $0) && has("data_0", $0))
                }
            }
            guard depth > 0 else { return }
            for folder in inside where !shapes.contains(folder.lastPathComponent) && folder.lastPathComponent != "Service Worker" {
                look(folder, depth - 1, &found)
            }
        }
        var found: [URL] = []
        for app in folders(in: home.appending(path: "Library/Application Support")) where !isPrivate(app.lastPathComponent) {
            look(app, 2, &found)
        }
        return found.sorted { $0.path < $1.path }
    }

    private static func isChromium(_ folder: String) -> Bool {
        ["Local State", "Network Persistent State"].contains { FileManager.default.fileExists(atPath: folder + "/" + $0) }
    }

    /// What Chromium itself puts in a folder called Cache. An app may keep its
    /// own files beside these.
    private static func isCacheFile(_ name: String) -> Bool {
        name == "Cache_Data" || name == "index" || name.range(of: #"^(data_[0-9]+|f_[0-9a-f]+)$"#, options: .regularExpression) != nil
    }

    /// The app a path in Application Support belongs to.
    private static func appName(_ path: String) -> String? {
        let parts = path.components(separatedBy: "/Library/Application Support/")
        return parts.count == 2 ? parts[1].split(separator: "/").first.map(String.init) : nil
    }

    /// What "Select all" ticks: every row that is a cache, and never user data.
    public static func selectableIDs(_ targets: [CleanupTarget]) -> Set<String> {
        Set(targets.filter { !$0.userData && !$0.isEmpty }.map(\.id))
    }

    /// Rows that need no thought. See `CleanupTarget.caution`.
    static func safeIDs(_ targets: [CleanupTarget]) -> Set<String> {
        Set(targets.filter { $0.caution == nil && !$0.isEmpty }.map(\.id))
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

        // The one place outside it, and only that folder.
        let modules = moduleCache(home: overrideHome).standardizedFileURL.resolvingSymlinksInPath().pathComponents
        if parts.starts(with: modules), modules.suffix(2) == ["clang", "ModuleCache"], !parts.contains("..") { return true }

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
            [".npm", "_npx"],
            [".npm", "_logs"],
            [".cache", "node", "corepack"],
            [".yarn", "berry", "cache"],
            [".cache", "uv"],
            [".cache", "puppeteer"],
            [".bun", "install", "cache"],
            [".cargo", "registry"],
            [".rustup", "toolchains"],
            [".cargo", "git"],
            [".gradle", "caches"],
            ["go", "pkg", "mod"],
            [".pub-cache", "hosted"],
            [".pub-cache", "git"],
            [".cache", "pre-commit"],
            [".cache", "prek", "repos"],
            [".cache", "prek", "hooks"],
            [".cache", "prek", "tools"],
            [".cache", "prek", "cache"],
            aerials,
        ] + otherTools.map { $0.components(separatedBy: "/") }
        // The folder of worktrees, or one whole worktree in it.
        if rest.suffix(2) == [".claude", "worktrees"] { return true }
        if rest.count >= 4, rest.dropLast().suffix(2) == [".claude", "worktrees"] { return Worktrees.isWorktree(target.path) }
        // Inside an app's own folder, only below one of the known cache names.
        if rest.starts(with: ["Library", "Application Support"]), rest.count >= 4, !isPrivate(rest[2]) {
            // The name alone proves nothing, so the files beside it are looked at.
            guard !rest.contains("Service Worker"), let at = rest.dropFirst(3).firstIndex(where: shapes.contains) else { return false }
            return isChromium(h.path + "/" + rest[..<at].joined(separator: "/"))
        }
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
        "FamilyCircle",
        "huggingface",               // models, which have their own screen
    ]

    /// Accounts, sign-ins, iCloud and passwords. Clearing one signs you out or
    /// starts a long sync, and gives back next to nothing. The Dock and Finder
    /// lose their icons until you log in again.
    private static let skippedPrefixes = [
        "com.apple.appleaccount", "com.apple.amsaccounts", "com.apple.akd", "com.apple.AuthKit", "com.apple.accounts", "com.apple.icloud",
        "com.apple.bird", "com.apple.cloudd", "com.apple.security", "com.apple.keychain", "com.apple.Passwords", "com.apple.dock",
        "com.apple.finder", "com.apple.inputmethod", "com.1password", "com.agilebits", "com.bitwarden", "com.lastpass", "com.dashlane",
        "org.keepassxc", "me.proton.pass", "in.sinew.enpass",
    ].map { $0.lowercased() }

    /// True for a path we will not open. Checked before enumerating, because
    /// the prompt is triggered by the first access, not by a failure.
    static func isSkipped(_ url: URL, home overrideHome: URL? = nil) -> Bool {
        let h = (overrideHome ?? home).standardizedFileURL
        let cachesParts = h.appending(path: "Library/Caches").pathComponents
        let parts = url.standardizedFileURL.pathComponents
        // macOS does not make this folder again. Once it is gone, no crash of
        // any app is written down any more.
        let reports = h.appending(path: "Library/Logs/DiagnosticReports").pathComponents
        if parts.starts(with: reports) { return true }
        guard parts.count > cachesParts.count,
              Array(parts.prefix(cachesParts.count)) == cachesParts else { return false }
        let name = parts[cachesParts.count], plain = name.lowercased()
        return skippedCacheDirectories.contains(name) || skippedPrefixes.contains(where: plain.hasPrefix)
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

    /// True for an npx folder with only the download in it: npm finished it, and
    /// nothing was written since but the two files npx itself keeps up to date.
    private static func isOnlyDownload(_ folder: String) -> Bool {
        if isUnfinished(folder) { return true }
        let fm = FileManager.default, root = URL(fileURLWithPath: folder)
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .contentModificationDateKey]
        func changed(_ url: URL) -> Date? { (try? url.resourceValues(forKeys: keys))?.contentModificationDate }
        guard let done = changed(root.appending(path: "node_modules/.package-lock.json")) else { return false }
        // An update rewrites npm's list, and notes from before it then look like
        // part of the download. So a folder updated later is not vouched for,
        // and neither is one with anything beside what npm puts there.
        let own: Set<String> = ["package.json", "package-lock.json"]
        guard let made = (try? fm.attributesOfItem(atPath: folder))?[.creationDate] as? Date, done < made.addingTimeInterval(600),
              let top = try? fm.contentsOfDirectory(atPath: folder), Set(top).isSubset(of: own.union(["node_modules"])) else { return false }
        var readable = true
        guard let all = fm.enumerator(at: root, includingPropertiesForKeys: Array(keys), errorHandler: { _, _ in readable = false; return false }) else { return false }
        for case let url as URL in all where !(all.level == 1 && own.contains(url.lastPathComponent)) {
            guard let values = try? url.resourceValues(forKeys: keys), let date = values.contentModificationDate else { return false }
            if values.isDirectory != true, date > done { return false }
        }
        return readable
    }

    /// A download that broke off. npm writes its lists at the end and npx starts
    /// nothing before that, so no tool ever ran from here to leave notes.
    private static func isUnfinished(_ folder: String) -> Bool {
        let fm = FileManager.default
        return (try? fm.contentsOfDirectory(atPath: folder)) == ["node_modules"]
            && !fm.fileExists(atPath: folder + "/node_modules/.package-lock.json")
    }

    /// When anything in a folder last changed. Now, if it cannot be read.
    private static func newest(in folder: String) -> Date {
        let key = URLResourceKey.contentModificationDateKey
        var latest = Date.distantPast, readable = true
        let all = FileManager.default.enumerator(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: [key], errorHandler: { _, _ in readable = false; return false })
        for case let url as URL in all ?? .init() {
            guard let date = (try? url.resourceValues(forKeys: [key]))?.contentModificationDate else { return Date() }
            latest = max(latest, date)
        }
        return readable && latest > .distantPast ? latest : Date()
    }

    /// The packages an npx folder was made for.
    private static func packages(of folder: String) -> Set<String> {
        guard let data = FileManager.default.contents(atPath: folder + "/package.json"),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        return Set((json["dependencies"] as? [String: Any] ?? [:]).keys)
    }

    /// "npm exec @scope/server@latest --stdio" names @scope/server.
    private static func names(in title: String) -> Set<String> {
        Set(title.split(separator: " ").map { word in
            let version = word.dropFirst().firstIndex(of: "@") ?? word.endIndex
            return String(word[..<version])
        })
    }

    /// Whether a Node program that hides its script may run from this folder.
    private static func mayRun(from folder: String, _ open: OpenFiles) -> Bool {
        guard open.programs.contains("node") || open.renamed?.isEmpty == false else { return false }
        guard let renamed = open.renamed else { return true }
        let mine = packages(of: folder)
        if renamed.keys.contains(where: { !names(in: $0).isDisjoint(with: mine) }) { return true }
        // One that matches no folder could be from any used since it started:
        // npx marks a folder each time it starts something from it.
        let shelf = (folder as NSString).deletingLastPathComponent
        let known = ((try? FileManager.default.contentsOfDirectory(atPath: shelf)) ?? []).reduce(into: Set<String>()) { $0.formUnion(packages(of: shelf + "/" + $1)) }
        guard let first = renamed.filter({ names(in: $0.key).isDisjoint(with: known) }).values.min() else { return false }
        guard let used = (try? FileManager.default.attributesOfItem(atPath: folder))?[.modificationDate] as? Date else { return true }
        return used > first.addingTimeInterval(-600)
    }

    enum Verdict { case remove, leave, inUse }

    /// The last look before removing: only a clear yes counts.
    static func staysAfterAll(_ verdict: Verdict) -> Bool { verdict != .remove }

    /// The one answer to "may this item inside a target go?", asked both when
    /// measuring and when removing, so a row never promises what it will not do.
    private static func verdict(_ name: String, in root: String, of target: CleanupTarget,
                                home: URL?, running: Set<String>, open: OpenFiles) -> Verdict {
        let path = root + "/" + name
        if target.besides.contains(path) || isSkipped(URL(fileURLWithPath: path), home: home) { return .leave }
        switch target.id {
        case "app-caches":
            if holdsLocalHistory(path) { return .leave }
            // Poetry keeps its virtual environments here, and projects stop
            // working without them.
            if name == "pypoetry" { return .leave }
            // Browser profiles with their logins.
            if name.hasPrefix("ms-playwright") { return .leave }
            // Music downloaded for offline listening counts on this folder.
            if name == "com.spotify.client" {
                let kept = root.replacingOccurrences(of: "/Library/Caches", with: "/Library/Application Support/Spotify/PersistentCache/offline.bnk")
                let size = (try? FileManager.default.attributesOfItem(atPath: kept))?[.size] as? Int ?? 0
                if size > 1024 { return .inUse }
            }
            return belongsToOpenApp(name, running: running) ? .inUse : .remove
        case "inside-apps":
            if root.hasSuffix("/Cache"), !isCacheFile(name) { return .leave }
            guard let app = appName(path), let end = path.range(of: "/Library/Application Support/")?.upperBound else { return .leave }
            guard waiting.contains((root as NSString).lastPathComponent) else { return .remove }
            // Some apps go by another name than their folder. One that is open
            // always has something of its own open in there.
            return belongsToOpenApp(app, running: running) || open.isUsed(path[..<end] + app) ? .inUse : .remove
        case "aerials":
            // The chosen ones are named in macOS's own settings. If those can
            // not be read, nothing goes.
            let store = URL(fileURLWithPath: root).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Store/Index.plist")
            guard let settings = try? Data(contentsOf: store) else { return .leave }
            let id = (name as NSString).deletingPathExtension
            return settings.range(of: Data(id.utf8)) == nil ? .remove : .inUse
        case "go-modules":
            // Go always makes this one, so without it the folder is someone's own.
            return FileManager.default.fileExists(atPath: root + "/cache/download") ? .remove : .leave
        case "hooks":
            // Edits a hook took out of the way and may not have put back.
            return name.hasPrefix("patch") ? .leave : .remove
        case "rust-versions":
            // Only numbered ones. "stable", "nightly" and your own builds stay,
            // and nothing goes when rustup's settings cannot be read.
            guard name.range(of: #"^[0-9]+\.[0-9]+(\.[0-9]+)?-"#, options: .regularExpression) != nil,
                  let settings = try? String(contentsOfFile: (root as NSString).deletingLastPathComponent + "/settings.toml", encoding: .utf8),
                  settings.contains("default_toolchain") else { return .leave }
            // Settings may leave the platform out: "1.98.1" is "1.98.1-aarch64-apple-darwin".
            let version = name.replacingOccurrences(of: #"-(aarch64|x86_64)-apple-darwin$"#, with: "", options: .regularExpression)
            return settings.contains("\"\(version)\"") || settings.contains("\"\(name)\"") ? .leave : .remove
        case "browsers":
            // A profile has these in it. Anything else is left for what it is.
            return holdsWebCache(path) && browser(at: root) != nil ? .remove : .leave
        case "npx", "npx-tools":
            // Decided again each time, so notes written since the scan are seen.
            if isOnlyDownload(path) != (target.id == "npx-tools") { return .leave }
            if !target.evenInUse, open.isUsed(path) || (!isUnfinished(path) && mayRun(from: path, open)) { return .inUse }
            // Each new try at a download that broke off touches its folder, and
            // goes no further. What tells is when its files last changed.
            if isUnfinished(path) { return newest(in: path).timeIntervalSinceNow > -600 ? .inUse : .remove }
            // npx fills a new folder without holding it open all the time.
            let made = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
            return made.map { $0.timeIntervalSinceNow > -600 } ?? true ? .inUse : .remove
        case "worktrees":
            guard Worktrees.isFinished(path) else { return .leave }
            return open.isUsed(path) ? .inUse : .remove
        case "go":
            // Inputs that fuzzing found. No build brings them back.
            return name == "fuzz" ? .leave : .remove
        case "test-browsers":
            // Playwright's other tools keep browser profiles here, logins
            // included. Only the browsers themselves are "chromium-1200".
            guard root.hasSuffix("/ms-playwright") else { return .remove }
            return name.range(of: #"^(chromium|firefox|webkit|ffmpeg|winldd)[a-z_]*-[0-9]+$"#, options: .regularExpression) == nil ? .leave : .remove
        default:
            return .remove
        }
    }

    /// What would happen to one folder of a target. Measuring and removing both
    /// follow it, so a row never promises more than it does.
    private struct Plan {
        /// Items to remove. `inside` is set when only part of that folder goes.
        struct Part { var items: [URL]; var inside: URL? }
        var parts: [Part] = []
        var held: [(url: URL, by: String)] = []
        var refused: [String] = []
    }

    /// Folders whose items do not depend on each other: a package in use says
    /// nothing about the rest, and the tool fetches a missing one again. Build
    /// folders are not like that and stay whole.
    private static func isShelf(_ name: String, of target: CleanupTarget) -> Bool {
        switch target.id {
        case "python": return name.hasPrefix("archive-v") || name.hasPrefix("environments-v")
        default:       return false
        }
    }

    /// The builder at work in this cache, if there is one.
    private static func builder(of target: CleanupTarget, in open: OpenFiles) -> String? {
        let names = ["go": ["go"], "go-modules": ["go", "gopls", "staticcheck", "golangci-lint"], "dart": ["dart", "flutter", "dartvm", "dartaotruntime"], "rust": ["cargo"], "hooks": ["pre-commit", "prek"],
                     "rust-versions": ["cargo", "rustc", "rustup", "rust-analyzer"],
                     "modules": ["clang", "swiftc", "swift-frontend", "swift-build", "swift-test", "swift-run", "swift-package", "xcodebuild",
                                 "swift-driver", "sourcekit-lsp", "SourceKitService", "make", "ninja", "cmake"],
                     "swiftpm": ["swift-build", "swift-test", "swift-run", "swift-package"]]
        return names[target.id]?.first(where: open.programs.contains)
    }

    /// What to call the reason an item stays.
    private static func keeper(of item: URL, in root: URL, _ target: CleanupTarget, _ open: OpenFiles) -> String {
        if let holder = open.holder(of: item.path) { return holder }
        switch target.id {
        case "npx", "npx-tools": return open.programs.contains("node") ? "node" : "npx"
        case "aerials":          return "your wallpaper or screen saver"
        default:                 break
        }
        if item.lastPathComponent == "com.spotify.client" { return "your offline music in Spotify" }
        return appName(item.path) ?? "an open app"
    }

    private static func plan(_ target: CleanupTarget, in root: URL, home: URL?, running: Set<String>,
                             openFiles: OpenFiles) -> Plan {
        func contents(_ url: URL) -> [URL] {
            ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [])) ?? [])
                .sorted { $0.path < $1.path }
        }
        var plan = Plan(), whole: [URL] = []
        func allowed(_ items: [URL]) -> [URL] {
            items.filter {
                if isSafeToDelete($0, home: home) { return true }
                plan.refused.append($0.path)
                return false
            }
        }
        for child in contents(root) {
            let name = child.lastPathComponent
            // Part of this folder has a row of its own: "Google" holds
            // Chrome's cache, and what other Google apps keep.
            // By name, since the system may spell the same folder two ways.
            let inside = root.path + "/" + name + "/"
            let elsewhere = Set(target.besides.filter { $0.hasPrefix(inside) }.map { $0.dropFirst(inside.count).prefix { $0 != "/" } })
            switch verdict(name, in: root.path, of: target, home: home, running: running, open: openFiles) {
            case .leave: continue
            case .inUse:
                // What has a row of its own is counted there.
                let rest = elsewhere.isEmpty ? [child] : contents(child).filter { !elsewhere.contains($0.lastPathComponent[...]) }
                let by = keeper(of: child, in: root, target, openFiles)
                plan.held += rest.map { ($0, by) }
            case .remove:
                if let tool = builder(of: target, in: openFiles) {
                    plan.held.append((child, tool))
                    continue
                }
                if !elsewhere.isEmpty {
                    var rest: [URL] = []
                    for item in contents(child) where !elsewhere.contains(item.lastPathComponent[...]) {
                        if let holder = openFiles.holder(of: item.path) { plan.held.append((item, holder)) } else { rest.append(item) }
                    }
                    rest = allowed(rest)
                    if !rest.isEmpty { plan.parts.append(.init(items: rest, inside: child)) }
                    continue
                }
                let shelf = isShelf(name, of: target)
                // A uv that has just started may be about to use any package.
                if shelf, let tool = ["uv", "uvx"].first(where: openFiles.recent.contains) {
                    plan.held.append((child, tool))
                    continue
                }
                guard target.id != "trash", !target.fineWhileOpen, !target.evenInUse, let holder = openFiles.holder(of: child.path) else {
                    whole.append(child)
                    continue
                }
                // Someone in the store itself, not in one package, needs all of it.
                guard shelf, let file = openFiles.use(of: child.path), file != "unknown", file != openFiles.real(child.path) else {
                    plan.held.append((child, holder))
                    continue
                }
                var idle: [URL] = []
                for item in contents(child) {
                    if let holder = openFiles.holder(of: item.path) { plan.held.append((item, holder)) } else { idle.append(item) }
                }
                idle = allowed(idle)
                if !idle.isEmpty { plan.parts.append(.init(items: idle, inside: child)) }
            }
        }
        // Go's own download folder is what proves the rest is Go's, so it goes
        // last, and only with everything else.
        if target.id == "go-modules", let i = whole.firstIndex(where: { $0.lastPathComponent == "cache" }) {
            let proof = whole.remove(at: i)
            if plan.held.isEmpty { whole.append(proof) }
        }
        whole = allowed(whole)
        if !whole.isEmpty { plan.parts.append(.init(items: whole)) }
        return plan
    }

    /// One figure for each program, largest first.
    private static func held(_ plan: Plan, links: FolderSize.LinkSet) -> [CleanupTarget.Held] {
        Dictionary(grouping: plan.held, by: \.by)
            .map { by, items in .init(bytes: items.reduce(0) { $0 + FolderSize.bytes(of: $1.url, links: links) }, by: by) }
            .filter { $0.bytes > 0 }
            .sorted { ($0.bytes, $1.by) > ($1.bytes, $0.by) }
    }

    /// Lets folders inside `item` be changed, and says which could not be before.
    private static func unlock(_ item: URL) -> [(String, mode_t)] {
        var changed: [(String, mode_t)] = []
        func open(_ path: String) {
            var info = stat()
            guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR, info.st_mode & S_IWUSR == 0 else { return }
            let mode = info.st_mode & 0o7777
            if fchmodat(AT_FDCWD, path, mode | S_IRWXU, AT_SYMLINK_NOFOLLOW) == 0 { changed.append((path, mode)) }
        }
        open(item.path)
        // Never goes through a link.
        guard let all = FileManager.default.enumerator(atPath: item.path) else { return changed }
        while let inside = all.nextObject() as? String { open(item.path + "/" + inside) }
        return changed
    }

    /// Moves items to the Trash in one folder. One that can not be moved stays
    /// and is named. When the Trash refuses the folder, everything is put back.
    private static func moveTogether(_ items: [URL], from folder: URL,
                                     trash: (URL) throws -> Void) -> (moved: Set<URL>, failed: [String]) {
        guard !items.isEmpty else { return ([], []) }
        let fm = FileManager.default
        let box = folder.deletingLastPathComponent()
            .appending(path: "\(folder.lastPathComponent) (moved by Boost \(UUID().uuidString.prefix(4)))")
        guard (try? fm.createDirectory(at: box, withIntermediateDirectories: false)) != nil
        else { return ([], [folder.lastPathComponent]) }
        var moved: Set<URL> = [], failed: [String] = []
        for item in items {
            do {
                try fm.moveItem(at: item, to: box.appending(path: item.lastPathComponent))
                moved.insert(item)
            } catch { failed.append(item.lastPathComponent) }
        }
        do {
            if !moved.isEmpty { try trash(box) } else { rmdir(box.path) }
            return (moved, failed)
        } catch {
            for item in moved { try? fm.moveItem(at: box.appending(path: item.lastPathComponent), to: item) }
            // Only when empty. What could not go back stays in it, and is named.
            if rmdir(box.path) != 0 { failed.append(box.lastPathComponent) }
            return ([], failed + [folder.lastPathComponent])
        }
    }

    // MARK: - Measuring

    /// Total size on disk of everything under `url`. See `FolderSize`.
    public static func size(of url: URL) -> UInt64 {
        FolderSize.bytes(of: url)
    }

    /// The size of a thing in itself. A browser that is open keeps a clone of
    /// its app elsewhere, and by what removing would free it counted as nothing.
    static func wholeSize(of url: URL) -> UInt64 { FolderSize.bytes(of: url, links: .init(once: true)) }

    /// Measures every target. Slow enough (seconds, on a large cache) that it
    /// must not be called on the main thread.
    ///
    /// `running` is as for `clean`: what it would leave is not counted.
    static func scan(home overrideHome: URL? = nil, running: Set<String> = [],
                            openFiles: OpenFiles = .none) -> [CleanupTarget] {
        let links = FolderSize.LinkSet(), heldLinks = FolderSize.LinkSet()
        let measured = targets(home: overrideHome).map { target in
            var t = target
            for root in target.paths {
                let plan = plan(target, in: root, home: overrideHome, running: running, openFiles: openFiles)
                for part in plan.parts {
                    t.bytes += part.items.reduce(0) { $0 + FolderSize.bytes(of: $1, links: links) }
                }
                t.held += held(plan, links: heldLinks)
            }
            // Several folders of one app are one app.
            t.held = Dictionary(t.held.map { ($0.by, $0.bytes) }, uniquingKeysWith: +)
                .map { .init(bytes: $0.value, by: $0.key) }.sorted { ($0.bytes, $1.by) > ($1.bytes, $0.by) }
            return t
        }
        .filter(\.isShown)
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
        /// How much that is, and who has it.
        public var held: [CleanupTarget.Held] = []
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
                             running: @autoclosure () -> Set<String> = [],
                             openFiles: @autoclosure () -> OpenFiles = .none, toTrash: Bool = false,
                             trash: (URL) throws -> Void = {
                                 try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
                             }) -> CleanResult {
        let fm = FileManager.default
        var result = CleanResult()
        let links = FolderSize.LinkSet(), heldLinks = FolderSize.LinkSet()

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
                let plan = plan(target, in: root, home: overrideHome, running: running(), openFiles: openFiles())
                result.inUse += plan.held.map { $0.url.lastPathComponent }
                result.held += held(plan, links: heldLinks)
                result.refused += plan.refused
                for part in plan.parts {
                    let started = Date()
                    var going = part.items.map { (url: $0, bytes: FolderSize.bytes(of: $0, links: links)) }
                    if dryRun {
                        result.freed += going.reduce(0) { $0 + $1.bytes }
                        result.removed += going.count
                        continue
                    }
                    // Measuring took a while, so something may have started since.
                    var taken: Set<URL> = []
                    if target.id != "trash", !target.fineWhileOpen, !target.evenInUse, Date().timeIntervalSince(started) > 0.5 {
                        let now = openFiles(), tool = builder(of: target, in: now), apps = running()
                        for item in going {
                            // Part of a folder goes by what is said of the whole folder.
                            let asked = part.inside ?? item.url
                            let said = verdict(asked.lastPathComponent, in: root.path, of: target, home: overrideHome, running: apps, open: now)
                            let opened = staysAfterAll(said) ? keeper(of: asked, in: root, target, now) : nil
                            guard let by = tool ?? now.holder(of: item.url.path) ?? opened else { continue }
                            taken.insert(item.url)
                            result.inUse.append(item.url.lastPathComponent)
                            result.held.append(.init(bytes: item.bytes, by: by))
                        }
                        going.removeAll { taken.contains($0.url) }
                    }
                    // Your own work always goes to the Trash. Caches do when
                    // asked. The Trash itself can only be emptied.
                    let trashing = target.userData || target.evenInUse || toTrash
                    // And a folder on the way may have become a link by now.
                    func stillSafe(_ url: URL) -> Bool {
                        if isSafeToDelete(url, home: overrideHome) { return true }
                        result.refused.append(url.path)
                        return false
                    }
                    if trashing, let folder = part.inside {
                        // Thousands of packages would bury everything else in
                        // the Trash, so they go in together.
                        let (moved, failed) = moveTogether(going.map(\.url).filter(stillSafe), from: folder, trash: trash)
                        result.trashed += going.filter { moved.contains($0.url) }.reduce(0) { $0 + $1.bytes }
                        result.removed += moved.count
                        result.failed += failed
                        continue
                    }
                    for (item, bytes) in going {
                        guard stillSafe(item) else { continue }
                        if target.id == "go-modules", item.lastPathComponent == "cache", !result.failed.isEmpty { continue }
                        // Go locks its folders, and a locked one cannot be moved or emptied.
                        let locked = ["go-modules", "trash"].contains(target.id) ? unlock(item) : []
                        do {
                            if trashing {
                                try trash(item)
                                result.trashed += bytes
                            } else {
                                try fm.removeItem(at: item)
                                result.freed += bytes
                                if target.id == "trash" { result.emptied += bytes }
                            }
                            result.removed += 1
                        } catch {
                            // Owned by another user, or just gone. Not worth
                            // failing the whole run over: report and carry on.
                            for (path, mode) in locked { fchmodat(AT_FDCWD, path, mode, AT_SYMLINK_NOFOLLOW) }
                            result.failed.append(item.lastPathComponent)
                        }
                    }
                }
            }
        }
        return result
    }
}
