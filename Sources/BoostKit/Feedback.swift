import SwiftUI

/// Telling the people who make Boost what is wrong, missing or good.
@MainActor
final class Feedback: ObservableObject {
    static let shared = Feedback()

    enum Kind: String, CaseIterable, Identifiable, Sendable {
        case problem, idea, praise
        var id: String { rawValue }
        var title: String {
            switch self {
            case .problem: return "Problem"
            case .idea:    return "Idea"
            case .praise:  return "I like it"
            }
        }
        var ask: String {
            switch self {
            case .problem: return "What happened, and what did you expect?"
            case .idea:    return "What should \(Edition.name) do?"
            case .praise:  return "What works well for you?"
            }
        }
    }

    static let subjects = ["Everything", "The new look", "Memory", "Left Running", "Disk Space", "Menu bar", "Settings", "Boost Pro screens"]

    @Published var kind = Kind.problem
    @Published var about = "Everything"
    @Published var text = ""
    @Published var withDetails = true
    @Published var sent = false
    @Published var open = false

    func show(_ kind: Kind = .problem, about: String = "Everything") {
        self.kind = kind
        self.about = about
        sent = false
        open = true
    }

    /// Everything that would go along, so it can be read first.
    var details: String {
        var model = [CChar](repeating: 0, count: 64), size = 64
        sysctlbyname("hw.model", &model, &size, nil, 0)
        let mac = String(decoding: model.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        let os = ProcessInfo.processInfo.operatingSystemVersion
        var out = "\(Edition.name) \(Problems.version), macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion), \(mac), "
            + "\(ProcessInfo.processInfo.physicalMemory >> 30) GB, \(Look.shared.theme.title) \(Look.shared.accent.title) \(Look.shared.appearance.title) \(Look.shared.finish.title) \(Look.shared.detail.title)"
        let recent = Problems.list.all().filter { $0.kind != .feedback }.suffix(3)
        for problem in recent {
            out += "\n\n\(problem.kind.rawValue.capitalized), \(problem.at.formatted(date: .abbreviated, time: .shortened)), version \(problem.version)\n\(problem.what)"
        }
        return out
    }

    /// A new issue on GitHub with the form filled in. The person still sees it
    /// there and presses the last button.
    nonisolated static func link(kind: Kind, about: String, text: String, details: String?) -> URL {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let first = text.split(separator: "\n").first.map(String.init) ?? ""
        func build(_ body: String) -> URL {
            var parts = URLComponents(string: "https://github.com/Kernel-Hunter/boost/issues/new")!
            parts.queryItems = [URLQueryItem(name: "title", value: "[\(kind.title)] \(about): \(first.prefix(60))"),
                                URLQueryItem(name: "body", value: body)]
            return parts.url!
        }
        var body = text + (details.map { "\n\n```\n\($0)\n```" } ?? "")
        while build(body).absoluteString.count >= 7500 { body = String(body.prefix(body.count * 4 / 5)) }
        return build(body)
    }

    func send() {
        let note = "[\(kind.title)] \(about): \(text)"
        Task.detached { Problems.list.add(Problem(kind: .feedback, at: Date(), version: Problems.version, what: note)) }
        NSWorkspace.shared.open(Self.link(kind: kind, about: about, text: text, details: withDetails ? details : nil))
        text = ""
        sent = true
    }
}

struct FeedbackSheet: View {
    @ObservedObject private var feedback = Feedback.shared
    @StateObject private var showing = Flag()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Tell us").font(.boostTitle).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Close") { feedback.open = false }.boostButton().keyboardShortcut(.cancelAction)
            }
            if feedback.sent {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your browser has it now").font(.system(size: 15, weight: .semibold))
                    Text("GitHub shows what you wrote. Press Create there to send it. Everyone can read it, and you need a free GitHub account.")
                        .font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button("Write Another") { feedback.sent = false }.boostButton().padding(.top, 6)
                }
                .frame(maxWidth: .infinity, minHeight: 160, alignment: .topLeading)
            } else {
                form
            }
        }
        .padding(22).frame(width: 460)
        .background(Color.card)
    }

    @ViewBuilder private var form: some View {
        Picker("Kind", selection: $feedback.kind) { ForEach(Feedback.Kind.allCases) { Text($0.title).tag($0) } }
            .pickerStyle(.segmented).labelsHidden()
        Picker("About", selection: $feedback.about) { ForEach(Feedback.subjects, id: \.self) { Text($0).tag($0) } }
            .fixedSize()
        VStack(alignment: .leading, spacing: 6) {
            Text(feedback.kind.ask).font(.system(size: 12, weight: .medium))
            TextEditor(text: $feedback.text).font(.system(size: 13)).scrollContentBackground(.hidden)
                .padding(8).frame(height: 120)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.small, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 1))
                .accessibilityLabel(feedback.kind.ask)
        }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Toggle("Add details about this Mac and recent crashes", isOn: $feedback.withDetails).font(.system(size: 12))
                Spacer()
                Button(showing.on ? "Hide" : "Show") { showing.on.toggle() }.buttonStyle(QuietButtonStyle()).font(.system(size: 12))
            }
            if showing.on {
                ScrollView {
                    Text(feedback.details).font(.system(size: 10.5, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                }
                .frame(height: 96)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
            }
        }
        HStack {
            Text("Opens GitHub in your browser with this filled in. It is public once you press Create there.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Continue on GitHub") { feedback.send() }.boostProminentButton()
                .disabled(feedback.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

/// One line at the top of the first screen: after a crash, or once after the
/// look changed. Both go away for good with one click.
struct FeedbackCard: View {
    @ObservedObject private var problems = Problems.shared
    @ObservedObject private var reports = Reports.shared
    @ObservedObject private var share = ShareAsk.shared
    @AppStorage("askedAboutLook") private var asked = false

    var body: some View {
        if reports.mustTell {
            line("ladybug", "\(Edition.name) reports its own faults", "After a crash, a freeze or a figure that cannot be true, it sends what broke, its version and your Mac's model. No name, files or apps.") {
                Button("Turn Off") { reports.on = false; reports.told = true }.boostButton()
                Button("OK") { reports.told = true }.boostProminentButton()
            }
            .onDisappear { reports.told = true }
        } else if problems.fresh != nil, !reports.working {
            line("exclamationmark.bubble", "\(Edition.name) closed unexpectedly last time",
                 "What macOS wrote down about it is ready to send, if you want.") {
                Button("Not Now") { problems.fresh = nil }.boostButton()
                Button("Report It") { problems.fresh = nil; Feedback.shared.show(.problem) }.boostProminentButton()
            }
        } else if !asked, UserDefaults.standard.bool(forKey: "firstRunDismissed") {
            line("sparkles", "\(Edition.name) has a new look", "Pick a theme with the palette above. What do you think?") {
                Button("Something Is Off") { asked = true; Feedback.shared.show(.problem, about: "The new look") }.boostButton()
                Button("I Like It") { asked = true; Feedback.shared.show(.praise, about: "The new look") }.boostButton()
                Button { asked = true } label: { Image(systemName: "xmark") }.buttonStyle(QuietButtonStyle()).accessibilityLabel("Dismiss")
            }
        } else if share.due {
            line("heart", ShareAsk.title, ShareAsk.body) {
                Button("Maybe Later") { share.later() }.boostButton()
                ShareLink(item: ShareAsk.link, message: Text(ShareAsk.message)) { Text("Share Boost") }
                    .boostProminentButton()
                    .simultaneousGesture(TapGesture().onEnded { share.shared() })
            }
        }
    }

    private func line<Buttons: View>(_ symbol: String, _ title: String, _ detail: String, @ViewBuilder buttons: () -> Buttons) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.brand).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            buttons()
        }
        .padding(.horizontal, 16).padding(.vertical, 11)
        .boostSurface(cornerRadius: Radius.medium + 2)
        .padding(.horizontal, 18)
    }
}
