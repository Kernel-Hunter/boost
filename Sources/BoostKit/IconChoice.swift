import SwiftUI
import AppKit

/// The app icons to choose from. Drawn by Scripts/icon/make.sh.
///
/// Each comes light and dark, and follows the Mac. The usual one is a layered
/// icon that macOS draws itself, clear and tinted too. Another choice shows in
/// the Dock and the app switcher while the app runs, and the file in
/// Applications keeps the usual one: writing another icon into the app would
/// break its signature, and with it updates and permissions.
enum IconChoice: String, CaseIterable, Identifiable {
    case mint, ocean, star, sunset, dusk, loop, triangle, square, crown, flower, bolt
    var id: String { rawValue }

    var title: String {
        switch self {
        case .star:     return "Star"
        case .sunset:   return "Sunset"
        case .dusk:     return "Dusk"
        case .ocean:    return "Ocean"
        case .mint:     return "Mint"
        case .loop:     return "Loop"
        case .triangle: return "Triangle"
        case .square:   return "Square"
        case .crown:    return "Crown"
        case .flower:   return "Flower"
        case .bolt:     return "Bolt"
        }
    }

    /// The icon the app comes with.
    static func standard(edition: String = Edition.name) -> IconChoice { edition == "Boost" ? .mint : .ocean }

    static func stored(_ name: String?, edition: String = Edition.name) -> IconChoice {
        // Light and dark stars were two icons once.
        name == "starDark" ? .star : name.flatMap(IconChoice.init(rawValue:)) ?? standard(edition: edition)
    }

    func picture(dark: Bool) -> NSImage? { Self.load("\(rawValue)\(dark ? "-dark" : "").heic") }

    /// Whether icons are dark now. The icon style in System Settings may say so
    /// by itself (`RegularDark`, `ClearLight`). Otherwise the appearance does,
    /// that of the Mac: the window may have been given another one.
    static func isDark(style: String?, appearance: String?) -> Bool {
        if let style, style.hasSuffix("Dark") || style.hasSuffix("Light") { return style.hasSuffix("Dark") }
        return appearance == "Dark"
    }
    /// The clear and tinted styles take the colours out of every icon.
    static func isGrey(style: String?) -> Bool { style.map { $0.hasPrefix("Clear") || $0.hasPrefix("Tinted") } ?? false }

    /// As the Dock would show it now, in the style chosen in System Settings.
    var dockPicture: NSImage? {
        let style = UserDefaults.standard.string(forKey: "AppleIconAppearanceTheme")
        let dark = Self.isDark(style: style, appearance: UserDefaults.standard.string(forKey: "AppleInterfaceStyle"))
        guard let picture = picture(dark: dark), Self.isGrey(style: style) else { return picture(dark: dark) }
        return Self.grey(picture) ?? picture
    }

    static func grey(_ picture: NSImage) -> NSImage? {
        guard let image = picture.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let box = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.draw(image, in: box)
        context.setBlendMode(.saturation)
        context.clip(to: box, mask: image)
        context.setFillColor(CGColor(gray: 0.5, alpha: 1))
        context.fill(box)
        return context.makeImage().map { NSImage(cgImage: $0, size: picture.size) }
    }
    /// The object without its tile.
    var cutout: NSImage? { Self.load("\(rawValue)-cut.heic") }

    /// The star in one colour, which macOS tints to suit the menu bar.
    static let menuBarMark: NSImage? = {
        guard let mark = load("menubar.png") else { return nil }
        mark.size = NSSize(width: 17, height: 17)
        mark.isTemplate = true
        return mark
    }()

    nonisolated(unsafe) private static let loaded = NSCache<NSString, NSImage>()

    private static func load(_ file: String) -> NSImage? {
        if let image = loaded.object(forKey: file as NSString) { return image }
        var folders = [Bundle.main.resourceURL].compactMap { $0 }
        #if DEBUG
        folders.append(URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../Resources").standardizedFileURL)
        #endif
        guard let image = folders.lazy.compactMap({ NSImage(contentsOf: $0.appending(path: "AppIcons/\(file)")) }).first else { return nil }
        loaded.setObject(image, forKey: file as NSString)
        return image
    }
}

/// The chosen icon without its tile, for inside a window. On the tile it
/// looked like a sticker, and the dark tile was lost on a dark sidebar.
struct AppMark: View {
    @ObservedObject private var look = Look.shared
    @Environment(\.colorScheme) private var scheme
    var size: CGFloat = 34

    var body: some View {
        if let picture = look.icon.cutout {
            Image(nsImage: picture).resizable().interpolation(.high)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(scheme == .dark ? 0.5 : 0.22), radius: 4, y: 2)
                .accessibilityHidden(true)
        }
    }
}

struct IconPicker: View {
    @ObservedObject private var look = Look.shared

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(84), spacing: 10), count: 3), spacing: 12) {
            ForEach(IconChoice.allCases) { choice in
                IconTile(choice: choice, on: look.icon == choice) { look.icon = choice }
            }
        }
        .fixedSize()
    }
}

private struct IconTile: View {
    let choice: IconChoice
    let on: Bool
    let pick: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: pick) {
            VStack(spacing: 3) {
                if let picture = choice.picture(dark: scheme == .dark) {
                    Image(nsImage: picture).resizable().interpolation(.high).frame(width: 64, height: 64)
                        .padding(2)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(on ? 0.10 : 0)))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.primary.opacity(on ? 0.95 : 0), lineWidth: 2))
                }
                Text(choice.title).font(.system(size: 11, weight: on ? .semibold : .regular))
            }
            .frame(width: 84)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(choice.title) icon")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
