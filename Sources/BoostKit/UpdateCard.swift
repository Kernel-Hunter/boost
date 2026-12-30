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

    /// For the narrow sidebar, which has the app's name at its top.
    var short: String {
        switch self {
        case .downloading: return "Downloading \(version)"
        case .ready: return "\(version) is ready"
        case .updated: return "Updated to \(version)"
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

/// At the foot of the sidebar, on every screen, where it covers nothing.
struct UpdateCard: View {
    @ObservedObject private var updates = Updates.shared
    /// One line, for a short window.
    var short = false

    var body: some View {
        if let notice = updates.notice {
            if short { line(notice) } else { card(notice) }
        }
    }

    @ViewBuilder private func line(_ notice: UpdateNotice) -> some View {
        if notice.canRestart {
            Button { updates.restartNow() } label: { Text("Restart to Update").lineLimit(1).frame(maxWidth: .infinity) }
                .buttonStyle(AccentButtonStyle()).disabled(updates.finishing).help(notice.title)
                .padding(.horizontal, 10)
        } else {
            Text(notice.short).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
                .padding(.horizontal, 20).padding(.vertical, 4)
        }
    }

    private func card(_ notice: UpdateNotice) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: symbol(notice)).font(.system(size: 11, weight: .bold)).foregroundStyle(Color.brand)
                    .frame(width: 14).accessibilityHidden(true)
                Text(notice.short).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                if case .downloading = notice {
                    ProgressView().controlSize(.mini).accessibilityLabel("Downloading")
                } else {
                    Button { updates.later() } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 18, height: 18) }
                        .buttonStyle(QuietButtonStyle())
                        .help(notice.canRestart ? "Later" : "Close").accessibilityLabel(notice.canRestart ? "Later" : "Close")
                }
            }
            if notice.canRestart {
                Button { updates.restartNow() } label: {
                    Text(updates.finishing ? "Finishing…" : "Restart Now").frame(maxWidth: .infinity)
                }
                .buttonStyle(AccentButtonStyle()).disabled(updates.finishing)
                .help(updates.finishing ? "Restarts as soon as \(Edition.name) has finished what it is doing." : notice.detail)
            }
        }
        .padding(.horizontal, 11).padding(.vertical, 9)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: Radius.medium - 2, style: .continuous))
        .padding(.horizontal, 10)
        .accessibilityElement(children: .contain)
        .help(notice.title)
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
