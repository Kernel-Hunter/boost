#if DEBUG
import SwiftUI

/// The real screens with invented figures: `boost --snapshot <directory> --sample`.
///
/// Pictures for the README and the video are made this way, so they show the
/// app as it is without listing the apps and files of whoever takes them.
@MainActor
enum Sample {
    private static let gb = 1_073_741_824.0
    private static func ram(_ g: Double) -> UInt64 { UInt64(g * gb) }
    private static func size(_ g: Double) -> UInt64 { UInt64(g * 1_000_000_000) }
    private static func ago(_ days: Double) -> Date { Date().addingTimeInterval(-days * 86_400) }
    private static let home = URL(fileURLWithPath: "/Users/you")

    private static func path(_ name: String) -> String? {
        ["/System/Volumes/Preboot/Cryptexes/App/System/Applications/\(name).app", "/System/Applications/\(name).app",
         "/System/Applications/Utilities/\(name).app", "/Applications/\(name).app"].first { FileManager.default.fileExists(atPath: $0) }
    }

    private static func item(_ name: String, _ g: Double, cpu: Double, processes: Int, category: Category = .app) -> Item {
        let pid = pid_t(90_000 + abs(name.utf8.reduce(0) { $0 * 7 + Int($1) }) % 9_000)
        return Item(baseID: "sample.\(name)", id: "sample.\(name)", name: name, category: category, isAppleSoftware: false,
                    pids: (0..<processes).map { pid + pid_t($0) }, rssBytes: ram(g), rssKnown: true, cpu: cpu, isPaused: false,
                    bundlePath: path(name), runningAppPID: nil)
    }

    /// A working day: quiet at night, building up through the afternoon.
    private static func day(peak: Double) -> LongHistory {
        var history = LongHistory()
        let now = Date()
        for minute in stride(from: 24 * 60, through: 0, by: -1) {
            let at = now.addingTimeInterval(-Double(minute) * 60), x = 1 - Double(minute) / 1440
            let wave = 0.05 * sin(x * 23) + 0.03 * sin(x * 61) + 0.012 * sin(x * 190)
            let body = 0.42 + (peak - 0.46) * pow(max(0, sin(x * .pi * 0.92 - 0.35)), 1.4)
            _ = history.record(at: at, pressure: min(0.97, max(0.2, body + wave)), swapBytes: 0)
        }
        return history
    }

    enum State { case busy, freed, calm }

    /// `freed` is the busy Mac a moment later, with about what a run really
    /// gives back. The pictures must not promise more than the app does.
    static func memory(_ state: State) {
        let busy = state != .calm, freed = state == .freed
        var mem = MemStats()
        mem.total = ram(16)
        mem.wired = ram(2.3)
        mem.compressed = ram(freed ? 3.5 : busy ? 3.9 : 2.0)
        mem.used = ram(freed ? 12.3 : busy ? 13.4 : 9.6)
        mem.cached = ram(freed ? 1.5 : busy ? 1.6 : 3.4)
        mem.free = ram(freed ? 1.5 : busy ? 0.3 : 2.2)
        mem.swapUsed = busy ? ram(1.2) : 0
        mem.kernelLevel = busy && !freed ? 2 : 1
        var items = [
            item("Safari", freed ? 2.9 : busy ? 3.4 : 2.1, cpu: 6, processes: 24), item("Xcode", freed ? 2.3 : busy ? 2.6 : 2.0, cpu: 11, processes: 9),
            item("Photos", freed ? 1.0 : busy ? 1.3 : 0.62, cpu: 0.4, processes: 4), item("Music", 0.48, cpu: 1.8, processes: 3),
            item("Mail", 0.41, cpu: 0.3, processes: 5), item("Notes", 0.22, cpu: 0.1, processes: 2),
        ]
        items.append(item("Calendar", 0.14, cpu: 0.1, processes: 1))
        var chip = ChipReading(cpuHeat: busy ? 71 : 48, gpuHeat: busy ? 62 : 44, gpuShare: busy ? 0.38 : 0.09)
        chip.batteryHeat = 29
        let finding = Diagnosis.Finding(id: "sample", symbol: "memorychip", title: "Safari holds a quarter of your memory",
                                        detail: "3.40 GB in 24 processes. Pausing it frees the processor and keeps your tabs.",
                                        fix: nil, serious: busy)
        Engine.shared.sample(mem: mem, items: items, processor: busy ? 0.46 : 0.12, chip: chip, history: day(peak: busy ? 0.86 : 0.8),
                             findings: busy && !freed ? [finding] : [], disk: DiskRoom(free: size(312), total: size(994), clearable: size(18)))
        Engine.shared.lastReport = nil
    }

    static func disk() {
        let sizes: [(String, Double)] = [("xcode-derived", 18.4), ("homebrew", 3.1), ("js", 6.7), ("simulator-caches", 4.2), ("python", 2.4),
                                         ("rust", 1.9), ("app-caches", 5.3), ("test-browsers", 1.6), ("logs", 0.35), ("trash", 2.8),
                                         ("go-modules", 7.2), ("inside-apps", 1.4), ("aerials", 1.1), ("hooks", 0.52), ("modules", 0.45)]
        let known = Dictionary(DiskScan.targets(home: home).map { ($0.id, $0) }) { a, _ in a }
        DiskEngine.shared.sample(sizes.compactMap { id, g in
            guard var target = known[id] else { return nil }
            target.bytes = size(g)
            return target
        }.sorted { $0.bytes > $1.bytes })

        let projects: [(String, ProjectKind, String, Double, Int)] = [
            ("shop-frontend", .node, "node_modules", 1.8, 64), ("renderer", .cargo, "target", 6.2, 91), ("portfolio-2024", .next, ".next", 0.74, 210),
            ("weather-app", .swiftPM, ".build", 1.3, 45), ("notes-api", .python, ".venv", 0.92, 120), ("mobile", .cocoaPods, "Pods", 1.1, 77),
        ]
        ProjectEngine.shared.sample(projects.map { name, kind, folder, g, days in
            ProjectItem(url: home.appending(path: "Developer/\(name)/\(folder)"), kind: kind, bytes: size(g), sizeCapped: false, lastActive: ago(Double(days)), idleDays: days)
        }.sorted { $0.bytes > $1.bytes })

        let files: [(String, Double, Double)] = [
            ("Movies/Holiday 4K.mov", 14.6, 210), ("Downloads/ubuntu-26.04-desktop.iso", 6.1, 95), ("Downloads/dataset.zip", 4.4, 58),
            ("Movies/Screen recording.mov", 2.9, 130), ("Documents/Design archive.zip", 2.2, 300), ("Music/Session backup.aif", 1.2, 160),
        ]
        DiskChoice.shared.sample([
            OtherDisk(id: "sample-1", name: "Photos", url: URL(fileURLWithPath: "/Volumes/Photos"), room: DiskRoom(free: size(612), total: size(2000))),
            OtherDisk(id: "sample-2", name: "Archive", url: URL(fileURLWithPath: "/Volumes/Archive"), room: DiskRoom(free: size(188), total: size(1000))),
        ])
        LargeFileEngine.shared.sample(files.map { name, g, days in
            LargeFileItem(url: home.appending(path: name), bytes: size(g), lastAccessed: ago(days), lastModified: ago(days + 4))
        })

        let models: [(String, ModelSource, Double, Double)] = [
            ("llama3.3:70b", .ollama, 42.5, 38), ("qwen3:14b", .ollama, 9.3, 12), ("gemma3:12b", .ollama, 8.1, 51),
            ("mlx-community/Mistral-7B", .huggingFace, 4.1, 74), ("openai/whisper-large-v3", .huggingFace, 3.1, 22), ("nomic-embed-text", .ollama, 0.27, 5),
        ]
        ModelEngine.shared.sample(models.map { name, source, g, days in
            let root = home.appending(path: source == .ollama ? ".ollama/models" : ".cache/huggingface/hub")
            return ModelItem(source: source, kind: .model, name: name, url: root.appending(path: name), root: root, bytes: size(g), totalBytes: size(g),
                             sizeCapped: false, manifestBytes: 0, blobs: [ModelBlob(digest: name, bytes: size(g), owners: [root.appending(path: name).path])], lastModified: ago(days))
        })

        let apps: [(String, Double, Double)] = [
            ("Xcode", 12.4, 0.1), ("Docker", 2.3, 6), ("Keynote", 0.71, 40), ("Numbers", 0.58, 85), ("Pages", 0.62, 20), ("Visual Studio Code", 0.66, 0.3),
            ("Safari", 0.21, 0.05), ("Photos", 0.32, 1), ("Music", 0.29, 0.4), ("Chess", 0.012, 400), ("Freeform", 0.18, 33), ("Podcasts", 0.14, 9),
        ]
        UninstallEngine.shared.sample(apps.compactMap { name, g, days in
            path(name).map { InstalledApp(url: URL(fileURLWithPath: $0), name: name, matchNames: [name], bundleID: nil, version: nil, lastUsed: ago(days), bytes: size(g)) }
        }.sorted { $0.name < $1.name })

        CleanHistory.shared.sample([
            .init(date: ago(0.2), what: "3 caches", bytes: size(8.6), trashed: false), .init(date: ago(3), what: "2 projects", bytes: size(4.1), trashed: true),
            .init(date: ago(9), what: "Homebrew downloads", bytes: size(2.7), trashed: false),
        ])
    }

    static func strays() {
        let list: [(StrayKind, String, String, String, Double, Double)] = [
            (.devServer, "vite", "node node_modules/.bin/vite --port 5173", "~/Developer/shop-frontend", 0.61, 3.2),
            (.mcpServer, "filesystem MCP server", "node mcp-server-filesystem", "~/Developer/notes-api", 0.18, 9),
            (.devServer, "uvicorn", "python -m uvicorn main:app --reload", "~/Developer/notes-api", 0.24, 26),
        ]
        StrayEngine.shared.sample(list.enumerated().map { i, s in
            let pid = pid_t(95_000 + i)
            return Stray(id: pid, startSec: 0, kind: s.0, name: s.1, command: s.2, folder: s.3, started: Date().addingTimeInterval(-s.5 * 3600),
                         members: [.init(pid: pid, startSec: 0)], bytes: ram(s.4))
        })
    }

    static func write(to directory: URL) {
        RenderMode.sample = true
        // The same look every time, whatever this Mac is set to.
        let mine = (Look.shared.theme, Look.shared.accent, Look.shared.finish, Look.shared.detail)
        defer { (Look.shared.theme, Look.shared.accent, Look.shared.finish, Look.shared.detail) = mine }
        Look.shared.detail = CommandLine.arguments.contains("--simple") ? .simple : .full
        Look.shared.finish = CommandLine.arguments.contains("--matte") ? .matte : .glass
        Look.shared.choose(.silk)
        UserDefaults.standard.set(true, forKey: "askedAboutLook")
        defer { try? FileManager.default.removeItem(at: Edition.supportFolder) }
        disk()
        strays()
        AddOns.invent()
        let window = CGSize(width: 1180, height: 800)
        func shot(_ name: String, _ scheme: ColorScheme = .dark, settle: TimeInterval = 1) {
            Snapshot.write(ContentView(), size: window, name: name, scheme: scheme, settle: settle, to: directory)
        }
        func panel(_ name: String) { Snapshot.write(MenuBarContent(), size: nil, name: name, scheme: .dark, settle: 0.8, to: directory) }

        // `--add-ons-only` leaves out Boost's own screens.
        if !AddOns.all.isEmpty { addOns(to: directory, window) }
        if CommandLine.arguments.contains("--add-ons-only") { return }

        TabSelection.shared.addOn = nil
        DiskSectionSelection.shared.addOn = nil
        TabSelection.shared.tab = .memory
        memory(.busy)
        shot("memory-busy", settle: 2)
        panel("popover-busy")
        memory(.freed)
        Engine.shared.lastReport = "Freed 1.10 GB"
        shot("memory-freed")
        panel("popover-freed")
        memory(.calm)
        shot("memory")
        shot("memory-light", .light)
        panel("popover")

        let was = (Look.shared.theme, Look.shared.accent)
        for theme in Theme.allCases {
            Look.shared.choose(theme)
            shot("theme-\(theme.rawValue)")
        }
        (Look.shared.theme, Look.shared.accent) = was

        TabSelection.shared.tab = .strays
        shot("strays")
        TabSelection.shared.tab = .disk
        for section in DiskSection.allCases {
            DiskSectionSelection.shared.section = section
            shot("disk-\(section.rawValue)")
        }
        DiskSectionSelection.shared.section = .caches
        DiskEngine.shared.selection = DiskScan.safeIDs(DiskEngine.shared.targets)
        shot("disk-caches-chosen")
        // Not on show anywhere, only to look at.
        guard CommandLine.arguments.contains("--updates") else { return }
        TabSelection.shared.tab = .memory
        for (name, notice) in [("update-downloading", UpdateNotice.downloading("1.9")), ("update-ready", .ready("1.9")), ("update-done", .updated("1.9"))] {
            Updates.shared.sample(notice)
            shot(name)
            shot("\(name)-light", .light)
        }
        for height in [760, 640] as [CGFloat] {
            Updates.shared.sample(.ready("1.9"))
            Snapshot.write(ContentView(), size: CGSize(width: 1000, height: height), name: "update-\(Int(height))", scheme: .dark, settle: 1, to: directory)
            Updates.shared.sample(nil)
            Snapshot.write(ContentView(), size: CGSize(width: 1000, height: height), name: "update-none-\(Int(height))", scheme: .dark, settle: 1, to: directory)
        }
        Updates.shared.sample(.ready("1.9"))
        panel("update-panel")
        Updates.shared.sample(nil)
    }

    /// The screens of another build: in dark, in light, and once in a taller
    /// window that shows what is further down the page.
    private static func addOns(to directory: URL, _ window: CGSize) {
        memory(.calm)
        // `--only live,battery,settings,panel` draws a part.
        let args = CommandLine.arguments
        let only = args.firstIndex(of: "--only").flatMap { args.indices.contains($0 + 1) ? Set(args[$0 + 1].split(separator: ",").map(String.init)) : nil }
        func wanted(_ id: String) -> Bool { only?.contains(id) ?? true }
        for addOn in AddOns.at(.sidebar) + AddOns.at(.disk) where !addOn.locked && wanted(addOn.id) {
            if addOn.place == .disk {
                TabSelection.shared.tab = .disk
                DiskSectionSelection.shared.addOn = addOn.id
            } else {
                TabSelection.shared.addOn = addOn.id
            }
            for (name, scheme, size) in [("dark", ColorScheme.dark, window), ("light", .light, window), ("tall", .dark, CGSize(width: window.width, height: 1500))] {
                Snapshot.write(ContentView(), size: size, name: "\(addOn.id)-\(name)", scheme: scheme, settle: 1.6, to: directory)
            }
        }
        for view in AddOns.moreViews where wanted(view.id) {
            view.before()
            TabSelection.shared.addOn = view.id
            Snapshot.write(ContentView(), size: window, name: view.name, scheme: .dark, settle: 3, to: directory)
        }
        for page in AddOns.settings where wanted("settings") {
            Snapshot.write(BoostSettingsView(selection: SettingsSelection(page.id)), size: CGSize(width: 980, height: 640),
                           name: "settings-\(page.id)", scheme: .dark, settle: 0.6, to: directory)
        }
        for page in MenuPanel.all where wanted("panel") {
            MenuPanel.shared.page = page.id
            Snapshot.write(MenuBarContent(), size: nil, name: "panel-\(page.id)", scheme: .dark, settle: 0.8, to: directory)
        }
        MenuPanel.shared.page = "memory"
    }
}
#endif
