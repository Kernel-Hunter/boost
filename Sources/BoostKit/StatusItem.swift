import AppKit
import SwiftUI
import Combine

/// The menu bar item and the popover under it.
///
/// AppKit rather than `MenuBarExtra`. That scene was rebuilt on every memory
/// reading, which made the popover stutter and dropped clicks that landed
/// during a rebuild. Here the item changes only when what it shows changes, and
/// the popover's views exist only while it is open.
@MainActor
public final class StatusItemController: NSObject, NSPopoverDelegate {
    public static let shared = StatusItemController()

    /// Everything the item shows. Equal faces mean nothing to redraw.
    struct Face: Equatable {
        /// Shown as the star, and as this symbol should its picture be missing.
        static let usual = "memorychip"
        var symbol: String
        var text: String
        var alarming: Bool
        var label: String

        @MainActor init(mem: MemStats, paused: Int, always: Bool, processor: Double? = nil, heat: Double? = nil) {
            let percent = BoostKit.percent(mem.pressure)
            symbol = paused == 0 ? Face.usual : "pause.circle.fill"
            // A number that is always there is one you stop seeing, so it shows
            // only when it matters, unless you asked for it.
            text = always || mem.level != .easy || paused > 0 ? "\(percent)%" : ""
            let more = [processor.map { "\(Int(($0 * 100).rounded()))% CPU" }, heat.map { "\(Int($0.rounded()))°" }].compactMap { $0 }
            text = ([text].filter { !$0.isEmpty } + more).joined(separator: "  ")
            alarming = mem.level == .tight
            label = "Memory \(percent) percent used" + (paused == 0 ? "" : ", \(paused) paused")
        }
    }

    private var item: NSStatusItem?
    private let popover = NSPopover()
    var isOpen: Bool { popover.isShown }
    private var face: Face?
    private var watchers: Set<AnyCancellable> = []

    public func start() {
        guard item == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "BoostMemory"
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.imagePosition = .imageLeading
        self.item = item

        popover.behavior = .transient
        popover.delegate = self

        let engine = Engine.shared
        // objectWillChange fires before the change, so read on the next turn.
        engine.objectWillChange.merge(with: engine.didRead)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &watchers)
        update()
    }

    private func update() {
        let engine = Engine.shared
        let new = Face(mem: engine.mem, paused: engine.pausedItems.count, always: engine.menuBarAlways,
                       processor: engine.menuBarProcessor ? engine.processor : nil, heat: engine.menuBarHeat ? engine.chip.cpuHeat : nil)
        guard new != face, let button = item?.button else { return }
        face = new
        let size = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let mark = new.symbol == Face.usual ? IconChoice.menuBarMark : nil
        button.image = mark ?? NSImage(systemSymbolName: new.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(size)
        button.contentTintColor = new.alarming ? .systemRed : nil
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        button.attributedTitle = NSAttributedString(
            string: new.text.isEmpty ? "" : " " + new.text,
            attributes: new.alarming ? [.font: font, .foregroundColor: NSColor.systemRed] : [.font: font])
        button.setAccessibilityLabel(new.label)
    }

    @objc private func toggle() {
        if popover.isShown { popover.performClose(nil) } else { show() }
    }

    /// The same as clicking the item, for `--popover`.
    public func click() { item?.button?.performClick(nil) }

    private func show() {
        guard let button = item?.button else { return }
        Engine.shared.watchClosely(true)
        let host = NSHostingController(rootView: MenuBarContent(close: { [weak self] in self?.popover.performClose(nil) }))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // Without this the first click only wakes the popover up.
        host.view.window?.makeKey()
    }

    public func popoverDidClose(_ notification: Notification) {
        popover.contentViewController = nil
        Engine.shared.watchClosely(false)
    }
}
