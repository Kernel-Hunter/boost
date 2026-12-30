import SwiftUI

// How much is on screen. Full is Boost's own layout and the usual choice.
// Simple has the same screens and does the same things, with one figure where
// Full has five and no charts, maps, counts or rows for what is locked.

public enum Detail: String, CaseIterable, Identifiable, Sendable {
    case full, simple
    public var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

extension Look {
    /// For drawing code, which reads it from anywhere.
    public nonisolated static var simple: Bool { currentDetail == .simple }
}

struct DetailPicker: View {
    @ObservedObject private var look = Look.shared
    var body: some View {
        Picker("View", selection: $look.detail) { ForEach(Detail.allCases) { Text($0.title).tag($0) } }
            .pickerStyle(.segmented).labelsHidden()
    }
}

/// One figure, what it is, and one line that shows how full.
struct SimpleFigure: View {
    let value: String
    let about: String
    let share: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(value).font(.system(size: 40, weight: .bold)).monospacedDigit().kerning(-1)
                Text(about).font(.system(size: 14)).foregroundStyle(.secondary).monospacedDigit()
            }
            .lineLimit(1)
            GeometryReader { geo in
                Capsule().fill(Color.primary.opacity(0.1))
                    .overlay(alignment: .leading) {
                        Capsule().fill(color).frame(width: max(8, geo.size.width * min(1, max(0, share))))
                    }
            }
            .frame(height: 8).accessibilityHidden(true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .boostSurface(cornerRadius: Radius.large)
        .accessibilityElement(children: .combine)
    }
}

/// Memory in the simple view: how full it is, and what is wrong if anything is.
struct SimpleMemoryTop: View {
    @ObservedObject var engine: Engine

    var body: some View {
        let mem = engine.mem
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Memory").font(.boostDisplay).kerning(-0.6)
                Text(mem.statusText).font(.system(size: 13)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4).padding(.bottom, 2)
            SimpleFigure(value: "\(percent(mem.pressure))%", about: "\(fmtBytes(mem.used)) of \(mem.total >> 30) GB in use",
                         share: mem.pressure, color: mem.level == .easy ? .brand : mem.level.color)
            if engine.purgeOnBoost {
                Text("Free Memory asks for your password").font(.system(size: 12)).foregroundStyle(Color.boardCaution).padding(.horizontal, 4)
            }
            if !engine.findings.isEmpty { DiagnosisCard(engine: engine) }
        }
        .padding(.horizontal, 18).padding(.top, 18)
        .containerRelativeFrame(.horizontal, alignment: .leading)
        .task {
            // One of the causes it can name is what was left running.
            while !Task.isCancelled {
                await StrayEngine.shared.scan()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}
