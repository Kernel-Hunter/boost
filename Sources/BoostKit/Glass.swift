import SwiftUI

// The design layer shared by every screen.
//
// On macOS 26 the navigation and control layer (cards that hold the headline
// figure, pills, floating action bars, icon buttons) uses Liquid Glass. Content
// (rows, charts) stays on quiet fills so glass is never stacked on glass or put
// behind long text. On macOS 14 and 15, and whenever Reduce Transparency is on,
// the same call sites fall back to the materials and hairline borders the app
// has always used. Nothing outside this file asks which OS it is running on,
// apart from the sidebar's selection pill.

// MARK: - Scale

/// One corner radius scale, so a card, a pill and a row never disagree.
public enum Radius {
    public static var small: CGFloat { Look.matte ? 7 : 10 }      // rows, chips, icon buttons
    public static var medium: CGFloat { Look.matte ? 9 : 14 }     // content cards
    public static var large: CGFloat { Look.matte ? 12 : 20 }      // header cards, floating panels
}

extension Font {
    /// Big numbers: the one display style.
    public static let boostDisplay = Font.system(size: 30, weight: .bold)
    /// Titles: card names, empty states, the selected app.
    public static let boostTitle = Font.system(size: 17, weight: .semibold)
    /// Mid-size figures: popover totals, the app name.
    public static let boostValue = Font.system(size: 22, weight: .semibold)
}

extension MemStats.Level {
    var color: Color {
        switch self {
        case .easy:     return .brand
        case .moderate: return .amber1
        case .tight:    return .coral1
        }
    }
}

// MARK: - Glass surface

private struct BoostGlassModifier: ViewModifier {
    let cornerRadius: CGFloat
    let tint: Color?
    let interactive: Bool
    var elevated = false
    // Read, not handed in, so without this a change goes unseen.
    @ObservedObject private var look = Look.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Look.matte ? min(cornerRadius, 9) : cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(macOS 26, *), !reduceTransparency, !RenderMode.offscreen, !Look.matte {
            content.glassEffect(glass, in: shape)
        } else {
            material(content, shape)
        }
        #else
        material(content, shape)
        #endif
    }

    /// What older systems, and builds without the macOS 26 SDK, get.
    private func material(_ content: Content, _ shape: RoundedRectangle) -> some View {
        content
            .background {
                ZStack {
                    Frosted(cover: 0.5).clipShape(shape)
                    if let tint { shape.fill(tint.opacity(0.14)) }
                }
            }
            .overlay { LiquidRim(shape: shape) }
            .shadow(color: .black.opacity(elevated ? 0.2 : 0), radius: elevated ? 16 : 0, y: elevated ? 6 : 0)
    }

    #if compiler(>=6.2)
    @available(macOS 26, *)
    private var glass: Glass {
        var g = Glass.regular
        if let tint { g = g.tint(tint) }
        return interactive ? g.interactive() : g
    }
    #endif
}

extension View {
    /// Liquid Glass on macOS 26, a material with a hairline border before it.
    public func boostGlass(cornerRadius: CGFloat = Radius.medium, tint: Color? = nil,
                    interactive: Bool = false) -> some View {
        modifier(BoostGlassModifier(cornerRadius: cornerRadius, tint: tint, interactive: interactive))
    }

    /// The same, as a capsule: filter fields, sort controls, status pills.
    public func boostGlassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(BoostGlassModifier(cornerRadius: 1000, tint: tint, interactive: interactive))
    }

    /// The big card at the top of a screen: glass, with the shadow the
    /// material fallback needs to lift off the window.
    public func boostHeaderCard() -> some View {
        modifier(Frost(cornerRadius: Radius.large))
            .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 10)
    }

    /// A quiet content surface for charts and grouped content. Deliberately not
    /// glass: it holds information rather than controls.
    public func boostSurface(cornerRadius: CGFloat = Radius.medium, tint: Color? = nil) -> some View {
        modifier(Frost(cornerRadius: cornerRadius, tint: tint))
    }
}

/// Groups glass elements so they blend and animate as one sheet. A plain
/// container where Liquid Glass does not exist.
struct BoostGlassContainer<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *), !RenderMode.offscreen {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// MARK: - Buttons

extension View {
    public func boostButton() -> some View { buttonStyle(FrostButtonStyle()) }

    /// The one primary action on a screen.
    public func boostProminentButton() -> some View { buttonStyle(AccentButtonStyle()) }

    /// A small glyph button for a row that appears on hover.
    func boostIconButtonLabel() -> some View {
        frame(width: 26, height: 22)
            .boostGlass(cornerRadius: 8, interactive: true)
            .contentShape(Rectangle())
    }
}

/// Text-only secondary action: reads as a link, brightens on hover, dims on press.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuietLabel(configuration: configuration)
    }

    private struct QuietLabel: View {
        let configuration: ButtonStyle.Configuration
        @StateObject private var hover = RowHover()
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .foregroundStyle(hover.on && enabled ? Color.primary : Color.secondary)
                .opacity(configuration.isPressed ? 0.55 : 1)
                .padding(.horizontal, 4).padding(.vertical, 3)
                .contentShape(Rectangle())
                .onHover { hover.on = $0 }
        }
    }
}

// MARK: - Motion

private struct MotionModifier<V: Equatable>: ViewModifier {
    let animation: Animation?
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

extension View {
    /// `.animation(_:value:)` that stays still when Reduce Motion is on.
    func boostAnimation<V: Equatable>(_ animation: Animation? = .spring(response: 0.3, dampingFraction: 1.0),
                                      value: V) -> some View {
        modifier(MotionModifier(animation: animation, value: value))
    }

    /// A symbol effect that only runs while `active` and Reduce Motion is off.
    func boostPulse(active: Bool) -> some View {
        modifier(PulseModifier(active: active))
    }
}

private struct PulseModifier: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.symbolEffect(.pulse, options: .repeating, isActive: active && !reduceMotion)
    }
}

// MARK: - Rows

private struct RowSurface: ViewModifier {
    let hovered: Bool
    let selected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
        content
            .background(shape.fill(selected ? Color.brand.opacity(0.16)
                                   : Color.primary.opacity(hovered ? 0.06 : 0.0)))
            .background(Frosted(cover: 0.55).clipShape(shape))
            .overlay(shape.strokeBorder(selected ? Color.brand.opacity(0.45)
                                        : Color.primary.opacity(hovered ? 0.13 : 0.05), lineWidth: 1))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
    }
}

extension View {
    /// The card every list row sits on, with its hover and selected states.
    public func boostRow(hovered: Bool, selected: Bool = false) -> some View {
        modifier(RowSurface(hovered: hovered, selected: selected))
    }
}

/// The small rounded label next to a name: Paused, Protected, a project kind.
public struct Tag: View {
    let text: String
    let color: Color

    public init(_ text: String, _ color: Color) { self.text = text; self.color = color }

    public var body: some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.16), in: Capsule())
            .foregroundStyle(color)
    }
}

// MARK: - Empty state

/// A calm, illustration-like composition instead of a lone gray glyph: a disc
/// with two soft rings, the symbol on it and a small sparkle.
public struct EmptyStateView<Actions: View>: View {
    let symbol: String
    let title: String
    var detail: String?
    @ViewBuilder var actions: Actions

    public init(symbol: String, title: String, detail: String? = nil, @ViewBuilder actions: () -> Actions) {
        self.symbol = symbol
        self.title = title
        self.detail = detail
        self.actions = actions()
    }

    public var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(Color.brand.opacity(0.05)).frame(width: 112, height: 112)
                Circle().strokeBorder(Color.brand.opacity(0.14), lineWidth: 1).frame(width: 92, height: 92)
                Circle().fill(Color.brand.opacity(0.13)).frame(width: 72, height: 72)
                Image(systemName: symbol)
                    .font(.system(size: 28, weight: .regular))
                    .foregroundStyle(Color.brand.gradient)
                Image(systemName: "sparkle")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.brand.opacity(0.8))
                    .offset(x: 38, y: -36)
            }
            .padding(.bottom, 6)
            .accessibilityHidden(true)

            Text(title).font(.boostTitle)
            if let detail {
                Text(detail)
                    .font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }
            actions
        }
        .padding(.horizontal, 44).padding(.vertical, 34)
        .boostSurface(cornerRadius: Radius.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 22)
    }
}

extension EmptyStateView where Actions == EmptyView {
    public init(symbol: String, title: String, detail: String? = nil) {
        self.init(symbol: symbol, title: title, detail: detail) { EmptyView() }
    }
}

// MARK: - Floating bar

/// The bar of actions at the foot of a screen: one sheet of glass floating over
/// the list.
struct FloatingBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 10) { content }
            .environment(\.onGlass, true)
            .padding(.leading, 18).padding(.trailing, 10).padding(.vertical, 9)
            .modifier(BarGlass())
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 12)
    }
}

private struct BarGlass: ViewModifier {
    // Read, not handed in, so without this a change goes unseen.
    @ObservedObject private var look = Look.shared
    func body(content: Content) -> some View {
        if #available(macOS 26, *), !RenderMode.offscreen, !Look.matte {
            content.boostGlass(cornerRadius: 24).shadow(color: .black.opacity(0.22), radius: 18, y: 8)
        } else {
            content.modifier(Frost(cornerRadius: Look.matte ? Radius.large : 24))
        }
    }
}

/// A short piece of status text that sits in a floating bar.
struct InfoPill<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View { content.padding(.trailing, 4) }
}

extension View {
    /// Pins a floating bar to the foot of a screen. On macOS 26 the list fades
    /// softly out under it (`safeAreaBar` is the system's version of this); before
    /// that the bar is a plain inset and the rows stop above it.
    @ViewBuilder func boostBottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *), !RenderMode.offscreen {
            safeAreaBar(edge: .bottom, spacing: 0) { bar() }
        } else {
            safeAreaInset(edge: .bottom, spacing: 0) { bar() }
        }
        #else
        safeAreaInset(edge: .bottom, spacing: 0) { bar() }
        #endif
    }
}

extension View {
    /// Lets rows fade as they reach the top bar instead of being cut by it.
    public func boostTopFade() -> some View {
        mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14)
                Color.black
            }
            .ignoresSafeArea(edges: .bottom)
        }
    }
}

/// `--snapshot` draws views into a bitmap from an offscreen window. Liquid Glass
/// samples what is behind it through the window server, and there is nothing
/// there, so on macOS 26 and later the glass comes out blank. While this is on,
/// every glass surface uses its material fallback instead.
@MainActor
enum RenderMode {
    static var offscreen = false
    /// The screens show invented figures, and nothing on this Mac is read.
    static var sample = false
}
