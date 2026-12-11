import SwiftUI
import PortalCore
import QuantumUI

/// Hover-overlay button of the model cards (`.mc .hov .ov`, 28 px).
struct OverlayButton: View {
    var symbol: String
    var title: String?
    var accent = false
    var help: String
    var enabled = true
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.s1) {
                Image(systemName: symbol).font(Theme.icon(Theme.iconS, .semibold))
                if let title { Text(title).font(Theme.fontXS(accent ? .semibold : .medium)) }
            }
            .foregroundStyle(accent ? Theme.onAccent : (hover ? Theme.text : Theme.muted))
            .padding(.horizontal, title == nil ? 0 : Theme.s2)
            .frame(minWidth: Theme.hS, minHeight: Theme.hS, maxHeight: Theme.hS)
            .background(RoundedRectangle(cornerRadius: Theme.radiusOverlay)
                .fill(accent ? (hover ? PortalMetrics.primaryHover : Theme.accent) : (hover ? Theme.raised : Theme.sunken)))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusOverlay).strokeBorder(accent ? Theme.accent : Theme.line, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: Theme.radiusOverlay))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .onHover { hover = $0 }
        .help(help)
    }
}

/// `.banner` of the sheets (warn / info / down).
struct QBanner<Content: View>: View {
    enum Style { case warn, info, down }
    var style: Style
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: PortalMetrics.gap12) {
            Image(systemName: symbol).font(Theme.icon(Theme.iconL)).foregroundStyle(accent)
            content.font(Theme.fontSM()).foregroundStyle(text).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, PortalMetrics.bannerPadX).padding(.vertical, PortalMetrics.bannerPadY)
        .background(RoundedRectangle(cornerRadius: Theme.radiusLg).fill(tint))
    }
    var symbol: String { style == .info ? "info.circle" : "exclamationmark.triangle" }
    var accent: Color { style == .warn ? Theme.warn : style == .info ? Theme.accent : Theme.down }
    var tint: Color { style == .warn ? Theme.warnTint : style == .info ? Theme.accentTint : Theme.downTint }
    var text: Color { style == .warn ? PortalMetrics.bannerWarnText : style == .info ? PortalMetrics.bannerInfoText : PortalMetrics.bannerDownText }
}

/// Stacked bar of the storage card (`.stbar`): per-app colours, `shared`, then the free remainder.
struct StorageBar: View {
    let breakdown: StorageBreakdown
    var height: CGFloat = Theme.progressH
    var radius: CGFloat = Theme.progressH

    static func segments(_ b: StorageBreakdown) -> [(id: String, name: String, bytes: Int64)] {
        var s = b.perApp.map { (id: $0.appId, name: $0.name, bytes: $0.bytes) }
        if b.sharedBytes > 0 { s.append((id: "shared", name: "Shared by several apps", bytes: b.sharedBytes)) }
        if b.unassignedBytes > 0 { s.append((id: "other", name: "Not listed by any app", bytes: b.unassignedBytes)) }
        return s
    }

    var body: some View {
        let segs = Self.segments(breakdown)
        let scale = Double(max(breakdown.totalBytes, 1)) * PortalMetrics.storageRemainder
        GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(segs, id: \.id) { s in
                    Rectangle().fill(Theme.suite(s.id)).frame(width: geo.size.width * Double(s.bytes) / scale)
                }
                Rectangle().fill(Theme.line)
            }
            .clipShape(RoundedRectangle(cornerRadius: radius))
        }
        .frame(height: height)
    }
}

extension View {
    /// Mockup `.h`-style label spacing helper: none; kept for symmetry.
    func panelCard(radius: CGFloat = Theme.radiusLg) -> some View {
        self.background(RoundedRectangle(cornerRadius: radius).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.lineSoft, lineWidth: 1))
    }
}

/// Progress area shared by model rows and cards: bar, bytes, Cancel.
struct OperationStrip: View {
    let key: ModelKey
    let state: OperationCenter.State
    let onCancel: () -> Void
    let onRetry: () -> Void

    var body: some View {
        switch state.phase {
        case .failed(let message):
            HStack(spacing: Theme.s2) {
                QTag(message, style: .down, icon: "exclamationmark.triangle", truncate: true)
                Button { onRetry() } label: { QButtonLabel(symbol: "arrow.clockwise", title: "Retry") }
                    .buttonStyle(QButtonStyle())
                QIconButton(symbol: "xmark", kind: .row, help: "Dismiss", action: onCancel)
            }
        case .queued:
            HStack(spacing: Theme.s2) {
                QTag("Waiting for a free download", icon: "clock")
                QIconButton(symbol: "xmark", kind: .row, help: "Cancel", action: onCancel)
            }
        case .running, .cancelling:
            VStack(alignment: .leading, spacing: Theme.s1) {
                HStack(spacing: Theme.s2) {
                    QProgressBar(fraction: state.fraction)
                    QIconButton(symbol: "xmark", kind: .row, help: "Cancel — keeps the partial download so Get can resume",
                                enabled: state.phase == .running, action: onCancel)
                }
                Text(caption).font(Theme.mono).foregroundStyle(Theme.muted)
            }
        }
    }

    var caption: String {
        let verb: String
        switch state.kind {
        case .get: verb = "\(key.variant.rawValue)"
        case .change: verb = "Switching to \(key.variant.rawValue)"
        }
        if state.phase == .cancelling { return "Cancelling…" }
        if state.total == 0 { return "\(verb) · starting…" }
        return "\(verb) · \(Library.formatBytes(state.done)) of \(Library.formatBytes(state.total))"
    }
}

/// Progress, cancel and failure of an app install or update (hero of the Apps view).
struct AppOperationStrip: View {
    let state: AppInstallCenter.State
    let onCancel: () -> Void
    let onRetry: () -> Void

    var body: some View {
        switch state.phase {
        case .failed(let message):
            HStack(spacing: Theme.s2) {
                QTag(message, style: .down, icon: "exclamationmark.triangle", truncate: true)
                Button { onRetry() } label: { QButtonLabel(symbol: "arrow.clockwise", title: "Retry") }
                    .buttonStyle(QButtonStyle())
                QIconButton(symbol: "xmark", kind: .row, help: "Dismiss", action: onCancel)
            }
        case .waitingForQuit:
            HStack(spacing: Theme.s2) {
                QSpinner(color: Theme.accent)
                Text(AppInstallCenter.caption(state)).font(Theme.mono).foregroundStyle(Theme.muted)
                QIconButton(symbol: "xmark", kind: .row, help: "Cancel", action: onCancel)
            }
        case .running, .cancelling:
            VStack(alignment: .leading, spacing: Theme.s1) {
                HStack(spacing: Theme.s2) {
                    QProgressBar(fraction: state.fraction)
                    QIconButton(symbol: "xmark", kind: .row, help: "Cancel \u{2014} keeps the partial download so it can resume",
                                enabled: state.phase == .running(.downloading), action: onCancel)
                }
                Text("\(state.isUpdate ? "Updating to" : "Installing") \(AppVersion.label(state.version)) \u{00B7} \(AppInstallCenter.caption(state))")
                    .font(Theme.mono).foregroundStyle(Theme.muted)
            }
        }
    }
}
