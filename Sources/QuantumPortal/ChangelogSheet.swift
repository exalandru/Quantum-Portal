import SwiftUI
import PortalCore
import QuantumUI

/// Every published release of one app, newest first, bodies rendered as Markdown (decision D-d).
struct ChangelogSheet: View {
    @Environment(PortalModel.self) private var portal
    let appId: String
    @State private var bodyHeight: CGFloat = 0

    private var row: AppRow? { portal.rows.first { $0.id == appId } }
    private var installedVersion: String? {
        if case .installed(let v)? = row?.state, !v.isEmpty { return v }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHead(iconAppId: appId, title: "\(row?.entry.displayName ?? appId) \u{2014} Changelog") {
                if let v = installedVersion { QTag("Installed v\(AppVersion.label(v))", mono: true) }
            }
            Divider().overlay(Theme.lineSoft)
            ScrollView {
                content
                    .padding(.horizontal, Theme.s4).padding(.vertical, Theme.s3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(GeometryReader { Color.clear.preference(key: HeightKey.self, value: $0.size.height) })
            }
            .onPreferenceChange(HeightKey.self) { bodyHeight = $0 }
            .frame(height: max(120, min(bodyHeight, PortalMetrics.changelogBodyMaxHeight)))
            SheetFoot(note: "Release notes as published on GitHub.") {
                Button("Close") { portal.closeChangelog() }.buttonStyle(QButtonStyle(kind: .primary))
                    .keyboardShortcut(.cancelAction)
            }
        }
        .frame(width: PortalMetrics.changelogWidth)
        .background(UnevenRoundedRectangle(bottomLeadingRadius: Theme.radiusXl, bottomTrailingRadius: Theme.radiusXl).fill(Theme.panel))
        .overlay(UnevenRoundedRectangle(bottomLeadingRadius: Theme.radiusXl, bottomTrailingRadius: Theme.radiusXl)
            .strokeBorder(Theme.line, lineWidth: 1))
        .shadow(color: Theme.shade, radius: Theme.s4, y: Theme.s2)
    }

    private struct HeightKey: PreferenceKey {
        static let defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
    }

    @ViewBuilder var content: some View {
        switch portal.changelogState {
        case .loading:
            HStack(spacing: Theme.s2) {
                ProgressView().controlSize(.small)
                Text("Loading releases\u{2026}").font(Theme.fontSM()).foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 80)
        case .failed(let message):
            HStack(spacing: Theme.s2) {
                QTag(message, style: .down, icon: "exclamationmark.triangle", truncate: true)
                Button { portal.loadChangelog() } label: { QButtonLabel(symbol: "arrow.clockwise", title: "Retry") }
                    .buttonStyle(QButtonStyle())
            }
            .frame(maxWidth: .infinity, minHeight: 80)
        case .loaded(let releases):
            if releases.isEmpty {
                QHint("No release yet").frame(maxWidth: .infinity, minHeight: 80)
            } else {
                let latest = releases.first { !$0.isPrerelease }?.tag
                VStack(alignment: .leading, spacing: Theme.s4) {
                    ForEach(Array(releases.enumerated()), id: \.element.id) { index, release in
                        if index > 0 { Rectangle().fill(Theme.lineSoft).frame(height: 1) }
                        releaseSection(release, isLatest: release.tag == latest)
                    }
                }
            }
        }
    }

    func releaseSection(_ r: ChangelogRelease, isLatest: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.s2) {
            HStack(spacing: Theme.s2) {
                Text("v\(AppVersion.label(r.version))").font(Theme.fontMD(.semibold)).foregroundStyle(Theme.text)
                if let date = Self.date(r.publishedAt) { Text(date).font(Theme.fontXS()).foregroundStyle(Theme.faint) }
                if isInstalled(r) { QTag("Installed", style: .live, icon: "checkmark") }
                if isLatest { QTag("Latest", style: .acc) }
                if r.isPrerelease { QTag("Pre-release", style: .warn) }
                Spacer(minLength: 0)
            }
            if let title = r.title { Text(title).font(Theme.fontSM(.semibold)).foregroundStyle(Theme.text) }
            if let body = r.body {
                MarkdownView(body)
            } else {
                Text("No release notes.").font(Theme.fontSM()).foregroundStyle(Theme.faint)
            }
        }
    }

    func isInstalled(_ r: ChangelogRelease) -> Bool {
        guard let installed = installedVersion else { return false }
        if let a = AppVersion(installed), let b = AppVersion(r.version) { return a == b }
        return installed == r.version
    }

    static func date(_ iso: String?) -> String? {
        guard let iso, let d = ISO8601DateFormatter().date(from: iso) else { return nil }
        return d.formatted(Date.FormatStyle(date: .abbreviated, time: .none).locale(Locale(identifier: "en_US")))
    }
}
