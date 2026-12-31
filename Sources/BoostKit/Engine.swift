import AppKit
import ApplicationServices
import SwiftUI
import Combine
import Darwin

/// Free space by itself, for a screen that shows nothing else of the engine and
/// would otherwise be drawn again at every reading.
@MainActor
final class DiskSpaceWatch: ObservableObject {
    static let shared = DiskSpaceWatch()
    @Published fileprivate(set) var space: DiskRoom?
}

@MainActor
public final class Engine: ObservableObject {

    // Changed by every reading, so these speak up only while someone can see it.
    // Drawing the whole window for nobody cost more than the reading itself.
    var items: [Item] = [] {
        willSet { tell() }
        didSet { listed = nil }
    }
    var mem = MemStats() { willSet { tell() } }
    var selection: Set<String> = [] { willSet { tell() } }
    @Published var keepList: Set<String> = []       // user-protected, shared with boost.sh
    private var keepNames: [String: String] = [:]   // id -> display name, for the shell script
    /// Backed by UserDefaults by hand, not @AppStorage — see autoQuitOnClose below
    /// for why: @AppStorage inside an ObservableObject doesn't reliably publish,
    /// and visibleItems (which reads this) needs to recompute when it changes.
    @Published var showSystem: Bool = UserDefaults.standard.bool(forKey: "showSystem") {
        didSet {
            UserDefaults.standard.set(showSystem, forKey: "showSystem")
            listed = nil
            // Switching this on is the one moment its whole point is to see
            // the result. Left collapsed, turning it on reveals a single
            // header row with a count and nothing else — indistinguishable,
            // at a glance, from the toggle not doing anything at all.
            if showSystem { expanded.insert(Category.system.rawValue) }
        }
    }
    // System starts expanded too when the toggle was already on from a
    // previous launch — didSet on showSystem only fires on a change, not on
    // this initial load, so without this a returning "on" setting would
    // stay collapsed until toggled off and on again.
    @Published var expanded: Set<Int> = {
        var base: Set<Int> = [Category.app.rawValue, Category.agent.rawValue]
        if UserDefaults.standard.bool(forKey: "showSystem") { base.insert(Category.system.rawValue) }
        return base
    }()
    @Published var sortOption: SortOption =
        SortOption(rawValue: UserDefaults.standard.string(forKey: "sortOption") ?? "") ?? .size {
        didSet { UserDefaults.standard.set(sortOption.rawValue, forKey: "sortOption") }
    }
    @Published var sortAscending: Bool = UserDefaults.standard.bool(forKey: "sortAscending") {
        didSet { UserDefaults.standard.set(sortAscending, forKey: "sortAscending") }
    }
    @Published var search = "" { didSet { listed = nil } }
    @Published var lastReport: String?
    @Published var busy: String?
    @Published var confirmForce = false
    @Published var needsAccessibility = false
    /// Rolling window of readings, so the header can say which way things
    /// are going rather than only where they are.
    private(set) var history = MemoryHistory() { willSet { tell() } }
    private var growth = AppGrowth()
    /// What is slowing the Mac down right now. See `Diagnosis`.
    @Published private(set) var findings: [Diagnosis.Finding] = []
    /// Free space on the startup disk, read once a minute: asking is slow enough
    /// to be felt when a view does it on every redraw.
    private(set) var diskSpace: DiskRoom? {
        willSet { tell() }
        didSet { DiskSpaceWatch.shared.space = diskSpace }
    }
    private var lastDiskCheck = Date.distantPast
    private var streaks = BusyStreaks()
    /// The pressure Free Memory causes takes a moment to clear after it ends.
    private var settledAt = Date.distantPast
    /// A week of one-a-minute readings that survives quitting. Not @Published:
    /// it changes once a minute and the views already redraw every refresh.
    private(set) var longHistory = HistoryStore.load()
    private var lastHistorySave = Date()
    /// Processes Boost itself froze, recorded on disk so a crash cannot strand them.
    private var ownPaused: Set<pid_t> = []

    /// Backed by UserDefaults by hand rather than @AppStorage, because @AppStorage
    /// inside an ObservableObject doesn't publish changes, and the permission
    /// banner has to react the moment this flips.
    @Published var autoQuitOnClose: Bool = UserDefaults.standard.bool(forKey: "autoQuitOnClose") {
        didSet {
            UserDefaults.standard.set(autoQuitOnClose, forKey: "autoQuitOnClose")
            applyAutoQuit(requesting: true)
        }
    }

    /// ⌥⌘B from anywhere. Off by default: a global shortcut claims that
    /// combination for the whole machine, which is not something an app should
    /// help itself to on first launch.
    @Published var globalHotkey: Bool = UserDefaults.standard.bool(forKey: "globalHotkey") {
        didSet {
            UserDefaults.standard.set(globalHotkey, forKey: "globalHotkey")
            applyHotkey()
        }
    }

    /// Off by default: a number that is always there is one you stop seeing.
    /// Some people want it anyway, the way iStat Menus and Stats show theirs.
    @Published var menuBarAlways: Bool = UserDefaults.standard.bool(forKey: "menuBarAlways") {
        didSet { UserDefaults.standard.set(menuBarAlways, forKey: "menuBarAlways") }
    }

    @Published var menuBarProcessor = UserDefaults.standard.bool(forKey: "menuBarProcessor") {
        didSet { UserDefaults.standard.set(menuBarProcessor, forKey: "menuBarProcessor"); keepPace() }
    }
    @Published var menuBarHeat = UserDefaults.standard.bool(forKey: "menuBarHeat") {
        didSet { UserDefaults.standard.set(menuBarHeat, forKey: "menuBarHeat"); keepPace() }
    }

    @AppStorage("resumeOnQuit") var resumeOnQuit = true
    /// Off by default, deliberately. Purging asks for your admin password to
    /// run /usr/sbin/purge as root, and what it does is throw away macOS's
    /// disk cache — the same cache this app's own header tells you is
    /// available memory, not waste. Dropping it makes "free" go up and the
    /// machine slower, because everything it discarded has to come off disk
    /// again. It is occasionally useful before a benchmark. It is not a
    /// routine part of reclaiming memory, and an app should not ask for root
    /// on your behalf by default.
    @AppStorage("purgeOnBoost") var purgeOnBoost = false

    /// On by default. `warn` asks the kernel to reclaim idle pages; `critical`
    /// asks harder and gets more back. At that level macOS may also end idle
    /// background helpers by itself, which it does whenever memory runs out and
    /// restarts when needed. The run still stops the moment swap grows.
    @AppStorage("aggressiveReclaim") var aggressiveReclaim = true

    private var timer: Timer?
    private var isReading = false
    /// How many readings were taken over.
    private(set) var readings = 0
    private var ticks: CPUTicks?
    private var ticksAt = Date.distantPast
    /// Share of all cores in use, by everything on the Mac.
    private(set) var processor: Double?
    /// Temperatures, and how busy the graphics are.
    private(set) var chip = ChipReading()
    private var lastChip = Date.distantPast

    /// After every reading, seen or not. For the menu bar, which is always there.
    let didRead = PassthroughSubject<Void, Never>()
    private var watching = false
    /// Whether anything on screen shows these figures.
    private(set) var seen = true

    private func tell() { if seen { objectWillChange.send() } }

    static func canBeSeen(watching: Bool, windows: [(titled: Bool, uncovered: Bool)]) -> Bool {
        watching || windows.contains { $0.titled && $0.uncovered }
    }

    private func look() -> Bool {
        // No windows to ask about before the app is up, or in a test.
        guard let app = NSApp, app.isRunning else { return true }
        // The menu bar item is a window too, without a title bar.
        return Self.canBeSeen(watching: watching, windows: app.windows.map {
            ($0.styleMask.contains(.titled), $0.isVisible && $0.occlusionState.contains(.visible))
        })
    }
    /// Things the user has explicitly unticked. Without this, newly launched apps
    /// could never be auto-ticked without also re-ticking what you just cleared.
    private var unticked = Unticked()

    static let supportDir = Edition.supportFolder
    private static let keepURL = supportDir.appendingPathComponent("keep.txt")

    public static let shared = Engine()

    init() {
        loadKeepList()
        Lease.recoverStranded()
        // Safety net: never leave processes frozen because Boost went away.
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { Engine.shared.applicationWillTerminate() } }
        refresh()
        applyAutoQuit(requesting: false)   // restore the setting across launches
        applyHotkey()
        // Started at login, Boost is in the background from the first moment and
        // hears nothing about it.
        keepPace()
        // SwiftUI views only see the change, so the timer follows the app.
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                let engine = Engine.shared
                // Back in view: catch up at once.
                if !engine.seen, engine.look() { engine.refresh() }
            }
        }
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Engine.shared.keepPace() }
            }
        }
    }

    /// Fresh figures while the popover is open, whichever app is in front.
    func watchClosely(_ on: Bool) {
        watching = on
        if on {
            refresh()
            Task { await StrayEngine.shared.scan() }
        }
        keepPace()
    }

    /// Acts on a finding's suggestion.
    func apply(_ fix: Diagnosis.Fix) {
        switch fix {
        // Looked up again: the app may have been closed, or marked never close, since.
        case .quit(let id, _):
            if let item = Self.suggestible(items, keepList: keepList).first(where: { $0.id == id }) { quit(item) }
        case .pause(let id, _):
            if let item = Self.suggestible(items, keepList: keepList).first(where: { $0.id == id }) {
                pause(item); refresh()
            }
        case .freeMemory:       freeMemory()
        case .strays:           AppWindows.showMain(tab: .strays)
        case .disk:             AppWindows.showMain(tab: .disk)
        }
    }

    /// Apps the diagnosis may name and offer to act on.
    static func suggestible(_ items: [Item], keepList: Set<String>) -> [Item] {
        items.filter {
            $0.category != .system && !$0.isProtected && !$0.isPaused && !keepList.contains($0.baseID)
        }
    }

    /// Something was just removed, so free space is read again and not in a minute.
    func diskChanged() {
        lastDiskCheck = .distantPast
        diagnose()
    }

    private func diagnose() {
        if Date().timeIntervalSince(lastDiskCheck) > 60 {
            diskSpace = StartupVolume.space()
            lastDiskCheck = Date()
        }
        let mine = Self.suggestible(items, keepList: keepList)
        streaks.record(Dictionary(mine.map { ($0.id, $0.cpu) }, uniquingKeysWith: max))
        let strays = StrayEngine.shared
        let new = Diagnosis.findings(.init(
            mem: mem,
            apps: mine.map {
                .init(id: $0.id, name: $0.name, bytes: $0.rssBytes, cpu: $0.cpu,
                      busyReadings: streaks[$0.id], growth: growth.growth(of: $0.id) ?? 0)
            },
            strayCount: strays.items.count, strayBytes: strays.totalBytes,
            diskFree: diskSpace?.free ?? 0, diskTotal: diskSpace?.total ?? 0,
            thermal: ProcessInfo.processInfo.thermalState,
            cores: ProcessInfo.processInfo.activeProcessorCount))
        if new != findings { findings = new }
    }

    /// Every second while you're using it, two while its window can be seen, and ten
    /// otherwise, to stay off the CPU it is supposed to be saving.
    static func pace(watching: Bool, active: Bool, visible: Bool) -> TimeInterval {
        watching || active ? 1 : visible ? 2 : 10
    }

    /// Whichever pace fits now. Asked again at every reading.
    private func keepPace() {
        // Figures in the menu bar are always in sight.
        let wanted = min(Self.pace(watching: watching, active: NSApp?.isActive == true, visible: seen),
                         menuBarProcessor || menuBarHeat ? 4 : .infinity)
        if timer?.timeInterval != wanted { startTimer(every: wanted) }
    }

    private func startTimer(every interval: TimeInterval) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshQuietly() }
        }
    }

    // MARK: - State

    /// Turns the watcher on or off, prompting for Accessibility the first time
    /// you enable it (never on launch — an unprompted permission dialog at
    /// startup is hostile).
    func applyAutoQuit(requesting: Bool) {
        WindowWatcher.shared.keepList = { Engine.shared.keepList }
        WindowWatcher.shared.canQuitNow = { Engine.shared.busy == nil }
        if autoQuitOnClose, !WindowWatcher.hasPermission, requesting {
            WindowWatcher.requestPermission()
        }
        needsAccessibility = autoQuitOnClose && !WindowWatcher.hasPermission
        WindowWatcher.shared.isEnabled = autoQuitOnClose && WindowWatcher.hasPermission
    }

    /// Claims or releases ⌥⌘B. Pressing it brings Boost forward and closes what
    /// is ticked — the thing you wanted when you reached for a shortcut on a Mac
    /// that had stopped responding well.
    func applyHotkey() {
        guard globalHotkey else {
            Hotkey.shared.unregister()
            return
        }
        Hotkey.shared.register { [weak self] in
            guard let self else { return }
            AppWindows.showMain(tab: .memory)
            self.quitSelected(hidden: true)
        }
        // Registration is first-come. Failing silently would be indistinguishable
        // from a broken keyboard, so say which it is.
        if !Hotkey.shared.isRegistered {
            report("Could not claim ⌥⌘B. Another app already holds it.")
        }
    }

    public func refresh() {
        guard !RenderMode.sample else { return }
        take(SystemScan.buildItems())
    }

    /// The same reading with its slow part in the background, for figures that
    /// only tick on. On the main thread it dropped frames once a second.
    func refreshQuietly() {
        guard !RenderMode.sample, !isReading, !Scrolling.shared.holds() else { return }
        isReading = true
        let before = readings, running = NSWorkspace.shared.runningApplications
        Task {
            let found = await Task.detached(priority: .userInitiated) { SystemScan.buildItems(running: SystemScan.describe(running)) }.value
            isReading = false
            // Something was paused or closed meanwhile, and read after that.
            if readings == before { take(found) }
        }
    }

    private var oddReadings = 0
    private func take(_ found: [Item]) {
        readings += 1
        // The first figures are drawn even behind another window, so it never
        // comes up empty.
        seen = look() || processor == nil || chip == ChipReading()
        keepPace()
        defer { didRead.send() }
        if let now = CPUTicks.now() {
            // Over a few milliseconds the share is chance, so a refresh right
            // after another one keeps the last figure.
            let early = ticks != nil && Date().timeIntervalSince(ticksAt) < 0.4
            if !early, let before = ticks, let share = CPUTicks.share(from: before, to: now) { processor = share }
            // It takes two readings to know, so the second follows at once.
            if ticks == nil { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.refresh() } }
            if !early { (ticks, ticksAt) = (now, Date()) }
        }
        if seen || menuBarHeat, Date().timeIntervalSince(lastChip) > 0.9 {
            lastChip = Date()
            Task {
                let new = await Sensors.shared.read()
                if new != chip { chip = new; tell() }
            }
        }
        var reading = SystemScan.memory()
        // Free Memory works by making the kernel report pressure for a few
        // seconds. That is ours, not the Mac's, so the last verdict stands.
        if busy != nil || Date() < settledAt { reading.kernelLevel = mem.kernelLevel }
        mem = reading
        // One reading can go wrong. Three in a row are a fault.
        oddReadings = reading.odd == nil ? 0 : oddReadings + 1
        if oddReadings == 3, let odd = reading.odd { Problems.odd(odd) }
        // For the same reason none of it goes into the history.
        let own = busy != nil || Date() < settledAt
        if !own {
            history.record(MemorySample(at: Date(), used: mem.used, cached: mem.cached,
                                        swap: mem.swapUsed, pressure: mem.pressure))
        }
        if !own, longHistory.record(at: Date(), pressure: mem.pressure, swapBytes: mem.swapUsed),
           Date().timeIntervalSince(lastHistorySave) > 300 {
            HistoryStore.save(longHistory)
            lastHistorySave = Date()
        }
        updateDockBadge()
        if autoQuitOnClose {                       // you may grant access while we run
            let granted = WindowWatcher.hasPermission
            if needsAccessibility == granted { applyAutoQuit(requesting: false) }
        }
        items = found
        growth.record(items.map { (id: $0.id, bytes: $0.rssBytes) })
        if busy == nil { diagnose() }
        Rules.shared.evaluate(swapBytes: mem.swapUsed,
                              pause: { [weak self] in self?.pauseSelected(hidden: true) })
        let biggest = items.filter { $0.category != .system && !$0.isProtected }
            .max { $0.rssBytes < $1.rssBytes }
        Rules.shared.evaluateSustained(tight: mem.level != .easy,
                                       culprit: biggest.map { ($0.name, $0.rssBytes) })
        AutoPause.shared.tick(items: items, engine: self)
        let live = Set(items.map(\.id))
        selection.formIntersection(live)           // forget things that have exited
        // Tick anything new that qualifies, unless you deliberately unticked it.
        for item in defaultSelectable where !unticked.contains(item) {
            selection.insert(item.id)
        }
    }

    /// Puts memory pressure on the Dock icon — the one place it's visible
    /// without opening the app or hunting for the menu bar item at all.
    /// Same restraint as the menu bar readout: silent while things are
    /// fine, because a badge that's always there stops meaning anything.
    private func updateDockBadge() {
        NSApplication.shared.dockTile.badgeLabel =
            mem.level == .easy ? nil : "\(percent(mem.pressure))%"
    }

    /// What Boost targets unless you say otherwise: your software, not Apple's.
    var defaultSelectable: [Item] {
        items.filter { item in
            switch item.category {
            case .app:    break                     // anything with a window
            case .agent:  if item.isAppleSoftware { return false }
            case .widget: return false              // cheap, and macOS respawns them
            case .system: return false
            }
            return !item.isProtected && !keepList.contains(item.baseID)
        }
    }

    /// Asked for a dozen times in every redraw, so worked out once.
    private var listed: [Item]?
    var visibleItems: [Item] {
        if let listed { return listed }
        let found = items.filter { item in
            if item.category == .system && !showSystem { return false }
            if item.isProtected && !showSystem { return false }
            if search.isEmpty { return true }
            return item.name.localizedCaseInsensitiveContains(search)
        }
        listed = found
        return found
    }

    func items(in category: Category) -> [Item] {
        let rows = visibleItems.filter { $0.category == category }
        let ascending = sortAscending
        switch sortOption {
        case .size:
            return rows.sorted { ascending ? $0.rssBytes < $1.rssBytes : $0.rssBytes > $1.rssBytes }
        case .name:
            return rows.sorted {
                let order = $0.name.localizedCaseInsensitiveCompare($1.name)
                return ascending ? order == .orderedAscending : order == .orderedDescending
            }
        case .cpu:
            return rows.sorted { ascending ? $0.cpu < $1.cpu : $0.cpu > $1.cpu }
        }
    }

    /// Bytes this app's floor has risen by, when that is worth saying.
    func growthOf(_ item: Item) -> UInt64? { growth.growth(of: item.id) }

    /// Quitting wakes what Boost paused, so a restart waits for that as well.
    var isWorking: Bool { busy != nil || ownPaused.contains { kill($0, 0) == 0 } }
    var pausedItems: [Item] { items.filter(\.isPaused) }
    /// `hidden`: also what a search leaves out, for a shortcut or a rule that
    /// acts on everything ticked and not on what the list shows at the moment.
    func selectedItems(hidden: Bool) -> [Item] { hidden ? tickedItems : selectedItems }
    private var tickedItems: [Item] {
        items.filter { ($0.category != .system || showSystem) && selection.contains($0.id) && !$0.isProtected && !keepList.contains($0.baseID) }
    }
    var selectedItems: [Item] {
        visibleItems.filter { selection.contains($0.id) && !$0.isProtected && !keepList.contains($0.baseID) }
    }
    var selectedBytes: UInt64 { selectedItems.reduce(0) { $0 + $1.rssBytes } }

    /// A match in a closed group must not stay hidden.
    func isExpanded(_ c: Category) -> Bool { !search.isEmpty || expanded.contains(c.rawValue) }
    func toggleExpanded(_ c: Category) {
        if expanded.contains(c.rawValue) { expanded.remove(c.rawValue) } else { expanded.insert(c.rawValue) }
    }

    func isSelected(_ item: Item) -> Bool { selection.contains(item.id) }
    func toggle(_ item: Item) {
        if selection.contains(item.id) {
            selection.remove(item.id); unticked.add(item)
        } else {
            selection.insert(item.id); unticked.remove(item, among: items)
        }
    }
    func setSelection(_ on: Bool, for category: Category) {
        for item in items(in: category) where !item.isProtected && !keepList.contains(item.baseID) {
            if on { selection.insert(item.id); unticked.remove(item, among: items) }
            else { selection.remove(item.id); unticked.add(item) }
        }
    }

    // MARK: - Keep list (shared with the shell script)

    func isKept(_ item: Item) -> Bool { keepList.contains(item.baseID) }
    func toggleKeep(_ item: Item) {
        if keepList.contains(item.baseID) {
            keepList.remove(item.baseID); keepNames[item.baseID] = nil
        } else {
            keepList.insert(item.baseID); keepNames[item.baseID] = item.name
            selection.remove(item.id); unticked.add(item)
        }
        saveKeepList()
    }

    /// Line format is "<bundle id>\t<display name>": Boost.app matches on the id,
    /// boost.sh matches on the name. One file, both readers.
    private func loadKeepList() {
        guard let text = try? String(contentsOf: Self.keepURL, encoding: .utf8) else { return }
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            let cols = line.split(separator: "\t", maxSplits: 1).map(String.init)
            keepList.insert(cols[0])
            if cols.count > 1 { keepNames[cols[0]] = cols[1] }
        }
    }

    private func saveKeepList() {
        try? FileManager.default.createDirectory(at: Self.supportDir, withIntermediateDirectories: true)
        let rows = keepList.sorted().map { id -> String in
            "\(id)\t\(keepNames[id] ?? (id as NSString).lastPathComponent)"
        }
        let body = (["# Boost keep list — never close these.",
                     "# <bundle id><TAB><name>.  Boost.app reads column 1, boost.sh reads column 2.",
                     ""] + rows).joined(separator: "\n") + "\n"
        try? body.write(to: Self.keepURL, atomically: true, encoding: .utf8)
    }

    // MARK: - Actions

    /// SIGSTOP freezes a process at zero CPU without destroying its state.
    /// Parent first, so it cannot spawn a child that escapes the freeze.
    func pause(_ item: Item) {
        guard !item.isProtected else { return }
        // Boost can be a descendant of the app being paused, for example when
        // it was started from that app's terminal. Stopping itself would leave
        // nothing running to wake anything.
        let targets = item.pids.filter { $0 != getpid() }
        for pid in targets { kill(pid, SIGSTOP) }
        ownPaused.formUnion(targets)
        Lease.write(ownPaused)
        Lease.armWatchdog()
    }

    /// Children first, then parent — the reverse of pausing.
    func resume(_ item: Item) {
        for pid in item.pids.reversed() { kill(pid, SIGCONT) }
        ownPaused.subtract(item.pids)
        Lease.write(ownPaused)
    }

    func quit(_ item: Item, force: Bool = false) {
        guard !item.isProtected else { return }
        // A paused process cannot process a quit request — wake it first.
        if item.isPaused { resume(item) }

        sendQuit(item, force: force)

        // Some apps (Spotify, YT Music) accept a polite quit — the music
        // stops — and then just never actually exit. Every call site goes
        // through here, so this is the one place that can follow up.
        guard !force else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            self.refresh()
            guard let stillHere = Self.stillRunning(item, among: self.items) else { return }
            // Only escalate against an app showing nothing. An app still
            // holding a window after a quit request is asking you something —
            // "Save changes before closing?" is itself a window — and killing
            // it there destroys exactly the work the prompt existed to save.
            // An app that is genuinely just refusing to leave has none.
            guard self.hasNothingOnScreen(stillHere) else { return }
            self.sendQuit(stillHere, force: true)
        }
    }

    /// The same copy of the app, still there. Another copy with the same bundle
    /// id was never asked to quit, and may hold unsaved work.
    nonisolated static func stillRunning(_ item: Item, among items: [Item]) -> Item? {
        guard let pid = item.runningAppPID else { return nil }
        return items.first { $0.baseID == item.baseID && $0.runningAppPID == pid }
    }

    /// True when the app has nothing on screen — no window that is actually
    /// showing. A "Save changes?" sheet is a visible window and stops us; a
    /// merely minimised window is not asking anything and does not.
    ///
    /// Unreadable (no Accessibility permission, or a process we can't inspect)
    /// counts as "something is showing", so we never force on a guess.
    private func hasNothingOnScreen(_ item: Item) -> Bool {
        guard let pid = item.runningAppPID else { return false }
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(
            AXUIElementCreateApplication(pid), kAXWindowsAttribute as CFString, &value)
        guard err == .success, let windows = value as? [AXUIElement] else { return false }
        let showing = windows.contains { w in
            var mini: CFTypeRef?
            AXUIElementCopyAttributeValue(w, kAXMinimizedAttribute as CFString, &mini)
            return (mini as? Bool) != true      // a visible (non-minimised) window
        }
        // The list leaves out windows on other desktops and in full screen.
        return !showing && !WindowPlaces.hasWindow(pid)
    }

    private func sendQuit(_ item: Item, force: Bool) {
        if let pid = item.runningAppPID,
           let app = NSRunningApplication(processIdentifier: pid) {
            if force { app.forceTerminate() } else { app.terminate() }
        } else {
            for pid in item.pids { kill(pid, force ? SIGKILL : SIGTERM) }
        }
    }

    func pauseSelected(hidden: Bool = false) {
        let targets = selectedItems(hidden: hidden).filter { !$0.isPaused }
        for item in targets { pause(item) }
        report("Paused \(targets.count) \(targets.count == 1 ? "item" : "items"): zero CPU, state kept. Resume any time.")
        refresh()
    }

    /// Sweeps the whole system for suspended processes, not just ones we paused —
    /// so nothing can get stranded frozen if Boost was quit or crashed.
    public func resumeEverything() {
        let procs = SystemScan.sampleProcesses()
        var woken = 0
        for (pid, s) in procs where s.stopped {
            if kill(pid, SIGCONT) == 0 { woken += 1 }
        }
        ownPaused.removeAll()
        Lease.write([])
        report(woken == 0 ? "Nothing was paused." : "Resumed \(woken) \(woken == 1 ? "process" : "processes").")
        refresh()
    }

    func quitSelected(force: Bool = false, hidden: Bool = false) {
        // Guarded here, not just at each button: Free Memory and Close both
        // take a before/after memory reading around their own work, and
        // running one mid-way through the other skews both readings. The
        // footer and menu bar buttons already disable themselves on `busy`,
        // but the global hotkey calls straight into this function and
        // bypasses that — so the real guard has to live here.
        guard busy == nil else { return }
        let targets = selectedItems(hidden: hidden)
        guard !targets.isEmpty else { return }
        let before = SystemScan.memory()
        for item in targets { quit(item, force: force) }

        busy = "Closing \(targets.count)…"
        Task {
            // quit(_:) itself follows up on anything that ignores a polite
            // request (Spotify, YT Music) with a forced one ~2.5s in — so
            // this just needs to wait past that before judging who's left.
            try? await Task.sleep(nanoseconds: force ? 2_500_000_000 : 4_500_000_000)

            var purgeNote = ""
            if purgeOnBoost { purgeNote = await Self.purgeCaches() }
            await MainActor.run {
                self.busy = nil
                self.refresh()
                let fresh = self.items
                let after = self.mem
                let freed = Int64(after.free &+ after.cached) - Int64(before.free &+ before.cached)
                // By process: a row's id changes when another copy ends.
                let survivors = fresh.filter { now in targets.contains { $0.baseID == now.baseID && $0.pids.first == now.pids.first } }
                var msg = "Closed \(targets.count - survivors.count) of \(targets.count)."
                if freed > 0 { msg += " Reclaimed \(fmtBytes(UInt64(freed)))." }
                if !survivors.isEmpty {
                    msg += " Still open (probably asking to save): "
                        + survivors.map(\.name).joined(separator: ", ") + "."
                }
                if !purgeNote.isEmpty { msg += " " + purgeNote }
                self.report(msg)
            }
        }
    }

    /// Gives memory back without closing anything.
    ///
    /// Two different mechanisms, and the order matters. The first is the one
    /// that actually returns memory apps are holding: see `Reclaim`. The second
    /// is `purge`, which only drops the disk cache — a figure that moves by
    /// gigabytes while handing back memory that was already available, and
    /// costs a slower Mac until it is read back. It needs your admin password
    /// and stays opt-in, off by default.
    func freeMemory() {
        guard busy == nil else { return }
        busy = "Freeing…"
        let alsoPurge = purgeOnBoost
        let level = aggressiveReclaim ? "critical" : "warn"
        // A second pass only when running the more aggressive level: that's
        // the one case where a single ask plausibly leaves enough behind
        // for an immediate follow-up to still find something real, rather
        // than mostly just re-measuring the same machine noise.
        let maxPasses = aggressiveReclaim ? 2 : 1

        Task {
            let outcome = await Task.detached(priority: .userInitiated) {
                Reclaim.runSeries(maxPasses: maxPasses, launch: { Reclaim.defaultLaunch(level: level) })
            }.value

            var purgeNote = ""
            if alsoPurge { purgeNote = await Self.purgeCaches() }

            await MainActor.run {
                self.busy = nil
                self.settledAt = Date().addingTimeInterval(5)
                self.refresh()
                self.report(Self.describe(outcome, purgeNote: purgeNote))
            }
        }
    }

    /// Says what happened, including when the answer is that nothing did.
    /// Inventing a figure here is what the rest of this category does.
    static func describe(_ outcome: Reclaim.Outcome, purgeNote: String = "") -> String {
        var text: String

        if outcome.refused {
            text = "Not enough spare memory to do this safely. Freeing works by "
                 + "briefly asking for memory, and there is none to ask for. "
                 + "Close or pause something first."
        } else if outcome.freed >= 100 * 1_048_576 {
            text = "Freed \(fmtBytes(UInt64(outcome.freed)))."
            if outcome.stoppedOnSwap {
                text += " Stopped early: your Mac started paging to disk, which "
                      + "costs more than it returns."
            }
        } else if outcome.stoppedOnSwap {
            text = "Stopped: your Mac started paging to disk straight away. "
                 + "There was nothing idle left to reclaim."
        } else {
            text = "Nothing to free. Your Mac was not holding anything back."
        }

        if !purgeNote.isEmpty { text += " " + purgeNote }
        return text
    }

    /// `purge` needs root, so this raises the standard macOS authentication sheet.
    nonisolated static func purgeCaches() async -> String {
        await withCheckedContinuation { cont in
            DispatchQueue.global().async {
                let script = "do shell script \"/usr/sbin/purge\" with administrator privileges"
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                p.arguments = ["-e", script]
                p.standardOutput = FileHandle.nullDevice
                p.standardError = FileHandle.nullDevice
                do {
                    try p.run(); p.waitUntilExit()
                    cont.resume(returning: p.terminationStatus == 0 ? "Disk cache purged." : "Cache purge skipped.")
                } catch {
                    cont.resume(returning: "Cache purge unavailable.")
                }
            }
        }
    }

    private func report(_ s: String) {
        lastReport = s
        Task {
            try? await Task.sleep(nanoseconds: 9_000_000_000)
            await MainActor.run { if self.lastReport == s { self.lastReport = nil } }
        }
    }

    func applicationWillTerminate() {
        HistoryStore.save(longHistory)
        // Leaving things paused was the user's choice, so the crash watchdog
        // must not undo it: an empty lease tells it there is nothing to wake.
        guard resumeOnQuit else { Lease.write([]); return }
        // Only what Boost froze. A job you stopped with Ctrl-Z, or one another
        // tool stopped, is not ours to wake. The stopped check guards against
        // a pid that has since been reused.
        let procs = SystemScan.sampleProcesses()
        for (pid, s) in procs where s.stopped && ownPaused.contains(pid) { kill(pid, SIGCONT) }
        ownPaused.removeAll()
        Lease.write([])
    }
}

#if DEBUG
extension Engine {
    func sample(mem: MemStats, items: [Item], processor: Double, chip: ChipReading, history: LongHistory,
                findings: [Diagnosis.Finding], disk: DiskRoom) {
        self.mem = mem
        self.items = items
        self.processor = processor
        self.chip = chip
        longHistory = history
        self.findings = findings
        diskSpace = disk
        selection = Set(items.filter { $0.category == .app }.map(\.id))
    }
}
#endif

/// What you unticked. A row's id gains or loses its process number when a
/// second copy of the program starts or ends, so both forms are remembered:
/// by id alone, an unticked row ticked itself again.
struct Unticked {
    private var names: Set<String> = []

    private static func own(_ item: Item) -> String { "\(item.baseID)#\(item.pids.first ?? 0)" }

    func contains(_ item: Item) -> Bool { names.contains(item.id) || names.contains(Self.own(item)) || names.contains(item.baseID) }

    mutating func add(_ item: Item) { names.formUnion([item.id, Self.own(item)]) }

    mutating func remove(_ item: Item, among items: [Item]) {
        // Unticked while it was the only copy: the other copies stay as they are.
        if names.contains(item.baseID) { names.formUnion(items.filter { $0.baseID == item.baseID }.map(Self.own)) }
        names.subtract([item.id, Self.own(item), item.baseID])
    }
}
