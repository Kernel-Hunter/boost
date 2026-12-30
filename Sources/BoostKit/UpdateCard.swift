import SwiftUI

/// What there is to say about an update.
enum UpdateNotice: Equatable {
    case downloading(String), ready(String), updated(String)

    var version: String {
        switch self { case .downloading(let v), .ready(let v), .updated(let v): return v }
    }

    var canRestart: Bool { if case .ready = self { return true } else { return false } }

    var title: String {
        switch self {
        case .downloading: return "Downloading \(Edition.name) \(version)"
        case .ready: return "\(Edition.name) \(version) is ready"
        case .updated: return "\(Edition.name) was updated to \(version)"
        }
    }

    var detail: String {
        switch self {
        case .downloading: return "You can keep working."
        case .ready: return "Restart \(Edition.name) to use it. It takes a few seconds."
        case .updated: return "The new version is running."
        }
    }

    /// "Later" is for one version. The next one is told again, and so is that it went in.
    func shows(putOff: String?) -> Bool {
        if case .updated = self { return true }
        return putOff != version
    }
}

/// In the corner of the window, on every screen, until you answer it.
struct UpdateCard: View {
    @ObservedObject private var updates = Updates.shared
    @ObservedObject private var look = Look.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if let notice = updates.notice {
                card(notice).id(look.stamp)
                    .transition(reduceMotion ? .opacity : .offset(y: -10).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: reduceMotion ? 0.12 : 0.22), value: updates.notice)
    }

    private func card(_ notice: UpdateNotice) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.medium + 2, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: symbol(notice)).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.brand)
                    .frame(width: 30, height: 30)
                    .background(Color.brand.opacity(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(notice.title).font(.system(size: 13, weight: .semibold))
                    Text(updates.finishing ? "Restarts as soon as \(Edition.name) has finished what it is doing." : notice.detail)
                        .font(.system(size: 11.5)).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if case .downloading = notice { ProgressView().controlSize(.small).accessibilityLabel("Downloading") }
                if case .updated = notice {
                    Button { updates.later() } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).frame(width: 20, height: 20) }
                        .buttonStyle(QuietButtonStyle()).accessibilityLabel("Close")
                }
            }
            if notice.canRestart {
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Button("Later") { updates.later() }.buttonStyle(FrostButtonStyle())
                    Button("Restart Now") { updates.restartNow() }.buttonStyle(AccentButtonStyle()).disabled(updates.finishing)
                }
            }
        }
        .padding(14).frame(width: 312, alignment: .leading)
        .background(shape.fill(Color.card)).background { Lift(shape: shape) }
        .overlay(shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private func symbol(_ notice: UpdateNotice) -> String {
        if case .updated = notice { return "checkmark" }
        return "arrow.down"
    }
}

/// The same in the menu bar panel, where a version you put off stays within reach.
struct UpdateRow: View {
    @ObservedObject private var updates = Updates.shared

    var body: some View {
        if let version = updates.readyVersion ?? updates.availableVersion {
            let ready = updates.readyVersion != nil
            HStack(spacing: 10) {
                Image(systemName: "arrow.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.brand)
                    .frame(width: 22).accessibilityHidden(true)
                Text("\(Edition.name) \(version) is \(ready ? "ready" : "available")").font(.system(size: 12, weight: .medium))
                Spacer(minLength: 6)
                Button(ready ? "Restart Now" : "Update") { ready ? updates.restartNow() : updates.checkForUpdates() }
                    .boostButton().controlSize(.small).lineLimit(1).fixedSize()
                    .disabled(updates.finishing || (!ready && !updates.canCheck))
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .boostSurface()
        }
    }
}
