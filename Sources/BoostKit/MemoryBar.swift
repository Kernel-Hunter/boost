import SwiftUI

/// One part of installed memory.
struct MemSegment: Identifiable {
    enum Kind: String, CaseIterable { case app, wired, compressed, cached, free, other }
    let kind: Kind
    let bytes: UInt64
    var id: Kind { kind }

    var title: String { kind.rawValue.capitalized }

    var color: Color {
        switch kind {
        case .app:        return .brand
        case .wired:      return Look.current == .sky ? .mint1 : .sky1
        case .compressed: return Look.current == .amber ? .coral1 : .amber1
        case .cached:     return Look.current == .violet ? .rose1 : .violet1.opacity(0.75)
        case .free:       return .primary.opacity(0.10)
        case .other:      return .primary.opacity(0.28)
        }
    }

    var help: String {
        switch kind {
        case .app:        return "Memory your apps are working with"
        case .wired:      return "Held by macOS itself; it cannot be moved or compressed"
        case .compressed: return "Idle memory squeezed to take less room"
        case .cached:     return "Files kept in case they are needed again, given up when something else asks"
        case .free:       return "Not in use"
        case .other:      return "Held back by the system and not counted in any other part"
        }
    }
}

extension MemStats {
    /// The installed memory, split into parts that add up to all of it. The
    /// kernel's counts overlap, so cached is capped at what is left.
    var segments: [MemSegment] {
        let taken = min(used, total)
        let compressedShown = min(compressed, taken)
        let wiredShown = min(wired, taken - compressedShown)
        let cachedShown = min(cached, total - taken)
        let freeShown = min(free, total - taken - cachedShown)
        return [
            MemSegment(kind: .app, bytes: taken - compressedShown - wiredShown),
            MemSegment(kind: .wired, bytes: wiredShown),
            MemSegment(kind: .compressed, bytes: compressedShown),
            MemSegment(kind: .cached, bytes: cachedShown),
            MemSegment(kind: .free, bytes: freeShown),
            MemSegment(kind: .other, bytes: total - taken - cachedShown - freeShown),
        ]
    }
}

/// All of the Mac's memory as one bar, with what each colour means under it.
struct MemoryBar: View {
    let mem: MemStats
    var height: CGFloat = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            GeometryReader { geo in
                let gap: CGFloat = 2
                let parts = mem.segments.filter { $0.bytes > 0 }
                let room = geo.size.width - gap * CGFloat(max(parts.count - 1, 0))
                HStack(spacing: gap) {
                    ForEach(parts) { part in
                        part.color
                            .frame(width: max(0, room * CGFloat(part.bytes) / CGFloat(max(mem.total, 1))))
                            .help("\(part.title): \(fmtBytes(part.bytes)). \(part.help)")
                    }
                }
            }
            .frame(height: height)
            .clipShape(Capsule())

            // One line where there is room, two where there is not.
            ViewThatFits(in: .horizontal) {
                legend(mem.segments)
                VStack(alignment: .leading, spacing: 4) {
                    legend(Array(mem.segments.prefix(3)))
                    legend(Array(mem.segments.dropFirst(3)))
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Memory use")
        .accessibilityValue(mem.segments.map { "\($0.title) \(fmtBytes($0.bytes))" }
            .joined(separator: ", "))
    }

    private func legend(_ parts: [MemSegment]) -> some View {
        HStack(spacing: 16) {
            ForEach(parts.filter { $0.bytes > 0 }) { part in
                HStack(spacing: 4) {
                    Circle().fill(part.color).frame(width: 6, height: 6)
                    Text(part.title).foregroundStyle(.secondary)
                    Text(fmtBytes(part.bytes)).monospacedDigit()
                }
                .font(.system(size: 10))
                .lineLimit(1)
                .fixedSize()
                .help(part.help)
            }
        }
    }
}
