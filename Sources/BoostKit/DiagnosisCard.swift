import SwiftUI

extension Diagnosis.Fix {
    /// The button says what happens, and to which app.
    var label: String {
        switch self {
        case .quit(_, let name):  return "Quit \(Self.short(name))"
        case .pause(_, let name): return "Pause \(Self.short(name))"
        case .freeMemory:         return "Free Memory"
        case .strays:             return "Review"
        case .disk:               return "Make Room"
        }
    }

    /// Some programs go by their whole command line, and a button is as wide as
    /// what it says.
    static func short(_ name: String) -> String {
        name.count <= 24 ? name : name.prefix(23).trimmingCharacters(in: .whitespaces) + "…"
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
        engine.findings.contains(where: \.serious) ? (engine.mem.level == .tight ? .coral1 : .amber1) : .brand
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
                Text(Diagnosis.headline(found)).lineLimit(2)
                    .font(.system(size: 15, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }

            ForEach(Array(found.enumerated()), id: \.element.id) { index, finding in
                row(finding, leads: index == 0 && finding.serious)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .boostSurface(cornerRadius: Radius.large)
        // For a cause that comes or goes. The figures in the text change at every
        // reading, and moving for those kept the whole window drawing.
        .boostAnimation(.spring(duration: 0.35, bounce: 0), value: found.map(\.id))
    }

    /// The headline already says what the leading cause is, so its row only
    /// explains it.
    func row(_ finding: Diagnosis.Finding, leads: Bool) -> some View {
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
                if !leads { Text(finding.title).lineLimit(2).font(.system(size: 12, weight: .medium)) }
                Text(finding.detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(4)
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

}

extension Engine {
    var heat: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal:  return "Running cool"
        case .fair:     return "Running warm"
        case .serious:  return "Running hot"
        case .critical: return "Very hot"
        @unknown default: return "Heat unknown"
        }
    }
}
