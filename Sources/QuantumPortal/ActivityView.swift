import SwiftUI
import PortalCore
import QuantumStore
import QuantumUI

/// Third segment: running operations on top, then the history (decision D-a). Same vocabulary as the Models view.
struct ActivityView: View {
    @Environment(PortalModel.self) private var portal

    var body: some View {
        let running = portal.ops.running
        let appRunning = portal.appOps.running
        let history = portal.activity.entries
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.s4) {
                HStack(spacing: Theme.s2) {
                    Text("Activity").font(Theme.fontBig).foregroundStyle(Theme.text).padding(.trailing, Theme.s1)
                    QTag("\(running.count + appRunning.count + (portal.moving == nil ? 0 : 1)) running \u{00B7} \(history.count) in history")
                    Spacer(minLength: 0)
                }
                if !running.isEmpty || !appRunning.isEmpty || portal.moving != nil {
                    VStack(alignment: .leading, spacing: Theme.s2) {
                        QHeaderLabel("Running")
                        if let run = portal.moving { MoveRunRow(run: run) }
                        ForEach(appRunning, id: \.appId) { item in AppRunningRow(appId: item.appId, state: item.state) }
                        ForEach(running, id: \.key) { item in RunningRow(key: item.key, state: item.state) }
                    }
                }
                VStack(alignment: .leading, spacing: Theme.s2) {
                    QHeaderLabel("History")
                    if history.isEmpty {
                        QHint("Nothing has happened yet. Downloads, switches and removals are listed here.")
                            .frame(maxWidth: .infinity).padding(.top, Theme.s4)
                    } else {
                        ForEach(history) { HistoryRow(entry: $0) }
                    }
                }
            }
            .padding(.horizontal, Theme.s5).padding(.top, Theme.s4).padding(.bottom, Theme.s5)
        }
    }
}

private struct ActivityIcon: View {
    let symbol: String
    let color: Color
    var body: some View {
        Image(systemName: symbol).font(Theme.icon(Theme.iconL, .semibold)).foregroundStyle(color)
            .frame(width: Theme.hL, height: Theme.hL)
            .background(RoundedRectangle(cornerRadius: Theme.radius).fill(Theme.sunken))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius).strokeBorder(Theme.lineSoft, lineWidth: 1))
    }
}

private struct RowCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        HStack(alignment: .center, spacing: PortalMetrics.gap12) { content }
            .padding(.horizontal, Theme.s3).padding(.vertical, PortalMetrics.rowPadY14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panelCard()
    }
}

private struct RunningRow: View {
    @Environment(PortalModel.self) private var portal
    let key: ModelKey
    let state: OperationCenter.State

    var body: some View {
        RowCard {
            ActivityIcon(symbol: state.kind == .get ? "arrow.down.to.line" : "arrow.left.arrow.right", color: Theme.accent)
            VStack(alignment: .leading, spacing: Theme.s1) {
                Text(title).font(Theme.fontMD(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                switch state.phase {
                case .queued:
                    QTag("Waiting for a free download", icon: "clock")
                default:
                    HStack(spacing: Theme.s2) {
                        QProgressBar(fraction: state.fraction)
                        QIconButton(symbol: "xmark", kind: .row, help: "Cancel \u{2014} keeps the partial download so Get can resume",
                                    enabled: state.phase == .running) { portal.ops.cancel(key) }
                    }
                    Text(caption).font(Theme.mono).foregroundStyle(Theme.muted)
                }
            }
            if case .queued = state.phase {
                QIconButton(symbol: "xmark", kind: .row, help: "Cancel") { portal.ops.cancel(key) }
            }
        }
    }

    var title: String {
        let name = portal.ops.displayName(for: key)
        switch state.kind {
        case .get: return "Installing \(name)\(ActivityText.variantLabel(key.variant.rawValue))"
        case .change(let from): return "Switching \(name) from \(from.rawValue) to \(key.variant.rawValue)"
        }
    }

    var caption: String {
        if state.phase == .cancelling { return "Cancelling\u{2026}" }
        if state.total == 0 { return "Starting\u{2026}" }
        return "\(Library.formatBytes(state.done)) of \(Library.formatBytes(state.total))"
    }
}

private struct AppRunningRow: View {
    @Environment(PortalModel.self) private var portal
    let appId: String
    let state: AppInstallCenter.State

    var body: some View {
        RowCard {
            ActivityIcon(symbol: "arrow.down.to.line", color: Theme.accent)
            VStack(alignment: .leading, spacing: Theme.s1) {
                Text("\(state.isUpdate ? "Updating" : "Installing") \(portal.appOps.displayName(appId)) to \(AppVersion.label(state.version))")
                    .font(Theme.fontMD(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                HStack(spacing: Theme.s2) {
                    QProgressBar(fraction: state.fraction)
                    QIconButton(symbol: "xmark", kind: .row, help: "Cancel", enabled: state.phase != .cancelling) { portal.appOps.cancel(appId) }
                }
                Text(AppInstallCenter.caption(state)).font(Theme.mono).foregroundStyle(Theme.muted)
            }
        }
    }
}

private struct MoveRunRow: View {
    let run: MoveRun
    var body: some View {
        RowCard {
            ActivityIcon(symbol: "externaldrive", color: Theme.accent)
            VStack(alignment: .leading, spacing: Theme.s1) {
                Text("Moving the model files to \(run.target.path)").font(Theme.fontMD(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                HStack(spacing: Theme.s2) {
                    QSpinner(color: Theme.accent)
                    Text("Copying and verifying \(Library.formatBytes(run.bytes)) \u{2014} this cannot be cancelled").font(Theme.mono).foregroundStyle(Theme.muted)
                }
            }
        }
    }
}

private struct HistoryRow: View {
    @Environment(PortalModel.self) private var portal
    let entry: ActivityEntry
    @State private var hover = false

    var body: some View {
        RowCard {
            ActivityIcon(symbol: symbol, color: entry.result == .failed ? Theme.down : Theme.muted)
            VStack(alignment: .leading, spacing: Theme.s1) {
                Text(entry.title).font(Theme.fontMD(.semibold)).foregroundStyle(Theme.text).lineLimit(2)
                Text(detail).font(Theme.mono).foregroundStyle(Theme.muted)
                if let error = entry.error { Text(error).font(Theme.fontXS()).foregroundStyle(Theme.down).lineLimit(3) }
            }
            Spacer(minLength: 0)
            if entry.canRetry && !portal.ops.isBusy(entry.modelId ?? "") {
                Button { portal.retry(entry) } label: { QButtonLabel(symbol: "arrow.clockwise", title: "Retry") }
                    .buttonStyle(QButtonStyle())
            }
            switch entry.result {
            case .ok: QTag("done", style: .live, mono: true)
            case .failed: QTag("failed", style: .down, mono: true)
            case .cancelled: QTag("cancelled", mono: true)
            }
            QIconButton(symbol: "xmark", kind: .row, help: "Remove from history") { portal.clearActivity(entry.id) }
                .opacity(hover ? 1 : 0)
        }
        .onHover { hover = $0 }
    }

    var symbol: String {
        switch entry.kind {
        case .get, .appInstall: return "arrow.down.to.line"
        case .change: return "arrow.left.arrow.right"
        case .remove: return "trash"
        case .moveStore: return "externaldrive"
        case .catalogueRefresh: return "arrow.clockwise"
        }
    }

    var detail: String {
        var parts: [String] = []
        if let b = entry.bytes { parts.append(Library.formatBytes(b)) }
        if entry.duration > 0 { parts.append(ActivityText.duration(entry.duration)) }
        parts.append(entry.finishedAt.formatted(date: .abbreviated, time: .shortened))
        return parts.joined(separator: " \u{00B7} ")
    }
}
