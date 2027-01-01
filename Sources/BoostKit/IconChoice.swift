import SwiftUI
import AppKit

/// The app icons to choose from. Drawn by Scripts/icon/make.sh.
///
/// Each comes by itself, and on a light and a dark tile. The choice shows in the
/// Dock and the app switcher while the app runs, and `FileIcon` gives it to the app
/// in Applications, so it stays when the app is closed.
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

    /// As the Dock should show it now, in the style chosen in System Settings.
    func dockPicture(on background: IconBackground) -> NSImage? {
        let style = UserDefaults.standard.string(forKey: "AppleIconAppearanceTheme")
        let dark = Self.isDark(style: style, appearance: UserDefaults.standard.string(forKey: "AppleInterfaceStyle"))
        guard let picture = background.isDark(mac: dark).map({ picture(dark: $0) }) ?? free else { return nil }
        return Self.isGrey(style: style) ? Self.grey(picture) ?? picture : picture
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
    /// The object by itself, a little larger than a tile, as it has no edge of its own.
    private var free: NSImage? {
        guard let object = cutout?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: 512, height: 512, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(object, in: CGRect(x: 32, y: 32, width: 448, height: 448))
        return context.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: 512, height: 512)) }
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

/// What is behind the icon in the Dock.
enum IconBackground: String, CaseIterable, Identifiable {
    case none, automatic, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .none:      return "None"
        case .automatic: return "Match Mac"
        case .light:     return "Light"
        case .dark:      return "Dark"
        }
    }

    /// Whether the tile is the dark one, or nil without a tile.
    func isDark(mac: Bool) -> Bool? {
        switch self {
        case .none:      return nil
        case .automatic: return mac
        case .light:     return false
        case .dark:      return true
        }
    }

    static func stored(_ name: String?) -> IconBackground { name.flatMap(IconBackground.init(rawValue:)) ?? .none }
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

/// The icon of the app in Applications, which the Dock shows while the app is closed.
///
/// macOS puts a tile behind every icon an app is built with, and behind none that was
/// given to it in Finder's Get Info. So this does what Get Info does. It adds a file
/// beside `Contents` and changes nothing that is signed. An update brings a new app
/// without it, and the next start gives it again.
enum FileIcon {
    /// Gives `app` this icon, or its own back with nil. Does nothing when it has it already.
    /// - Returns: whether anything was written.
    @discardableResult
    static func give(_ picture: NSImage?, named name: String, to app: URL, store: UserDefaults = .standard) -> Bool {
        guard app.pathExtension == "app" else { return false }
        let given = FileManager.default.fileExists(atPath: app.appending(path: "Icon\r").path)
        guard picture == nil ? given : !given || store.string(forKey: "fileIcon") != name,
              FileManager.default.isWritableFile(atPath: app.path),
              NSWorkspace.shared.setIcon(picture, forFile: app.path) else { return false }
        store.set(picture == nil ? nil : name, forKey: "fileIcon")
        // The Dock remembers the one before. DockTile.m shows this one instead.
        NSWorkspace.shared.noteFileSystemChanged(app.path)
        if let id = Bundle(url: app)?.bundleIdentifier {
            DistributedNotificationCenter.default().postNotificationName(.init(id + ".icon"), object: nil, userInfo: nil, deliverImmediately: true)
        }
        return true
    }
}

struct IconPicker: View {
    @ObservedObject private var look = Look.shared

    var body: some View {
        VStack(alignment: .trailing, spacing: 12) {
            HStack(spacing: 10) {
                Text("Background").font(.system(size: 11)).foregroundStyle(.secondary)
                Picker("Background", selection: $look.iconBackground) {
                    ForEach(IconBackground.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            icons
        }
    }

    private var icons: some View {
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
    @ObservedObject private var look = Look.shared
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: pick) {
            VStack(spacing: 3) {
                let tile = look.iconBackground.isDark(mac: scheme == .dark)
                if let picture = tile.map({ choice.picture(dark: $0) }) ?? choice.cutout {
                    Image(nsImage: picture).resizable().interpolation(.high)
                        .padding(tile == nil ? 6 : 0).frame(width: 64, height: 64)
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
