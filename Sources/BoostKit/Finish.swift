import SwiftUI
import AppKit

// What everything is made of. Glass is Boost's own look and the usual choice.
// Matte keeps every screen as it is laid out and swaps the materials: solid
// pigment instead of glass and light, a plain ground instead of silk, and keys
// with a hard lower edge that go down when you press them.

public enum Finish: String, CaseIterable, Identifiable, Sendable {
    case glass, matte
    public var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

extension Look {
    /// For drawing code, which reads it from anywhere.
    public nonisolated static var matte: Bool { currentFinish == .matte }
}

extension Accent {
    /// Pigments: the same eight, as paint and not as light.
    var pigment: (dark: NSColor, light: NSColor) {
        func c(_ dark: UInt32, _ light: UInt32) -> (NSColor, NSColor) { (NSColor(hex: dark), NSColor(hex: light)) }
        switch self {
        case .mint:   return c(0x5FBF93, 0x1B6647)
        case .sky:    return c(0x78ADDC, 0x265B8A)
        case .violet: return c(0xAF9ADB, 0x5E4A8C)
        case .amber:  return c(0xE5AB3F, 0x775008)
        case .coral:  return c(0xEC8866, 0x9A3B20)
        case .rose:   return c(0xDE90AA, 0x91355A)
        case .lime:   return c(0xB2BF52, 0x525E12)
        case .silver: return c(0xC6C1B6, 0x545048)
        }
    }
}

extension Theme {
    /// The ground of the window, and the cards one step up from it.
    func paint(dark: Bool) -> (ground: NSColor, card: NSColor) {
        func c(_ ground: UInt32, _ card: UInt32) -> (NSColor, NSColor) { (NSColor(hex: ground), NSColor(hex: card)) }
        switch self {
        case .silk:     return dark ? c(0x191816, 0x2A2825) : c(0xDEDBD4, 0xF5F3EF)
        case .midnight: return dark ? c(0x121A2B, 0x1F2B43) : c(0xCFD7E3, 0xF0F3F8)
        case .forest:   return dark ? c(0x10211A, 0x1C3329) : c(0xCDDAD1, 0xEFF4F0)
        case .plum:     return dark ? c(0x221626, 0x342339) : c(0xDCD0DE, 0xF6F1F7)
        case .ember:    return dark ? c(0x29180F, 0x3C261B) : c(0xE4D3C6, 0xF9F2EC)
        case .graphite: return dark ? c(0x202428, 0x2F353B) : c(0xD2D5D8, 0xF2F3F5)
        }
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    /// One colour in the dark and one in the light.
    static func either(dark: NSColor, light: NSColor) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light }
    }
}

extension Color {
    /// The side of a card or a key, seen below its face.
    static let side = Color(nsColor: .either(dark: NSColor(white: 0, alpha: 0.42), light: NSColor(white: 0, alpha: 0.17)))
}

extension Font {
    /// Figures: like an instrument on glass, plain and even in matte.
    public static func figure(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        Look.matte ? .system(size: size, weight: weight).monospacedDigit() : .system(size: size, weight: weight, design: .monospaced)
    }
}

/// The outline of a button, a pill or a field: round on glass, a key in matte.
struct Key: InsettableShape {
    var radius: CGFloat = 8
    private var inset: CGFloat = 0
    /// Kept, so that a change of material makes it another shape and it is drawn again.
    private let matte = Look.matte
    init(radius: CGFloat = 8) { self.radius = radius }

    func path(in rect: CGRect) -> Path {
        guard matte else { return Capsule().inset(by: inset).path(in: rect) }
        return RoundedRectangle(cornerRadius: radius, style: .continuous).inset(by: inset).path(in: rect)
    }
    func inset(by amount: CGFloat) -> Key {
        var key = self
        key.inset += amount
        return key
    }
}

/// The side of a key below its face. Pressed, the face goes down over it.
struct KeySide<S: Shape>: ViewModifier {
    let shape: S
    let down: Bool
    // Read, not handed in, so without this a change goes unseen.
    @ObservedObject private var look = Look.shared

    func body(content: Content) -> some View {
        if Look.matte {
            content.offset(y: down ? 2 : 0).background { shape.fill(Color.side).offset(y: 2) }
        } else {
            content
        }
    }
}

/// A quiet way to choose between the two.
struct FinishPicker: View {
    @ObservedObject private var look = Look.shared
    var body: some View {
        Picker("Material", selection: $look.finish) { ForEach(Finish.allCases) { Text($0.title).tag($0) } }
            .pickerStyle(.segmented).labelsHidden()
    }
}
