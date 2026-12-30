import SwiftUI
import QuartzCore

/// Free Memory: the one button Boost is about. It glows, light runs across it
/// now and then, and a ring turns around it while it works.
struct HeroButtonStyle: ButtonStyle {
    let busy: Bool
    var height: CGFloat = 36

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, busy: busy, height: height) }

    private struct Face: View {
        let configuration: ButtonStyle.Configuration
        let busy: Bool
        let height: CGFloat
        @ObservedObject private var look = Look.shared
        @StateObject private var hover = RowHover()
        @Environment(\.accessibilityReduceMotion) private var still

        var body: some View {
            configuration.label
                .font(.system(size: 13.5, weight: .bold)).foregroundStyle(.black)
                .padding(.horizontal, 18).frame(height: height)
                .background(HeroGlow(color: NSColor(Color.brandFill), busy: busy, lit: hover.on, still: still, flat: Look.matte))
                .modifier(KeySide(shape: Key(), down: configuration.isPressed))
                .scaleEffect(Look.matte ? 1 : configuration.isPressed ? 0.96 : hover.on && !still ? 1.03 : 1)
                .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
                .animation(.spring(response: 0.28, dampingFraction: 0.7), value: hover.on)
                .contentShape(Capsule())
                .onHover { hover.on = $0 }
        }
    }
}

/// Moves by Core Animation, outside this process: a button that is always on
/// screen must not keep the processor awake.
struct HeroGlow: NSViewRepresentable {
    let color: NSColor
    let busy: Bool
    let lit: Bool
    let still: Bool
    /// Matte: a plain key, with neither glow nor running light.
    var flat = false

    func makeNSView(context: Context) -> Glow { Glow() }
    func updateNSView(_ view: Glow, context: Context) { view.show(color: color, busy: busy, lit: lit, still: still, flat: flat) }

    final class Glow: NSView {
        private let halo = CALayer(), face = CAGradientLayer(), sheen = CAGradientLayer(), ring = CAGradientLayer()
        private var state: (busy: Bool, still: Bool)?
        private var flat = false
        private var watchers: [NSObjectProtocol] = []

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.masksToBounds = false
            halo.shadowOffset = .zero
            halo.shadowRadius = 13
            halo.shadowOpacity = 0.55
            face.masksToBounds = true
            face.startPoint = CGPoint(x: 0.5, y: 1)
            face.endPoint = CGPoint(x: 0.5, y: 0)
            face.borderWidth = 1
            face.borderColor = NSColor.white.withAlphaComponent(0.45).cgColor
            sheen.startPoint = CGPoint(x: 0, y: 0.4)
            sheen.endPoint = CGPoint(x: 1, y: 0.6)
            sheen.colors = [0, 0.75, 0].map { NSColor.white.withAlphaComponent($0).cgColor }
            face.addSublayer(sheen)
            ring.type = .conic
            ring.startPoint = CGPoint(x: 0.5, y: 0.5)
            ring.endPoint = CGPoint(x: 0.5, y: 1)
            for sub in [halo, face] { layer?.addSublayer(sub) }
        }
        required init?(coder: NSCoder) { nil }

        /// Clicks belong to the button this is drawn behind.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        func show(color: NSColor, busy: Bool, lit: Bool, still: Bool, flat: Bool) {
            if self.flat != flat { self.flat = flat; state = nil; needsLayout = true }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let base = color.usingColorSpace(.sRGB) ?? color
            halo.backgroundColor = base.cgColor
            halo.shadowColor = base.cgColor
            halo.shadowRadius = lit || busy ? 20 : 13
            halo.isHidden = flat
            sheen.isHidden = flat
            face.borderWidth = flat ? 0 : 1
            let top = flat ? (lit ? 0.12 : 0) : lit ? 0.45 : 0.28
            face.colors = [base.blended(withFraction: top, of: .white)!.cgColor, flat && lit ? base.blended(withFraction: top, of: .white)!.cgColor : base.cgColor]
            ring.colors = [NSColor.white.cgColor, base.withAlphaComponent(0).cgColor, NSColor.white.cgColor]
            CATransaction.commit()
            if state?.busy != busy || state?.still != still {
                state = (busy, still)
                move()
            }
        }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let box = bounds, round = flat ? 8 : box.height / 2
            for sub in [halo, face] { sub.frame = box; sub.cornerRadius = round }
            halo.shadowPath = CGPath(roundedRect: box, cornerWidth: round, cornerHeight: round, transform: nil)
            sheen.frame = CGRect(x: -70, y: 0, width: 60, height: box.height)
            CATransaction.commit()
            move()
        }

        // Layers lose their animations whenever the window is put away.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            watchers.forEach(NotificationCenter.default.removeObserver)
            watchers = [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification].map { name in
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.move() }
                }
            }
            if window == nil { watchers.forEach(NotificationCenter.default.removeObserver); watchers = []; rest?.invalidate(); rest = nil }
            move()
        }

        /// While anything moves, macOS puts the whole window together again for
        /// every picture, and that costs far more than the button does. So it moves
        /// only in the window you are using, or while memory is being freed.
        /// Even there it rests most of the time: a glow that never stops keeps
        /// all the glass in the window drawing, and scrolling pays for it.
        nonisolated static func moves(still: Bool, busy: Bool, inUse: Bool) -> Bool { !still && (busy || inUse) }
        /// Slow light needs no 120 pictures a second.
        private static let calm = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 24)

        private func move() {
            [halo, sheen].forEach { $0.removeAllAnimations() }
            layer?.sublayers?.filter { $0.name == "ring" }.forEach { $0.removeFromSuperlayer() }
            guard let state, window != nil, bounds.width > 0 else { return }
            if state.busy { addRing(turning: !state.still) }
            rest?.invalidate()
            rest = nil
            guard Self.moves(still: state.still, busy: state.busy, inUse: window?.isKeyWindow == true) else { return }
            guard !flat else { return }
            shine(over: state.busy)
            guard !state.busy else { return }
            rest = Timer.scheduledTimer(withTimeInterval: Self.pause, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    if !Scrolling.shared.holds() { self?.shine(over: false) }
                }
            }
            rest?.tolerance = 1
        }

        private var rest: Timer?
        nonisolated static let pause = 7.0

        /// The light runs across and the glow swells with it. Once, or for as
        /// long as memory is being freed.
        private func shine(over andOver: Bool) {
            let breath = CABasicAnimation(keyPath: "shadowOpacity")
            breath.fromValue = andOver ? 0.35 : 0.55   // from where it rests, so it does not jump
            breath.toValue = 0.95
            breath.duration = andOver ? 0.6 : 0.8
            breath.autoreverses = true
            breath.repeatCount = andOver ? .infinity : 1
            breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            breath.isRemovedOnCompletion = !andOver
            breath.preferredFrameRateRange = Self.calm
            halo.add(breath, forKey: "breath")

            let run = CABasicAnimation(keyPath: "transform.translation.x")
            run.fromValue = 0
            run.toValue = bounds.width + 140
            run.duration = 1.1
            run.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            let round = CAAnimationGroup()
            round.animations = [run]
            round.duration = andOver ? 1.2 : 1.1
            round.repeatCount = andOver ? .infinity : 1
            round.isRemovedOnCompletion = !andOver
            round.preferredFrameRateRange = Self.calm
            sheen.add(round, forKey: "run")
        }

        /// A bright arc that runs around the edge.
        private func addRing(turning: Bool) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let edge = bounds.insetBy(dx: -4, dy: -4)
            let shape = CAShapeLayer()
            shape.path = CGPath(roundedRect: CGRect(origin: .zero, size: edge.size), cornerWidth: flat ? 11 : edge.height / 2, cornerHeight: flat ? 11 : edge.height / 2, transform: nil)
            shape.fillColor = nil
            shape.strokeColor = NSColor.black.cgColor
            shape.lineWidth = 2.5
            // The colours turn, the outline they show through does not.
            let holder = CALayer()
            holder.frame = edge
            holder.mask = shape
            let side = edge.width * 1.5
            ring.removeAllAnimations()
            ring.frame = CGRect(x: (edge.width - side) / 2, y: (edge.height - side) / 2, width: side, height: side)
            holder.addSublayer(ring)
            holder.name = "ring"
            layer?.addSublayer(holder)
            CATransaction.commit()
            guard turning else { return }
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.fromValue = 0
            turn.toValue = -2 * Double.pi
            turn.duration = 1.1
            turn.repeatCount = .infinity
            turn.isRemovedOnCompletion = false
            ring.add(turn, forKey: "turn")
        }
    }
}
