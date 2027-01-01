import SwiftUI
import AppKit

// The look: black silk behind frosted cards, one white card and one in the
// accent colour, and four accents to choose from.

/// The colour Boost speaks in.
public enum Accent: String, CaseIterable, Identifiable, Sendable {
    case mint, sky, violet, amber, coral, rose, lime, silver
    public var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// On black, and a deeper step that can be read on white.
    var pair: (dark: NSColor, light: NSColor) { Look.matte ? pigment : glow }
    var glow: (dark: NSColor, light: NSColor) {
        func c(_ r: Double, _ g: Double, _ b: Double) -> NSColor { NSColor(red: r, green: g, blue: b, alpha: 1) }
        switch self {
        case .mint:   return (c(0.24, 0.86, 0.63), c(0.02, 0.50, 0.36))
        case .sky:    return (c(0.36, 0.73, 0.98), c(0.06, 0.42, 0.72))
        case .violet: return (c(0.68, 0.57, 0.98), c(0.43, 0.29, 0.83))
        case .amber:  return (c(0.98, 0.75, 0.31), c(0.55, 0.33, 0.02))
        case .coral:  return (c(1.00, 0.54, 0.44), c(0.72, 0.21, 0.12))
        case .rose:   return (c(0.98, 0.55, 0.75), c(0.71, 0.13, 0.40))
        case .lime:   return (c(0.78, 0.90, 0.32), c(0.32, 0.42, 0.02))
        case .silver: return (c(0.84, 0.86, 0.90), c(0.30, 0.32, 0.37))
        }
    }

    /// The same on any background, for fills that carry black text.
    var solid: Color { Color(nsColor: pair.dark) }
    var color: Color {
        let pair = pair
        return Color(nsColor: NSColor(name: nil) { look in
            look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? pair.dark : pair.light
        })
    }
}

/// What the cloth and the cards are made of.
public enum Theme: String, CaseIterable, Identifiable, Sendable {
    case silk, midnight, forest, plum, ember, graphite
    public var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// The cloth in shadow, and the light that runs along its folds.
    private var cloth: (base: SIMD3<Double>, light: SIMD3<Double>) {
        switch self {
        case .silk:     return ([0.035, 0.035, 0.036], [1.00, 1.00, 1.00])
        case .midnight: return ([0.022, 0.036, 0.085], [0.50, 0.68, 1.00])
        case .forest:   return ([0.018, 0.050, 0.040], [0.52, 0.95, 0.76])
        case .plum:     return ([0.055, 0.026, 0.080], [0.86, 0.60, 1.00])
        case .ember:    return ([0.075, 0.034, 0.022], [1.00, 0.68, 0.46])
        case .graphite: return ([0.105, 0.112, 0.125], [0.82, 0.88, 1.00])
        }
    }

    func base(dark: Bool) -> SIMD3<Double> { dark ? cloth.base : SIMD3(repeating: 0.875) + cloth.light * 0.06 }
    func light(dark: Bool) -> SIMD3<Double> { dark ? cloth.light : cloth.light * 0.45 }

    private static func color(_ v: SIMD3<Double>) -> NSColor {
        NSColor(srgbRed: min(1, v.x), green: min(1, v.y), blue: min(1, v.z), alpha: 1)
    }
    /// A card: the cloth, one step nearer to the light.
    func card(dark: Bool) -> NSColor { Look.matte ? paint(dark: dark).card : frost(dark: dark) }
    func frost(dark: Bool) -> NSColor {
        dark ? Self.color(cloth.base + cloth.light * 0.062) : Self.color(SIMD3(repeating: 0.955) + cloth.light * 0.045)
    }
    /// The colour that goes with it.
    var accent: Accent {
        switch self {
        case .silk:     .mint
        case .midnight: .sky
        case .forest:   .lime
        case .plum:     .rose
        case .ember:    .amber
        case .graphite: .coral
        }
    }

    var swatch: [Color] { Look.matte ? [Color(nsColor: paint(dark: true).card), Color(nsColor: paint(dark: true).ground)] : [Color(nsColor: Self.color(cloth.base + cloth.light * 0.42)), Color(nsColor: Self.color(cloth.base))] }
}

public enum Appearance: String, CaseIterable, Identifiable {
    case dark, light, system
    public var id: String { rawValue }
    var title: String {
        switch self {
        case .dark:   return "Dark"
        case .light:  return "Light"
        case .system: return "Same as macOS"
        }
    }
}

@MainActor
public final class Look: ObservableObject {
    public static let shared = Look()

    /// Colours are asked for all over, also away from the main actor, so the
    /// chosen one is kept where they can read it. Only `accent` writes it.
    nonisolated(unsafe) fileprivate(set) static var current: Accent =
        Accent(rawValue: UserDefaults.standard.string(forKey: "accent") ?? "") ?? .mint

    @Published var accent: Accent = Look.current {
        didSet {
            Look.current = accent
            UserDefaults.standard.set(accent.rawValue, forKey: "accent")
        }
    }
    nonisolated(unsafe) fileprivate(set) static var currentTheme: Theme =
        Theme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .silk

    @Published var theme: Theme = Look.currentTheme {
        didSet {
            Look.currentTheme = theme
            UserDefaults.standard.set(theme.rawValue, forKey: "theme")
        }
    }

    /// The theme with its own colour. Another one can be picked after it.
    func choose(_ theme: Theme) {
        self.theme = theme
        accent = theme.accent
    }

    nonisolated(unsafe) fileprivate(set) static var currentFinish: Finish =
        Finish(rawValue: UserDefaults.standard.string(forKey: "finish") ?? "") ?? .glass

    @Published var finish: Finish = Look.currentFinish {
        didSet {
            Look.currentFinish = finish
            UserDefaults.standard.set(finish.rawValue, forKey: "finish")
        }
    }

    nonisolated(unsafe) fileprivate(set) static var currentDetail: Detail =
        Detail(rawValue: UserDefaults.standard.string(forKey: "detail") ?? "") ?? .full

    @Published var detail: Detail = Look.currentDetail {
        didSet {
            Look.currentDetail = detail
            UserDefaults.standard.set(detail.rawValue, forKey: "detail")
            guard detail == .simple else { return }
            // A locked screen that is open goes away with its row.
            if let id = TabSelection.shared.addOn, id != TabSelection.settings, !AddOns.at(.sidebar).contains(where: { $0.id == id }) { TabSelection.shared.addOn = nil }
            if let id = DiskSectionSelection.shared.addOn, !AddOns.at(.disk).contains(where: { $0.id == id }) { DiskSectionSelection.shared.addOn = nil }
        }
    }

    /// Changes whenever anything that is already drawn has to be drawn again.
    var stamp: String { accent.rawValue + theme.rawValue + finish.rawValue + detail.rawValue }

    @Published var appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .dark {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: "appearance")
            apply()
        }
    }

    /// Only a choice is stored, so an app left alone follows its usual icon.
    @Published var icon = IconChoice.stored(UserDefaults.standard.string(forKey: "appIcon")) {
        didSet {
            UserDefaults.standard.set(icon.rawValue, forKey: "appIcon")
            applyIcon()
        }
    }

    @Published var iconBackground = IconBackground.stored(UserDefaults.standard.string(forKey: "appIconBackground")) {
        didSet {
            UserDefaults.standard.set(iconBackground.rawValue, forKey: "appIconBackground")
            applyIcon()
        }
    }

    /// Nil gives back the icon of the app itself, which follows the Mac.
    func applyIcon() {
        let picture = icon == .standard() && iconBackground == .automatic ? nil : icon.dockPicture(on: iconBackground)
        NSApp.applicationIconImage = picture
        let style = UserDefaults.standard.string(forKey: "AppleIconAppearanceTheme") ?? ""
        let mac = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") ?? ""
        FileIcon.give(picture, named: [icon.rawValue, iconBackground.rawValue, style, mac].joined(separator: " "), to: Bundle.main.bundleURL)
        guard !followsIcons else { return }
        followsIcons = true
        let again: @Sendable (Notification) -> Void = { _ in MainActor.assumeIsolated { Look.shared.applyIcon() } }
        DistributedNotificationCenter.default().addObserver(forName: .init("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main, using: again)
        // The icon style has no message of its own.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main, using: again)
    }
    private var followsIcons = false

    func apply() {
        switch appearance {
        case .dark:   NSApp.appearance = NSAppearance(named: .darkAqua)
        case .light:  NSApp.appearance = NSAppearance(named: .aqua)
        case .system: NSApp.appearance = nil
        }
    }
}

extension Color {
    /// Boost's own colour, not the system blue. The person using it picks which.
    public static var brand: Color { Look.current.color }
    /// The accent at full strength, for fills with black text on them.
    public static var brandFill: Color { Look.current.solid }
    /// For small text and marks in the accent colour.
    public static var brandStrong: Color { Look.current.color }

    // The rest of the palette. Each one always means the same thing.
    public static var mint1: Color { Accent.mint.solid }
    public static var sky1: Color { Accent.sky.solid }
    public static var violet1: Color { Accent.violet.solid }
    public static var amber1: Color { Accent.amber.solid }
    public static var coral1: Color { Accent.coral.solid }
    public static var rose1: Color { Accent.rose.solid }

    /// The theme's card colour.
    static var card: Color {
        let theme = Look.currentTheme
        return Color(nsColor: NSColor(name: nil) { theme.card(dark: $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua) })
    }

    /// Black on white, or white on black: whatever stands out most.
    /// In matte, bone and coal.
    static var ink: Color { Color(nsColor: Look.matte ? .either(dark: bone, light: coal) : .either(dark: .white, light: .black)) }
    static var paper: Color { Color(nsColor: Look.matte ? .either(dark: coal, light: bone) : .either(dark: .black, light: .white)) }
    private static let bone = NSColor(hex: 0xEBE6DB), coal = NSColor(hex: 0x1E1D1A)
}

// MARK: - Silk

/// Folds of dark cloth with light running along their edges. Painted once
/// for each theme and reused, so it costs nothing after the first time.
@MainActor
enum Silk {
    private static var made: (key: String, image: CGImage)?

    static func image(dark: Bool) -> CGImage? {
        // One is kept: a picture this size is several megabytes.
        let key = "\(Look.currentTheme.rawValue)\(dark)"
        if let made, made.key == key { return made.image }
        let image = paint(Look.currentTheme, dark: dark)
        made = image.map { (key, $0) }
        return image
    }

    private static var blurred: (key: String, image: CGImage)?

    /// The same cloth far out of focus. Kept small: it has no detail to lose.
    static func soft(dark: Bool) -> CGImage? {
        let key = "\(Look.currentTheme.rawValue)\(dark)"
        if let blurred, blurred.key == key { return blurred.image }
        guard let sharp = image(dark: dark) else { return nil }
        let w = 300, h = 200
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let data = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        c.interpolationQuality = .high
        c.draw(sharp, in: CGRect(x: 0, y: 0, width: w, height: h))
        var from = (0..<(w * h * 4)).map { Float(data[$0]) }, to = from
        /// The mean of each pixel's neighbours along one direction.
        func smear(count: Int, lines: Int, step: Int, line: Int) {
            let r = 9
            for l in 0..<lines {
                for k in 0..<3 {
                    let start = l * line + k
                    func at(_ i: Int) -> Float { from[start + min(count - 1, max(0, i)) * step] }
                    var sum: Float = 0
                    for i in -r...r { sum += at(i) }
                    for i in 0..<count {
                        to[start + i * step] = sum / Float(2 * r + 1)
                        sum += at(i + r + 1) - at(i - r)
                    }
                }
            }
            swap(&from, &to)
        }
        for _ in 0..<3 {
            smear(count: w, lines: h, step: 4, line: w * 4)
            smear(count: h, lines: w, step: w * 4, line: 4)
        }
        for i in 0..<(w * h * 4) { data[i] = UInt8(max(0, min(255, from[i].rounded()))) }
        let image = c.makeImage()
        blurred = image.map { (key, $0) }
        return image
    }

    private typealias Curve = [CGPoint]

    private static func paint(_ theme: Theme, dark: Bool) -> CGImage? {
        let w = 1500, h = 1000
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        // Hundreds of faint strokes add up to one smooth fold only if each is
        // kept exactly, so they are added up in floating point.
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 32, bytesPerRow: w * 16, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue
                                    | CGBitmapInfo.byteOrder32Little.rawValue),
              let out = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let base = theme.base(dark: dark), light = theme.light(dark: dark)
        c.setFillColor(red: base.x, green: base.y, blue: base.z, alpha: 1)
        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.setLineWidth(2.4)
        // Each fold runs from its dim side to its bright edge.
        let folds: [(dim: Curve, edge: Curve, light: CGFloat)] = [
            ([p(-100, 420), p(420, 300), p(820, 900), p(1650, 1050)], [p(-100, 760), p(380, 560), p(900, 1010), p(1650, 860)], 0.30),
            ([p(300, -80), p(760, 260), p(980, 420), p(1650, 470)], [p(180, -80), p(700, 420), p(1060, 650), p(1650, 610)], 0.34),
            ([p(-100, 40), p(360, 80), p(620, 330), p(900, -100)], [p(-100, 260), p(330, 300), p(700, 240), p(1010, -100)], 0.24),
            ([p(820, 1100), p(960, 760), p(1260, 640), p(1650, 760)], [p(620, 1100), p(860, 700), p(1240, 470), p(1650, 560)], 0.20),
            ([p(980, -80), p(1180, 160), p(1380, 200), p(1650, 120)], [p(900, -80), p(1130, 270), p(1400, 340), p(1650, 250)], 0.26),
        ]
        let steps = 620
        for fold in folds {
            for k in 0...steps {
                let t = CGFloat(k) / CGFloat(steps)
                func at(_ i: Int) -> CGPoint {
                    CGPoint(x: fold.dim[i].x + (fold.edge[i].x - fold.dim[i].x) * t, y: fold.dim[i].y + (fold.edge[i].y - fold.dim[i].y) * t)
                }
                c.setStrokeColor(red: light.x, green: light.y, blue: light.z, alpha: fold.light * (0.35 * pow(t, 2.2) + 0.65 * pow(t, 14)) * (dark ? 0.30 : 0.24) * 260 / 620)
                c.move(to: at(0))
                c.addCurve(to: at(3), control1: at(1), control2: at(2))
                c.strokePath()
            }
        }
        // A little grain keeps the long gradients from showing steps.
        guard let smooth = c.makeImage() else { return nil }
        out.draw(smooth, in: CGRect(x: 0, y: 0, width: w, height: h))
        if let data = out.data?.assumingMemoryBound(to: UInt8.self) {
            var seed: UInt32 = 7
            for i in 0..<(w * h) {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let grain = Int(seed >> 30) - 1
                for k in (i * 4)..<(i * 4 + 3) { data[k] = UInt8(max(0, min(255, Int(data[k]) + grain))) }
            }
        }
        return out.makeImage()
    }

    private static func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
}

/// The cloth behind a window, and where it lies, so that glass anywhere in the
/// window can show the same piece of it out of focus.
struct Cloth: Equatable {
    var size: CGSize
    var slide: CGFloat
    static let space = "cloth"
}

private struct ClothKey: EnvironmentKey { static let defaultValue: Cloth? = nil }
extension EnvironmentValues {
    var cloth: Cloth? {
        get { self[ClothKey.self] }
        set { self[ClothKey.self] = newValue }
    }
}

private struct ClothImage: View {
    let cloth: Cloth
    let soft: Bool
    // Colours are read, not handed in, so without this a new look goes unseen.
    @ObservedObject private var look = Look.shared
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if Look.matte {
            Color(nsColor: look.theme.paint(dark: scheme == .dark).ground).allowsHitTesting(false)
        } else {
            silk
        }
    }

    private var silk: some View {
        ZStack {
            if let image = soft ? Silk.soft(dark: scheme == .dark) : Silk.image(dark: scheme == .dark) {
                Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFill()
                    .frame(width: cloth.size.width + 160, height: cloth.size.height)
                    .offset(x: cloth.slide)
                    // Only the cloth moves. On the whole window this would also
                    // fade the old screen out through the new one.
                    .animation(.spring(response: 0.9, dampingFraction: 0.9), value: cloth.slide)
            }
            RadialGradient(colors: [Color.brandFill.opacity(scheme == .dark ? 0.10 : 0.14), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 620)
        }
        .frame(width: cloth.size.width, height: cloth.size.height).clipped()
        // It is as large as the window behind every card. Clipping hides the
        // rest but still catches clicks there, over all the cards before it.
        .allowsHitTesting(false)
    }
}

/// Glass: the cloth right behind it, out of focus. One picture for the sidebar,
/// the cards and the rows, so they always match.
struct Frosted: View {
    /// How much of the card colour lies over the cloth.
    var cover = 0.42
    @ObservedObject private var look = Look.shared
    @Environment(\.cloth) private var cloth
    @StateObject private var place = Place()

    var body: some View {
        if Look.matte { Color.card } else { glass }
    }

    private var glass: some View {
        GeometryReader { geo in
            if let cloth, cloth.size.width > 0 {
                let at = place.held(geo.frame(in: .named(Cloth.space)), in: cloth.size)
                ZStack(alignment: .topLeading) {
                    ForEach(Place.tiles(under: at, in: cloth.size), id: \.self) { tile in
                        ClothImage(cloth: cloth, soft: true)
                            .scaleEffect(x: tile.column.isMultiple(of: 2) ? 1 : -1, y: tile.row.isMultiple(of: 2) ? 1 : -1)
                            .offset(x: CGFloat(tile.column) * cloth.size.width - at.minX, y: CGFloat(tile.row) * cloth.size.height - at.minY)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .clipped()
            }
            Color.card.opacity(cloth == nil ? 1 : cover)
        }
    }
}

/// Where a card was when it got its size and its column. It keeps that piece of cloth while it
/// scrolls: a new piece at every step had the whole card drawn again, blurred edge
/// included, and that took longer than a frame lasts.
final class Place: ObservableObject {
    private var window = CGSize.zero
    private var at = CGRect.zero

    /// The cloth is as large as the window, and a card may be laid out past its
    /// edge and scrolled in later. There the cloth goes on as its own mirror
    /// image, or that part of the card would stay bare.
    struct Tile: Hashable { let column, row: Int }

    nonisolated static func tiles(under card: CGRect, in window: CGSize) -> [Tile] {
        guard window.width > 0, window.height > 0, !card.isEmpty else { return [] }
        func span(_ from: CGFloat, _ to: CGFloat, _ step: CGFloat) -> ClosedRange<Int> {
            let first = Int((from / step).rounded(.down))
            return first...max(first, Int((to / step).rounded(.up)) - 1)
        }
        let columns = span(card.minX, card.maxX, window.width), rows = span(card.minY, card.maxY, window.height)
        return rows.flatMap { row in columns.map { Tile(column: $0, row: row) } }
    }

    func held(_ now: CGRect, in size: CGSize) -> CGRect {
        if size != window || now.size != at.size || abs(now.minX - at.minX) > 0.5 { (window, at) = (size, now) }
        return at
    }
}

private struct SilkBackdrop: ViewModifier {
    let slide: CGFloat
    let soft: Bool
    @StateObject private var measured = Measured()
    @ObservedObject private var look = Look.shared
    @Environment(\.cloth) private var outer
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        // A screen inside a window that already has cloth adds none.
        if outer != nil {
            content
        } else {
            // Measured from the side: the window takes its size from the content.
            let cloth = Cloth(size: measured.size, slide: still ? 0 : slide)
            content
                .environment(\.cloth, cloth)
                .background { if cloth.size.width > 0 { ClothImage(cloth: cloth, soft: soft) } }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { measured.size = $0 }
                .coordinateSpace(name: Cloth.space)
        }
    }
}

/// The size of the window, kept without @State (see CONTRIBUTING).
private final class Measured: ObservableObject { @Published var size = CGSize.zero }

extension View {
    /// Silk behind a window. `slide` moves the cloth a little, for a change of
    /// screen. `soft` puts it out of focus, where text sits right on it.
    public func boostBackdrop(slide: CGFloat = 0, soft: Bool = false) -> some View { modifier(SilkBackdrop(slide: slide, soft: soft)) }
}

// MARK: - Cards

/// Frosted glass with light falling from the top left.
struct Frost: ViewModifier {
    let cornerRadius: CGFloat
    var tint: Color?
    // Read, not handed in, so without this a change goes unseen.
    @ObservedObject private var look = Look.shared
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let dark = scheme == .dark
        content
            .background {
                ZStack {
                    Frosted()
                    if let tint { tint.opacity(0.14) }
                    if !Look.matte {
                        LinearGradient(colors: [.white.opacity(dark ? 0.08 : 0.55), .white.opacity(dark ? 0.012 : 0)],
                                       startPoint: .topLeading, endPoint: UnitPoint(x: 0.6, y: 0.9))
                    }
                }
                .clipShape(shape)
            }
            .background { Lift(shape: shape) }
            .overlay { LiquidRim(shape: shape, tint: tint) }
    }
}

/// The shadow under a card. Light glass needs it most: without one, white on
/// white has no edge.
struct Lift<S: Shape>: View {
    let shape: S
    // Colours are read, not handed in, so without this a new look goes unseen.
    @ObservedObject private var look = Look.shared
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        if Look.matte { shape.fill(Color.side).offset(y: 2) } else { lifted(dark) }
    }

    private func lifted(_ dark: Bool) -> some View {
        shape.fill(Color.card)
            .shadow(color: .black.opacity(dark ? 0.36 : 0.20), radius: 18, y: 9)
            .shadow(color: .black.opacity(dark ? 0 : 0.14), radius: 2, y: 1)
    }
}

/// The edge of a piece of glass: light runs in at the top left and out at the
/// bottom right, with a softer band just inside.
struct LiquidRim<S: InsettableShape>: View {
    let shape: S
    var tint: Color?
    // Read, not handed in, so without this a change goes unseen.
    @ObservedObject private var look = Look.shared
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if Look.matte {
            shape.strokeBorder(tint.map { $0.opacity(0.3) } ?? Color.primary.opacity(0.07), lineWidth: 1).allowsHitTesting(false)
        } else {
            liquid
        }
    }

    @ViewBuilder private var liquid: some View {
        let dark = scheme == .dark
        let light = Color.white
        ZStack {
            if !dark { shape.strokeBorder(Color.black.opacity(0.09), lineWidth: 1) }
            shape.strokeBorder(AngularGradient(stops: [
                .init(color: light.opacity(dark ? 0.10 : 0.5), location: 0),
                .init(color: light.opacity(dark ? 0.34 : 0.9), location: 0.12),
                .init(color: light.opacity(dark ? 0.08 : 0.3), location: 0.27),
                .init(color: light.opacity(dark ? 0.12 : 0.6), location: 0.5),
                .init(color: light.opacity(dark ? 0.50 : 1), location: 0.63),
                .init(color: light.opacity(dark ? 0.16 : 0.6), location: 0.78),
                .init(color: light.opacity(dark ? 0.10 : 0.5), location: 1),
            ], center: .center), lineWidth: 1).padding(dark ? 0 : 1)
            if let tint { shape.strokeBorder(tint.opacity(0.35), lineWidth: 1) }
            shape.inset(by: 1).strokeBorder(LinearGradient(colors: [light.opacity(dark ? 0.16 : 0.8), .clear, light.opacity(dark ? 0.05 : 0.3)],
                                                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3).blur(radius: 2.5)
        }
        .allowsHitTesting(false)
    }
}

/// When a screen was last opened. A card that scrolls back into view later is
/// simply there; only a freshly opened screen has its cards arrive.
@MainActor
enum Arrival {
    static var opened = Date()
    static var isFresh: Bool { Date().timeIntervalSince(opened) < 0.7 }
}

/// Cards arrive one after another, once, when a screen opens.
private struct Arrive: ViewModifier {
    let order: Int
    @StateObject private var here = Flag()
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        content
            .opacity(here.on || still || RenderMode.offscreen ? 1 : 0)
            .offset(y: here.on || still || RenderMode.offscreen ? 0 : 14)
            .onAppear {
                guard !here.on else { return }
                guard Arrival.isFresh else { here.on = true; return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.86).delay(Double(order) * 0.045)) { here.on = true }
            }
    }
}

extension View {
    func boostArrive(_ order: Int) -> some View { modifier(Arrive(order: order)) }
}

/// A headline figure. One on a screen is white and one is in the accent
/// colour: those two are what to look at first.
struct StatCard<Picture: View>: View {
    enum Style { case ink, accent, frost }
    var style: Style = .frost
    let symbol: String
    let title: String
    let value: String
    /// What the figure means, when the title alone does not say it.
    var about: String?
    let detail: String
    @ViewBuilder var picture: Picture

    var body: some View {
        let on: Color = style == .ink ? .paper : style == .accent ? .black : .primary
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(style == .frost ? Color.brand : on).frame(width: 18, height: 18)
                Text(title).font(.system(size: 12, weight: .semibold)).opacity(style == .frost ? 0.7 : 0.8)
            }
            .lineLimit(1)
            Text(value).font(.figure(21, .bold)).kerning(-0.3).lineLimit(1).fixedSize()
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    if let about { Text(about).font(.system(size: 10.5, weight: .medium)).lineLimit(1).fixedSize() }
                    Text(detail).font(.figure(10.5)).kerning(-0.3).opacity(style == .frost ? 0.65 : 0.75)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                picture.accessibilityHidden(true)
            }
        }
        .foregroundStyle(on)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: 108)
        .modifier(StatSurface(style: style))
        .accessibilityElement(children: .combine)
    }

    private struct StatSurface: ViewModifier {
        let style: Style
        func body(content: Content) -> some View {
            let shape = RoundedRectangle(cornerRadius: Radius.medium + 2, style: .continuous)
            switch style {
            case .frost: content.modifier(Frost(cornerRadius: Radius.medium + 2))
            case .ink: content.background(shape.fill(LinearGradient(colors: [Color.ink, Look.matte ? Color.ink : Color.ink.opacity(0.88)], startPoint: .topLeading, endPoint: .bottomTrailing))).background { Lift(shape: shape) }
            case .accent: content.background(shape.fill(Color.brandFill)).background { Lift(shape: shape) }
                .overlay { LiquidRim(shape: shape) }
            }
        }
    }
}

/// Little bars for recent readings, 0 to 1.
struct MiniBars: View {
    let values: [Double]
    let color: Color
    var width: CGFloat = 5

    // One drawing, not a view for each bar: a window full of small views costs
    // Boost more memory than it is worth.
    var body: some View {
        Canvas { context, size in
            for (i, v) in values.enumerated() {
                let tall = max(3, size.height * min(1, max(0, v)))
                let bar = CGRect(x: CGFloat(i) * (width + 3), y: size.height - tall, width: width, height: tall)
                context.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(color))
            }
        }
        .frame(width: max(0, CGFloat(values.count) * (width + 3) - 3), height: 24)
    }
}

/// Small squares, filled up to a share.
struct DotGrid: View {
    let share: Double
    let color: Color

    var body: some View {
        let filled = Int((min(1, max(0, share)) * 15).rounded())
        Canvas { context, _ in
            for i in 0..<15 {
                let dot = CGRect(x: CGFloat(i % 5) * 10.5, y: CGFloat(i / 5) * 10.5, width: 7.5, height: 7.5)
                context.fill(Path(roundedRect: dot, cornerRadius: 2), with: .color(color.opacity(i < filled ? 0.62 : 0.18)))
            }
        }
        .frame(width: 49.5, height: 28.5)
    }
}

/// A thin bar filled up to a share.
struct MiniMeter: View {
    let share: Double

    var body: some View {
        Capsule().fill(Color.primary.opacity(0.14))
            .overlay(alignment: .leading) { Capsule().fill(Color.brand).frame(width: 46 * min(1, max(0.06, share))) }
            .frame(width: 46, height: 5).padding(.bottom, 4)
    }
}

// MARK: - Buttons

/// The main thing to do on a screen: the accent colour with black text.
struct AccentButtonStyle: ButtonStyle {
    /// The accent, when nothing else is asked for.
    var color: Color?
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, color: color) }

    private struct Face: View {
        let configuration: ButtonStyle.Configuration
        let color: Color?
        @ObservedObject private var look = Look.shared
        @StateObject private var hover = RowHover()
        @Environment(\.isEnabled) private var enabled
        @Environment(\.controlSize) private var size

        var body: some View {
            let shape = Key(), color = color ?? .brandFill, matte = Look.matte, down = matte && configuration.isPressed
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(enabled ? AnyShapeStyle(Color.black) : AnyShapeStyle(.secondary))
                .padding(.horizontal, size == .large ? 16 : 12).padding(.vertical, size == .large ? 9 : 6)
                .background(shape.fill(enabled ? AnyShapeStyle(LinearGradient(colors: [color, matte ? color : color.opacity(0.86)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.card.opacity(0.8))))
                .overlay(shape.fill(Color.white.opacity(hover.on && enabled ? 0.18 : 0)))
                .overlay { LiquidRim(shape: shape) }
                .shadow(color: enabled && !matte ? color.opacity(0.28) : .clear, radius: 9, y: 3)
                .modifier(KeySide(shape: shape, down: down))
                .scaleEffect(configuration.isPressed && !matte ? 0.97 : 1)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
                .contentShape(shape)
                .onHover { hover.on = $0 }
        }
    }
}

/// Everything else: a frosted button.
struct FrostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: ButtonStyle.Configuration
        @ObservedObject private var look = Look.shared
        @StateObject private var hover = RowHover()
        @Environment(\.isEnabled) private var enabled
        @Environment(\.controlSize) private var size

        var body: some View {
            let shape = Key()
            configuration.label
                .font(.system(size: size == .small ? 11.5 : 13, weight: .medium))
                .foregroundStyle(enabled ? .primary : .tertiary)
                .padding(.horizontal, size == .small ? 9 : 13).padding(.vertical, size == .small ? 4 : size == .large ? 9 : 7)
                .modifier(ControlGlass(shape: shape, lit: hover.on && enabled))
                .modifier(KeySide(shape: shape, down: configuration.isPressed))
                .scaleEffect(configuration.isPressed && !Look.matte ? 0.97 : 1)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
                .contentShape(shape)
                .onHover { hover.on = $0 }
        }
    }
}

/// Dots to choose the accent from.
struct AccentPicker: View {
    var accents = Accent.allCases
    @ObservedObject private var look = Look.shared

    var body: some View {
        HStack(spacing: 4) {
            ForEach(accents) { accent in
                Button { look.accent = accent } label: {
                    Circle().fill(accent.solid).frame(width: 11, height: 11)
                        .frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(look.accent == accent ? 0.9 : 0), lineWidth: 1.5).frame(width: 19, height: 19))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(accent.title)
                .accessibilityLabel("\(accent.title) accent")
                .accessibilityAddTraits(look.accent == accent ? .isSelected : [])
            }
        }
    }
}

/// Small pieces of each cloth to choose the theme from.
struct ThemePicker: View {
    @ObservedObject private var look = Look.shared

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(84), spacing: 10), count: 3), spacing: 10) {
            ForEach(Theme.allCases) { theme in
                let on = look.theme == theme
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                Button { look.choose(theme) } label: {
                    VStack(spacing: 5) {
                        shape.fill(LinearGradient(colors: theme.swatch, startPoint: .topTrailing, endPoint: UnitPoint(x: 0.35, y: 0.8)))
                            .frame(width: 84, height: 48)
                            .overlay(alignment: .bottomLeading) { Capsule().fill(theme.accent.solid).frame(width: 26, height: 5).padding(8) }
                            .overlay(shape.strokeBorder(Color.primary.opacity(on ? 0.95 : 0.16), lineWidth: on ? 2 : 1))
                        Text(theme.title).font(.system(size: 11, weight: on ? .semibold : .regular))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(theme.title) theme")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .fixedSize()
    }
}

/// Real Liquid Glass for a control where the system has it, and a drawn stand-in
/// where it does not. Inside a glass bar it is always the stand-in: glass is
/// never put on glass.
struct ControlGlass<S: InsettableShape>: ViewModifier {
    // Colours are read, not handed in, so without this a new look goes unseen.
    @ObservedObject private var look = Look.shared
    let shape: S
    var lit = false
    var tint: Color?
    @Environment(\.onGlass) private var onGlass
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var plain

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *), !plain, !onGlass, !RenderMode.offscreen, !Look.matte {
            content.glassEffect(tint.map { Glass.regular.tint($0.opacity(0.5)).interactive() } ?? Glass.regular.interactive(), in: shape)
        } else {
            drawn(content)
        }
        #else
        drawn(content)
        #endif
    }

    private func drawn(_ content: Content) -> some View {
        content
            .background(shape.fill((tint ?? Color.primary).opacity(tint == nil ? (lit ? 0.14 : 0.06) : (lit ? 0.28 : 0.18))))
            .background(shape.fill(scheme == .dark ? Color.white.opacity(0.03) : Color.white.opacity(0.75)))
            .background { if Look.matte { shape.fill(Color.card) } }
            .overlay { LiquidRim(shape: shape, tint: tint) }
    }
}

private struct OnGlassKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var onGlass: Bool {
        get { self[OnGlassKey.self] }
        set { self[OnGlassKey.self] = newValue }
    }
}
