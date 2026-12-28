import SwiftUI

extension Diagnosis.Fix {
    /// The button says what happens, and to which app.
    var label: String {
        switch self {
        case .quit(_, let name):  return "Quit \(name)"
        case .pause(_, let name): return "Pause \(name)"
        case .freeMemory:         return "Free Memory"
        case .strays:             return "Review"
        case .disk:               return "Make Room"
        }
    }

    var help: String {
        switch self {
        case .quit:       return "Asks it to quit, so it can still offer to save your work"
        case .pause:      return "Freezes it at zero CPU and keeps its state. Resume any time."
        case .freeMemory: return "Reclaims idle memory without closing anything"
        case .strays:     return "Shows them. Nothing is quit until you pick it."
        case .disk:       return "Shows what can safely go"
        }
    }
}

/// The answer to "why is my Mac slow?", with a way to fix each cause.
struct DiagnosisCard: View {
    @ObservedObject var engine: Engine

    private var tint: Color {
        engine.findings.contains(where: \.serious) ? (engine.mem.level == .tight ? .red : .orange) : .green
    }

    var body: some View {
        let found = engine.findings
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: found.first?.serious == true ? "exclamationmark" : "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(tint)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 26, height: 26)
                    .background(tint.opacity(0.16), in: Circle())
                    .accessibilityHidden(true)
                Text(Diagnosis.headline(found))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }

            ForEach(Array(found.prefix(3).enumerated()), id: \.element.id) { index, finding in
                row(finding, leads: index == 0 && finding.serious)
            }
            Spacer(minLength: 0)
            if found.count < 2 { vitals }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .boostSurface(cornerRadius: Radius.large)
        .boostAnimation(.spring(duration: 0.35, bounce: 0), value: found)
        .task {
            while !Task.isCancelled {
                await StrayEngine.shared.scan()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    /// The headline already says what the leading cause is, so its row only
    /// explains it.
    private func row(_ finding: Diagnosis.Finding, leads: Bool) -> some View {
        HStack(alignment: .center, spacing: 10) {
            if leads {
                Color.clear.frame(width: 26, height: 1)
            } else {
                Image(systemName: finding.symbol)
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .frame(width: 26)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                if !leads { Text(finding.title).font(.system(size: 12, weight: .medium)) }
                Text(finding.detail).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let fix = finding.fix {
                Button(fix.label) { engine.apply(fix) }
                    .boostButton().controlSize(.small)
                    .lineLimit(1).fixedSize()
                    .help(fix.help)
                    .disabled(engine.busy != nil && fix == .freeMemory)
            }
        }
        .transition(.opacity)
    }

    /// What was checked, so "nothing is wrong" comes with its reasons.
    private var vitals: some View {
        HStack(alignment: .top, spacing: 12) {
            vital("Biggest app", biggest.map { fmtBytes($0.rssBytes) } ?? "None", help: biggest?.name)
            vital("Processor", "\(processor)%", help: "Share of all cores in use by apps")
            vital("Disk", engine.diskSpace.map { "\($0.free / 1_073_741_824) GB free" } ?? "Unknown")
            vital("Heat", heat)
        }
    }

    private func vital(_ name: String, _ value: String, help: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit()
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(help ?? "")
        .accessibilityElement(children: .combine)
    }

    private var biggest: Item? {
        engine.items.filter { !$0.isProtected && $0.category != .system }.max { $0.rssBytes < $1.rssBytes }
    }

    private var processor: Int {
        let cores = Double(max(1, ProcessInfo.processInfo.activeProcessorCount))
        return min(100, Int(engine.items.reduce(0) { $0 + $1.cpu } / cores))
    }

    private var heat: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal:  return "Normal"
        case .fair:     return "Warm"
        case .serious:  return "Hot"
        case .critical: return "Very hot"
        @unknown default: return "Unknown"
        }
    }
}
