import SwiftUI

/// A single on/off value a view can own without @State (see CONTRIBUTING).
final class Flag: ObservableObject { @Published var on = false }

/// Remembered across launches, like the selected tab.
final class HistoryRangeSelection: ObservableObject {
    @Published var range: HistoryRange {
        didSet { UserDefaults.standard.set(range.rawValue, forKey: "historyRange") }
    }
    init() {
        let saved = UserDefaults.standard.string(forKey: "historyRange") ?? ""
        range = HistoryRange(rawValue: saved) ?? .day
    }
}

/// Memory pressure over the last two hours, a day or a week, with the worst
/// moment named and every stretch where the Mac started swapping marked.
struct HistoryCard: View {
    let history: LongHistory
    /// The figure of this second. The history has one a minute, so without it a
    /// new high would be above its own peak.
    var live: Double = 0
    @StateObject private var selection = HistoryRangeSelection()
    @ObservedObject private var login = LoginItemModel.shared

    /// How much of the week Boost has actually seen. A Mac that quits Boost
    /// every evening never fills the chart, so a short span is the moment to
    /// say why and offer the fix.
    nonisolated static func showsLoginHint(span: TimeInterval, loginEnabled: Bool) -> Bool {
        !loginEnabled && span < 6 * 3600
    }

    var body: some View {
        let now = Date()
        let range = selection.range
        let points = history.points(for: range, now: now)

        Panel(symbol: "waveform.path.ecg", title: "Trend", subtitle: history.peak(in: range, now: now).map { "Peak \(percent(max($0.pressure, live)))%" } ?? "How full it was", tint: .brand) {
            HStack(spacing: 2) {
                ForEach(HistoryRange.allCases) { r in
                    Button(r.title) { selection.range = r }
                        .buttonStyle(.plain).font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(r == range ? Color.paper : Color.secondary)
                        .frame(width: 34, height: 22)
                        .background(r == range ? Color.ink : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .contentShape(Rectangle())
                        .accessibilityAddTraits(r == range ? .isSelected : [])
                }
            }
            .padding(2).background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        } content: { VStack(alignment: .leading, spacing: 6) {
            if points.count >= 3 {
                HistoryChart(points: points, range: range, now: now)
                    .frame(minHeight: 52, maxHeight: .infinity)
                    .help(summary(range: range, now: now))
                HStack {
                    Text(range.axisLabel)
                    Spacer()
                    Text("now")
                }
                .font(.system(size: 10, design: .monospaced)).padding(.leading, HistoryChart.axis)
                .foregroundStyle(.secondary)
            } else {
                Text("\(Edition.name) takes a reading a minute. The chart starts after a few.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }

            if Self.showsLoginHint(span: recordedSpan(now: now), loginEnabled: login.enabled) {
                HStack(spacing: 8) {
                    Text("\(Edition.name) only records while it is open.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Button("Start at login") { login.set(true) }
                        .boostButton().controlSize(.small)
                    if let problem = login.problem {
                        Text(problem).font(.system(size: 10)).foregroundStyle(.orange)
                    }
                }
            }
        }
        }
    }

    private func recordedSpan(now: Date) -> TimeInterval {
        guard let first = history.points(for: .week, now: now).first else { return 0 }
        return now.timeIntervalSince(first.date)
    }

    private func summary(range: HistoryRange, now: Date) -> String {
        var parts: [String] = []
        if let peak = history.peak(in: range, now: now) {
            let when = peak.at.formatted(date: range == .week ? .abbreviated : .omitted, time: .shortened)
            parts.append("Peak \(percent(peak.pressure))% at \(when)")
        }
        if let average = history.average(in: range, now: now) {
            parts.append("Average \(percent(average))%")
        }
        let swaps = history.swapEpisodes(in: range, now: now)
        if swaps > 0 { parts.append("Swap appeared \(swaps) \(swaps == 1 ? "time" : "times")") }
        return parts.joined(separator: "  ·  ")
    }
}

/// Hand-drawn like the sparkline: one series, a few guide lines, no framework.
/// Time runs left to right across the whole window, so a Mac that has only
/// been watched for an hour shows an hour on the right and nothing on the left
/// instead of stretching it to look like a day.
struct HistoryChart: View {
    let points: [ChartPoint]
    let range: HistoryRange
    let now: Date

    static let slots = 24
    /// Room for the scale on the left.
    static let axis: CGFloat = 34

    /// The highest reading of each slice, so the tallest bar is the peak.
    nonisolated static func bars(_ points: [ChartPoint], start: Date, range: HistoryRange) -> [(slot: Int, pressure: Double)] {
        let slots = 24
        var top: [Int: Double] = [:]
        for p in points {
            let slot = Int(p.date.timeIntervalSince(start) / range.seconds * Double(slots))
            guard (0...slots).contains(slot) else { continue }
            top[min(slot, slots - 1), default: 0] = max(top[min(slot, slots - 1)] ?? 0, p.pressure)
        }
        return top.map { ($0.key, min(1, max(0, $0.value))) }.sorted { $0.slot < $1.slot }
    }

    var body: some View {
        Canvas { context, size in
            let w = size.width - Self.axis, h = size.height - 12
            for level in [0, 0.25, 0.5, 0.75, 1] {
                let y = 6 + h - CGFloat(level) * h
                let mark = context.resolve(Text("\(Int(level * 100))%").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(.secondary))
                context.draw(mark, at: CGPoint(x: Self.axis - 7, y: y), anchor: .trailing)
                context.fill(Path(CGRect(x: Self.axis, y: y - 0.5, width: w, height: 1)), with: .color(.primary.opacity(level == 0 ? 0.2 : 0.09)))
            }
            // One bar for each slice of time. No bar where Boost was closed.
            let step = w / CGFloat(Self.slots)
            for bar in Self.bars(points, start: now.addingTimeInterval(-range.seconds), range: range) {
                let tall = max(3, h * bar.pressure), wide = max(2, step * 0.66)
                let color = bar.pressure > 0.9 ? Color.coral1 : bar.pressure > 0.8 ? Color.amber1 : Color.brand
                let box = CGRect(x: Self.axis + (CGFloat(bar.slot) + 0.5) * step - wide / 2, y: 6 + h - tall, width: wide, height: tall)
                context.fill(Path(roundedRect: box, cornerRadii: RectangleCornerRadii(topLeading: 3, topTrailing: 3)),
                             with: .linearGradient(Gradient(colors: [color, color.opacity(0.35)]), startPoint: CGPoint(x: 0, y: box.minY), endPoint: CGPoint(x: 0, y: box.maxY)))
            }
        }
        .accessibilityLabel("Memory pressure history")
    }
}
