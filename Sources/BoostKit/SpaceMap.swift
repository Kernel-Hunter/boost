import Foundation

/// One thing on the disk, as the space map draws it.
public struct SpaceItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let bytes: UInt64

    public init(id: String, name: String, bytes: UInt64) {
        self.id = id
        self.name = name
        self.bytes = bytes
    }
}

/// Lays things out so that a tile's area is its size on disk.
enum SpaceMap {

    /// Squarified treemap (Bruls, Huizing, van Wijk). Answers in the order
    /// given; works best largest first.
    static func layout(_ values: [Double], in area: CGRect) -> [CGRect] {
        let total = values.reduce(0, +)
        guard total > 0, area.width > 0, area.height > 0 else {
            return values.map { _ in CGRect(origin: area.origin, size: .zero) }
        }
        let scale = area.width * area.height / total
        let areas = values.map { $0 * scale }
        var out: [CGRect] = []
        var free = area
        var start = 0

        while start < areas.count {
            let side = min(free.width, free.height)
            var end = start + 1
            var sum = areas[start]
            var worst = Self.worst(areas[start..<end], sum: sum, side: side)
            while end < areas.count {
                let next = Self.worst(areas[start...end], sum: sum + areas[end], side: side)
                if next > worst { break }
                sum += areas[end]
                worst = next
                end += 1
            }
            let thickness = side > 0 ? sum / side : 0
            var offset = 0.0
            for a in areas[start..<end] {
                let length = thickness > 0 ? a / thickness : 0
                out.append(free.width >= free.height
                    ? CGRect(x: free.minX, y: free.minY + offset, width: thickness, height: length)
                    : CGRect(x: free.minX + offset, y: free.minY, width: length, height: thickness))
                offset += length
            }
            if free.width >= free.height {
                free = CGRect(x: free.minX + thickness, y: free.minY,
                              width: max(0, free.width - thickness), height: free.height)
            } else {
                free = CGRect(x: free.minX, y: free.minY + thickness,
                              width: free.width, height: max(0, free.height - thickness))
            }
            start = end
        }
        // A single tile is the whole area exactly, not within rounding.
        return values.count == 1 ? [area] : out
    }

    /// The longest side against the shortest, for the worst tile in a row.
    private static func worst(_ row: ArraySlice<Double>, sum: Double, side: Double) -> Double {
        guard let largest = row.max(), let smallest = row.min(), smallest > 0, sum > 0 else { return .infinity }
        let s = side * side, t = sum * sum
        return max(s * largest / t, t / (s * smallest))
    }

    /// The biggest `keep`, and one tile for all the rest.
    static func gather(_ items: [SpaceItem], keep: Int) -> [SpaceItem] {
        let sorted = items.filter { $0.bytes > 0 }.sorted { $0.bytes > $1.bytes }
        guard sorted.count > keep + 1 else { return sorted }
        let rest = sorted.dropFirst(keep)
        return sorted.prefix(keep) + [SpaceItem(id: "rest", name: "\(rest.count) more",
                                                bytes: rest.reduce(0) { $0 + $1.bytes })]
    }
}
