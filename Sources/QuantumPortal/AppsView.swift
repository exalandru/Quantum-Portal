import SwiftUI
import PortalCore
import QuantumStore
import QuantumUI

struct AppsView: View {
    @Environment(PortalModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            AppList().frame(width: PortalMetrics.listWidth)
                .overlay(alignment: .trailing) { Rectangle().fill(Theme.line).frame(width: 1) }
            Group {
                if let row = model.selectedRow {
                    AppDetail(row: row)
                } else {
                    VStack(spacing: Theme.s1) {
                        QHint(model.loadError ?? "No apps in apps.json", color: model.loadError == nil ? Theme.faint : Theme.down)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Left list

struct AppList: View {
    @Environment(PortalModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.s1) {
                    QHeaderLabel("Quantum Suite").padding(.horizontal, Theme.s2 + 2).padding(.bottom, Theme.s1)
                    ForEach(model.rows) { row in
                        AppListRow(row: row, selected: row.id == model.selectedRow?.id)
                            .onTapGesture { model.selectedAppId = row.id }
                    }
                }
                .padding(.horizontal, Theme.s2)
                .padding(.vertical, Theme.s3)
            }
            StoreSummaryCard()
        }
        .background(Theme.panel)
    }
}

struct AppListRow: View {
    @Environment(PortalModel.self) private var model
    let row: AppRow
    let selected: Bool

    var body: some View {
        HStack(spacing: Theme.s2 + 2) {
            AppIconView(appId: row.id, installedURL: model.installedURLs[row.id], size: PortalMetrics.rowIcon)
            VStack(alignment: .leading, spacing: Theme.s1 / 2) {
                Text(row.entry.displayName).font(Theme.fontSM(.semibold)).foregroundStyle(Theme.text)
                    .lineLimit(1).truncationMode(.tail)
                Text(subtitle).font(Theme.fontXS()).foregroundStyle(Theme.faint).lineLimit(1)
            }
            Spacer(minLength: 0)
            if row.updateAvailable != nil { QTag("Update", style: .acc) }
            else if case .notInstalled = row.state { QTag("Get") }
        }
        .padding(.horizontal, Theme.s2 + 2)
        .padding(.vertical, Theme.s2)
        .background(RoundedRectangle(cornerRadius: Theme.radiusLg).fill(selected ? Theme.accentTint : .clear))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusLg).strokeBorder(selected ? Theme.accentLine : .clear, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: Theme.radiusLg))
    }

    var subtitle: String {
        guard case .installed(let version) = row.state else { return "Not installed" }
        var parts = [version.isEmpty ? "Installed" : "v\(version)"]
        if let bytes = row.modelBytes, !row.models.isEmpty, !row.modelBytesAreDefaults { parts.append(Library.formatBytes(bytes)) }
        return parts.joined(separator: " · ")
    }
}

struct StoreSummaryCard: View {
    @Environment(PortalModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.s2) {
            QHeaderLabel("Model store")
            if let s = model.summary {
                let total = s.usedBytes + (s.freeBytes ?? 0)
                QProgressBar(fraction: total > 0 ? Double(s.usedBytes) / Double(total) : 0)
                HStack {
                    Text("\(Library.formatBytes(s.usedBytes)) models")
                    Spacer(minLength: 0)
                    Text(s.volumeName ?? "Store")
                }
                HStack {
                    Text(s.freeBytes.map { "\(Library.formatBytes($0)) free" } ?? "Free space unknown").foregroundStyle(Theme.faint)
                    Spacer(minLength: 0)
                    Button("Manage") { model.section = .models }
                        .buttonStyle(.plain).foregroundStyle(Theme.accent)
                }
            } else {
                QHint("Store unavailable", color: Theme.down)
            }
        }
        .font(Theme.fontXS())
        .foregroundStyle(Theme.muted)
        .padding(.horizontal, Theme.s3)
        .padding(.vertical, Theme.s3)
        .overlay(alignment: .top) { Rectangle().fill(Theme.lineSoft).frame(height: 1) }
    }
}

// MARK: - Detail

struct AppDetail: View {
    @Environment(PortalModel.self) private var model
    let row: AppRow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                if let version = row.updateAvailable, let notes = row.entry.release?.notes {
                    section(header: "What\u{2019}s new in \(version)") {
                        Text(notes).font(Theme.fontSM()).foregroundStyle(Theme.muted)
                            .padding(.horizontal, Theme.s4).padding(.vertical, Theme.s3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: Theme.radiusLg).fill(Theme.panel))
                            .overlay(RoundedRectangle(cornerRadius: Theme.radiusLg).strokeBorder(Theme.lineSoft, lineWidth: 1))
                    }
                }
                section(header: "Models", trailing: row.models.isEmpty ? nil : QTag("q8 best \u{00B7} q4 smallest", mono: true)) {
                    if row.models.isEmpty {
                        Text("This app needs no models.").font(Theme.fontSM()).foregroundStyle(Theme.muted)
                            .padding(.horizontal, Theme.s4).padding(.vertical, Theme.s3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: Theme.radiusLg).fill(Theme.panel))
                            .overlay(RoundedRectangle(cornerRadius: Theme.radiusLg).strokeBorder(Theme.lineSoft, lineWidth: 1))
                    } else {
                        VStack(spacing: Theme.s2) {
                            ForEach(row.models) { ModelRowView(model: $0, appId: row.id).id("\(row.id)/\($0.id)") }
                        }
                    }
                }
                .padding(.bottom, Theme.s5)
            }
        }
    }

    var hero: some View {
        HStack(alignment: .bottom, spacing: Theme.s4) {
            AppIconView(appId: row.id, installedURL: model.installedURLs[row.id], size: PortalMetrics.heroIcon)
                .shadow(color: Theme.shade, radius: Theme.s2, y: Theme.s1)
            VStack(alignment: .leading, spacing: Theme.s1 + 2) {
                Text(row.entry.displayName).font(Theme.fontBig).foregroundStyle(Theme.text)
                HStack(spacing: Theme.s1) {
                    if case .installed(let v) = row.state, !v.isEmpty { QTag("v\(v)", mono: true) }
                    QTag(row.id)
                    if let bytes = row.modelBytes, !row.models.isEmpty {
                        QTag(row.modelBytesAreDefaults ? "\(Library.formatBytes(bytes)) default models" : "\(Library.formatBytes(bytes)) of models", mono: true)
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: Theme.s2) { actions }
        }
        .padding(.horizontal, Theme.s5)
        .padding(.vertical, Theme.s4)
        .frame(height: PortalMetrics.heroHeight, alignment: .bottom)
        .frame(maxWidth: .infinity)
        .background(
            ZStack {
                Theme.sunken
                RadialGradient(colors: [Theme.accent.opacity(0.42), .clear], center: .leading,
                               startRadius: 0, endRadius: PortalMetrics.heroHeight * 1.5)
                RadialGradient(colors: [Theme.accentLine.opacity(0.35), .clear], center: .topTrailing,
                               startRadius: 0, endRadius: PortalMetrics.heroHeight * 3)
                LinearGradient(colors: [.clear, Theme.bg], startPoint: .center, endPoint: .bottom)
            }
        )
        .clipped()
    }

    @ViewBuilder var actions: some View {
        switch row.state {
        case .installed:
            if let v = row.updateAvailable {
                Button {} label: { QButtonLabel(symbol: "arrow.clockwise", title: "Update to \(v)") }
                    .buttonStyle(QButtonStyle(kind: .primary)).disabled(true)
                    .help("App downloads arrive with the release channel")
                Button { model.open(row) } label: { QButtonLabel(symbol: "play.fill", title: "Open") }
                    .buttonStyle(QButtonStyle())
            } else {
                Button { model.open(row) } label: { QButtonLabel(symbol: "play.fill", title: "Open") }
                    .buttonStyle(QButtonStyle(kind: .primary))
            }
        case .notInstalled:
            Button {} label: { QButtonLabel(symbol: "arrow.down.to.line", title: "Get") }
                .buttonStyle(QButtonStyle(kind: .primary)).disabled(true)
                .help("App downloads arrive with the release channel")
        }
    }

    func section<C: View>(header: String, trailing: QTag? = nil, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Theme.s3) {
            HStack(spacing: Theme.s2) {
                QHeaderLabel(header)
                Spacer(minLength: 0)
                if let trailing { trailing }
            }
            content()
        }
        .padding(.horizontal, Theme.s5)
        .padding(.top, Theme.s4)
    }
}

// MARK: - Model row

struct ModelRowView: View {
    @Environment(PortalModel.self) private var portal
    let model: ModelRow
    let appId: String
    @State private var picked: Variant?

    private var shown: Variant {
        picked ?? model.installedVariant ?? (model.variants.contains { $0.variant == model.defaultVariant } ? model.defaultVariant : model.variants.first?.variant ?? model.defaultVariant)
    }
    private var quantVariants: [VariantSize] { model.variants.filter { $0.variant != .native } }

    var body: some View {
        HStack(spacing: Theme.s3) {
            VStack(alignment: .leading, spacing: Theme.s1) {
                Text(model.displayName).font(Theme.fontMD(.semibold)).foregroundStyle(Theme.text)
                QFlowLayout(spacing: Theme.s1) {
                    if let label = model.licenseLabel { QTag(label, style: model.clickThrough ? .warn : .plain, icon: "doc.text") }
                    originTag
                    ForEach(model.alsoUsedBy, id: \.self) { other in
                        HStack(spacing: Theme.s1) {
                            AppIconView(appId: other, installedURL: portal.installedURLs[other], size: Theme.iconL)
                            Text("also \(other)").font(Theme.fontXS()).foregroundStyle(Theme.muted)
                        }
                        .padding(.leading, Theme.s1 / 2).padding(.trailing, Theme.s2 - 1)
                        .frame(height: Theme.hTag)
                        .background(Capsule().fill(Theme.sunken))
                        .overlay(Capsule().strokeBorder(Theme.lineSoft, lineWidth: 1))
                    }
                }
            }
            Spacer(minLength: 0)
            if case .notPublished = model.state {
                EmptyView()
            } else if quantVariants.isEmpty {
                QTag("fixed", mono: true)
            } else {
                QSegmented(items: [Variant.q8, .q6, .q4].map { v in
                    QSegItem(id: v, label: v.rawValue, enabled: quantVariants.contains { $0.variant == v })
                }, selected: shown) { picked = $0 }
            }
            Text(sizeText).font(Theme.monoSM).foregroundStyle(Theme.muted)
                .frame(width: PortalMetrics.sizeColumn, alignment: .trailing)
            stateView.frame(width: PortalMetrics.stateColumn, alignment: .trailing)
        }
        .padding(.horizontal, Theme.s4)
        .padding(.vertical, Theme.s3)
        .background(RoundedRectangle(cornerRadius: Theme.radiusLg).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusLg).strokeBorder(Theme.lineSoft, lineWidth: 1))
    }

    @ViewBuilder var originTag: some View {
        switch model.origin {
        case .published: QTag("Published by exalandru")
        case .localConversion: QTag("Converted on this Mac", style: .warn)
        case .upstream: QTag("From publisher, as is")
        case nil: EmptyView()
        }
    }

    var sizeText: String {
        guard let bytes = model.size(of: shown) else { return "\u{2014}" }
        return Library.formatBytes(bytes)
    }

    @ViewBuilder var stateView: some View {
        switch model.state {
        case .notPublished: QTag("Not published yet", style: .warn)
        case .installed(let v) where v == shown: QTag("Installed", style: .live, icon: "checkmark")
        case .installed(let v): QTag("Installed as \(v.rawValue)")
        case .notInstalled: QTag("Not installed")
        }
    }
}
