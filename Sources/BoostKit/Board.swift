import SwiftUI
import AppKit

extension Color {
    /// Orange that can be read as small text on white too.
    static let boardCaution = Color(nsColor: NSColor(name: nil) { look in
        look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(red: 0.96, green: 0.68, blue: 0.36, alpha: 1)
            : NSColor(red: 0.62, green: 0.33, blue: 0.02, alpha: 1)
    })
}

/// One thing on a board: a cache, a file, a model, a process.
struct BoardItem: Identifiable, Equatable {
    enum Picture: Equatable {
        case symbol(String)
        /// The icon macOS gives the file or app at this path.
        case file(String)
    }
    let id: String
    var name: String
    var detail: String
    var bytes: UInt64
    var picture: Picture
    /// Why to stop and think, in a few words. Nil when there is no reason to.
    var caution: String?
    /// Shown but not up for choosing, because something is using it.
    var locked = false
    var path: String?
    /// Its size is still being measured.
    var measuring = false
}

/// The tile and the row under the pointer light up together.
@MainActor
final class BoardPointer: ObservableObject { @Published var id: String? }

/// Every window under Disk Space, and the processes left running, share this:
/// a map where the size of a tile is the size of the thing, a list of the same
/// things below, and one bar with what you chose. Clicking works in both.
struct Board<Controls: View, Notice: View>: View {
    let title: String
    let subtitle: String
    let items: [BoardItem]
    var selection: Set<String> = []
    var color: Color = .brand
    var amount: (UInt64) -> String = fmtSize
    /// Clicking opens the thing instead of choosing it.
    var opens = false
    let click: (String) -> Void
    @ViewBuilder var controls: Controls
    @ViewBuilder var notice: Notice
    @StateObject private var pointer = BoardPointer()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.boostDisplay).monospacedDigit().kerning(-0.6).lineLimit(1)
                        Text(subtitle).font(.system(size: 12.5)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    controls
                }
                .padding(.horizontal, 6)
                notice
                if !Look.simple {
                    BoardMap(items: items, selection: selection, color: color, amount: amount, pointer: pointer, click: click)
                        .frame(height: items.count < 5 ? 180 : 270)
                }
                LazyVStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                        BoardRow(item: item, chosen: selection.contains(item.id), color: color, amount: amount,
                                 opens: opens, first: i == 0, pointer: pointer) { click(item.id) }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
                .boostSurface(cornerRadius: Radius.large)
            }
            .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 18)
        }
    }
}

extension Board where Notice == EmptyView {
    init(title: String, subtitle: String, items: [BoardItem], selection: Set<String> = [], color: Color = .brand,
         amount: @escaping (UInt64) -> String = fmtSize, opens: Bool = false, click: @escaping (String) -> Void,
         @ViewBuilder controls: () -> Controls) {
        self.init(title: title, subtitle: subtitle, items: items, selection: selection, color: color, amount: amount,
                  opens: opens, click: click, controls: controls, notice: { EmptyView() })
    }
}

struct BoardPicture: View {
    let picture: BoardItem.Picture
    let size: CGFloat

    var body: some View {
        switch picture {
        case .symbol(let name):
            Image(systemName: name).font(.system(size: size * 0.62, weight: .medium)).frame(width: size, height: size)
        case .file(let path):
            Image(nsImage: AppIconCache.icon(forPath: path)).resizable().frame(width: size, height: size)
        }
    }
}

private struct BoardMap: View {
    let items: [BoardItem]
    let selection: Set<String>
    let color: Color
    let amount: (UInt64) -> String
    @ObservedObject var pointer: BoardPointer
    let click: (String) -> Void
    private static let most = 24

    var body: some View {
        let sorted = items.filter { $0.bytes > 0 }.sorted { $0.bytes > $1.bytes }
        let shown = sorted.count > Self.most + 1 ? Array(sorted.prefix(Self.most)) : sorted
        let rest = sorted.dropFirst(shown.count).reduce(0) { $0 + $1.bytes }
        let sizes = shown.map(\.bytes) + (rest > 0 ? [rest] : [])
        // None so small that it cannot be hit.
        let least = Double(sizes.reduce(0, +)) / 70
        GeometryReader { geo in
            let tiles = SpaceMap.layout(sizes.map { max(Double($0), least) }, in: CGRect(origin: .zero, size: geo.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, item in
                    let rect = tiles[i].insetBy(dx: 2, dy: 2)
                    BoardTile(item: item, chosen: selection.contains(item.id), lit: pointer.id == item.id, color: color,
                              strength: 1 - Double(i) / Double(shown.count + 2), amount: amount(item.bytes), size: rect.size)
                        .frame(width: max(0, rect.width), height: max(0, rect.height))
                        .contentShape(Rectangle())
                        .onHover { inside in
                            if inside { pointer.id = item.id } else if pointer.id == item.id { pointer.id = nil }
                        }
                        .onTapGesture { if !item.locked { click(item.id) } }
                        .offset(x: rect.minX, y: rect.minY)
                }
                if rest > 0, let last = tiles.last {
                    let rect = last.insetBy(dx: 2, dy: 2)
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.06))
                        .overlay {
                            if rect.width > 60, rect.height > 24 {
                                Text("\(sorted.count - shown.count) more").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: rect.width, height: rect.height).offset(x: rect.minX, y: rect.minY)
                }
            }
        }
        .padding(-2)
        // The list below says the same in words.
        .accessibilityHidden(true)
    }
}

private struct BoardTile: View {
    let item: BoardItem
    let chosen: Bool
    let lit: Bool
    let color: Color
    let strength: Double
    let amount: String
    let size: CGSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let roomy = size.width > 74 && size.height > 34
        shape
            .fill(item.locked ? Color.primary.opacity(0.07) : color.opacity(chosen ? 1 : 0.20 + 0.36 * strength))
            .background(Color.paper.opacity(0.55), in: shape)
            .overlay(alignment: .topLeading) {
                if roomy {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.system(size: size.height > 90 && size.width > 150 ? 14 : 11.5, weight: .semibold))
                            .lineLimit(size.height > 70 ? 2 : 1)
                        if size.height > 48 {
                            Text(item.locked ? "In use, \(amount)" : amount)
                                .font(.system(size: size.height > 90 && size.width > 150 ? 13 : 11)).monospacedDigit().opacity(0.8)
                        }
                    }
                    .foregroundStyle(chosen ? Color.black : item.locked ? Color.secondary : Color.primary)
                    // The tick sits in the corner beside the name.
                    .padding(9).padding(.trailing, chosen ? 16 : 0)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if size.width > 110, size.height > 92 {
                    BoardPicture(picture: item.picture, size: min(44, size.height * 0.28))
                        .foregroundStyle(chosen ? Color.black.opacity(0.7) : color).padding(10)
                } else if !roomy, min(size.width, size.height) > 24 {
                    BoardPicture(picture: item.picture, size: 18)
                        .foregroundStyle(chosen ? Color.black : color)
                        .frame(width: size.width, height: size.height)
                }
            }
            .overlay(alignment: .topTrailing) {
                if chosen, roomy {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.black).padding(8)
                }
            }
            .overlay(shape.strokeBorder(lit && !item.locked ? Color.primary.opacity(0.55) : Color.white.opacity(0.06), lineWidth: lit ? 1.5 : 1))
            .clipShape(shape)
            .boostAnimation(.easeOut(duration: 0.16), value: chosen)
            .help("\(item.name), \(amount)")
    }
}

private struct BoardRow: View {
    let item: BoardItem
    let chosen: Bool
    let color: Color
    let amount: (UInt64) -> String
    let opens: Bool
    let first: Bool
    @ObservedObject var pointer: BoardPointer
    let click: () -> Void

    var body: some View {
        Button(action: click) {
            HStack(spacing: 12) {
                if !opens {
                    Image(systemName: item.locked ? "lock.fill" : chosen ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: item.locked ? 11 : 16)).foregroundStyle(chosen ? color : Color.secondary.opacity(0.7))
                        .frame(width: 18)
                }
                BoardPicture(picture: item.picture, size: 26).foregroundStyle(item.locked ? Color.secondary : color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    Text(item.detail).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                    if let caution = item.caution {
                        Text(caution).font(.system(size: 11.5)).foregroundStyle(Color.boardCaution).lineLimit(2).multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 16)
                Text(item.measuring ? "…" : amount(item.bytes)).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(item.locked ? .secondary : .primary).frame(minWidth: 68, alignment: .trailing)
                if opens { Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.tertiary) }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(chosen ? color.opacity(0.13) : Color.primary.opacity(pointer.id == item.id ? 0.05 : 0))
            .overlay(alignment: .top) { if !first { Divider().opacity(0.4).padding(.leading, opens ? 52 : 82) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(item.locked)
        .onHover { inside in
            if inside { pointer.id = item.id } else if pointer.id == item.id { pointer.id = nil }
        }
        .contextMenu {
            if let path = item.path {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
                Button("Copy Path") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(path, forType: .string)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name)
        .accessibilityValue([amount(item.bytes), item.locked ? "in use" : nil, item.caution].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(item.detail)
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }
}

/// The foot of a board: ways to choose on the left, what you chose and the
/// button that acts on it at the right.
struct BoardBar<Choices: View>: View {
    let chosen: String?
    let hint: String
    let action: String
    var symbol = "trash"
    var busy = false
    let go: () -> Void
    @ViewBuilder var choices: Choices

    var body: some View {
        FloatingBar {
            choices
            Spacer(minLength: 8)
            InfoPill { Text(chosen ?? hint).font(.system(size: 12, weight: chosen == nil ? .regular : .semibold)).monospacedDigit()
                .foregroundStyle(chosen == nil ? .secondary : .primary).lineLimit(1) }
            Button(action: go) {
                HStack(spacing: 7) {
                    if busy { ProgressView().controlSize(.small) } else { Image(systemName: symbol) }
                    Text(action).fontWeight(.semibold)
                }
                .frame(minWidth: 118)
            }
            .boostProminentButton().controlSize(.large)
            .disabled(chosen == nil || busy)
        }
    }
}

/// A round "look again" button.
struct RescanButton: View {
    let busy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if busy { ProgressView().controlSize(.mini) } else { Image(systemName: "arrow.clockwise") }
                Text("Scan Again")
            }
        }
        .boostButton().disabled(busy)
    }
}

struct BoardWaiting: View {
    let text: String

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text(text).font(.system(size: 13)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
