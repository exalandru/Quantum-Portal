import SwiftUI
import PortalCore
import QuantumStore
import QuantumUI

struct ModelsView: View {
    @Environment(PortalModel.self) private var portal

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.bottom, Theme.s3)
                // Types appear once the catalogue carries them: a filter or tag that can only say "Other" is noise.
                if portal.hasCategories { typeFilter.padding(.bottom, Theme.s4) }
                StorageCard().padding(.bottom, Theme.s4)
                let cards = portal.cards
                if cards.isEmpty {
                    QHint(portal.catalogue == nil ? "The model catalogue is not available yet" : "No models match this filter")
                        .frame(maxWidth: .infinity).padding(.top, Theme.s5)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.s3, alignment: .top),
                                             count: PortalMetrics.cardColumns), spacing: Theme.s3) {
                        ForEach(cards) { ModelCardView(card: $0) }
                    }
                }
            }
            .padding(.horizontal, Theme.s5).padding(.top, Theme.s4).padding(.bottom, Theme.s5)
        }
    }

    var header: some View {
        let all = portal.allCards
        let installed = all.filter(\.isInstalled).count
        return HStack(spacing: Theme.s2) {
            Text("Models").font(Theme.fontBig).foregroundStyle(Theme.text).padding(.trailing, Theme.s1)
            QTag("\(installed) installed \u{00B7} \(all.count - installed) available")
            Spacer(minLength: 0)
            Button { portal.requestMoveStore() } label: { QButtonLabel(symbol: "externaldrive", title: "Move Store\u{2026}") }
                .buttonStyle(QButtonStyle()).disabled(portal.moving != nil)
                .help("Move the model files to another folder or drive")
            QSegmented(items: ModelFilter.allCases.map { QSegItem(id: $0, label: $0.title) }, selected: portal.modelFilter) {
                portal.modelFilter = $0
            }
        }
    }
}

extension ModelsView {
    /// "All types" + every type present in the catalogue (after the origin filter), with counts.
    var typeFilter: some View {
        let counts = portal.categoryCounts
        let total = counts.reduce(0) { $0 + $1.count }
        var items = [QSegItem<ModelCategory?>(id: nil, label: "All types", count: total)]
        items += counts.map { QSegItem<ModelCategory?>(id: $0.category, label: $0.category.title, count: $0.count) }
        return HStack(spacing: Theme.s2) {
            QSegmented(items: items, selected: portal.activeCategory) { portal.selectedCategory = $0 }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Storage card

struct StorageCard: View {
    @Environment(PortalModel.self) private var portal

    var body: some View {
        let b = portal.breakdown
        VStack(alignment: .leading, spacing: Theme.s3) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.s2) {
                Text(Library.formatBytes(b.totalBytes))
                    .font(.system(size: PortalMetrics.storageBig, weight: .bold)).tracking(PortalMetrics.storageBigTracking)
                    .foregroundStyle(Theme.text)
                Text("used by models").font(Theme.fontSM()).foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                QTag("\(Library.formatBytes(b.savedBytes)) saved by sharing", style: .live, icon: "link")
                QTag("\(portal.volume.name ?? "Store") \u{00B7} \(portal.volume.freeBytes.map { Library.formatBytes($0) } ?? "?") free", mono: true)
            }
            StorageBar(breakdown: b, height: PortalMetrics.storageBarH, radius: PortalMetrics.storageBarRadius)
            QFlowLayout(spacing: Theme.s3) {
                ForEach(StorageBar.segments(b), id: \.id) { s in
                    HStack(spacing: Theme.s1) {
                        RoundedRectangle(cornerRadius: PortalMetrics.legendSwatchRadius).fill(Theme.suite(s.id))
                            .frame(width: PortalMetrics.legendSwatch, height: PortalMetrics.legendSwatch)
                        Text(s.name)
                        Text(Library.formatBytes(s.bytes)).font(Theme.mono).foregroundStyle(Theme.faint)
                    }
                    .font(Theme.fontXS()).foregroundStyle(Theme.muted)
                }
                if b.perApp.isEmpty && b.sharedBytes == 0 && b.unassignedBytes == 0 {
                    Text("No models installed yet").font(Theme.fontXS()).foregroundStyle(Theme.faint)
                }
            }
        }
        .padding(Theme.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelCard(radius: Theme.radiusXl)
    }
}

// MARK: - Model card

struct ModelCardView: View {
    @Environment(PortalModel.self) private var portal
    let card: ModelCard
    @State private var hover = false
    @State private var changing = false
    @State private var pick: Variant?

    private var operation: (key: ModelKey, state: OperationCenter.State)? { portal.ops.state(for: card.modelId) }
    private var busy: Bool { portal.ops.isBusy(card.modelId) }

    var body: some View {
        VStack(alignment: .leading, spacing: PortalMetrics.cardGap10) {
            HStack(spacing: Theme.s2) {
                Text(card.entry.displayName).font(Theme.fontMD(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Spacer(minLength: 0)
                Text(card.installedBytes.map { Library.formatBytes($0) } ?? "\u{2014}").font(Theme.monoSM).foregroundStyle(Theme.muted)
            }
            QFlowLayout(spacing: Theme.s1) {
                if let v = card.installedVariant { QTag(card.isFixed ? "installed" : v.rawValue, style: .live, mono: true) }
                else { QTag("Not installed") }
                if portal.hasCategories { QTag(card.category.title) }
                QTag(licenseLabel, style: card.entry.license.acceptance == .clickThrough ? .warn : .plain, icon: "doc.text")
                if card.entry.origin == .localConversion { QTag("Converted on this Mac", style: .warn) }
                if card.entry.origin == .upstream { QTag("From publisher, as is") }
                ForEach(card.listedBy, id: \.self) { id in
                    HStack(spacing: Theme.s1) {
                        AppIconView(appId: id, installedURL: portal.installedURLs[id], size: Theme.iconL)
                        Text(id.uppercased()).font(Theme.fontXS()).foregroundStyle(Theme.muted)
                    }
                    .padding(.leading, PortalMetrics.uappLeading).padding(.trailing, PortalMetrics.uappTrailing)
                    .frame(height: Theme.hTag)
                    .background(Capsule().fill(Theme.sunken))
                    .overlay(Capsule().strokeBorder(Theme.lineSoft, lineWidth: 1))
                }
            }
            if let operation {
                OperationStrip(key: operation.key, state: operation.state,
                               onCancel: { portal.ops.cancel(operation.key) }, onRetry: { portal.ops.retry(operation.key) })
            } else if card.isInstalled {
                Text(why).font(Theme.fontXS()).foregroundStyle(Theme.faint)
                if changing { changeRow }
            }
        }
        .padding(.horizontal, Theme.s4).padding(.vertical, Theme.s3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Theme.radiusXl).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusXl).strokeBorder(hover ? Theme.line : Theme.lineSoft, lineWidth: 1))
        .overlay(alignment: .topTrailing) { overlayButtons }
        .onHover { hover = $0 }
    }

    var licenseLabel: String { card.entry.license.label ?? card.entry.license.name ?? card.entry.license.id }

    var why: String {
        let names = card.neededBy.map { portal.appName($0) }
        guard !names.isEmpty else { return "No installed app needs it." }
        let list = names.count == 1 ? names[0] : names.dropLast().joined(separator: ", ") + " and " + names.last!
        return "Needed by \(list) \u{00B7} removed automatically with the last app that uses it."
    }

    var defaultVariant: Variant {
        if let apps = portal.apps {
            for a in apps.apps {
                if let r = a.requirements.first(where: { $0.modelId == card.modelId }), card.size(of: r.defaultVariant) != nil || card.variants.isEmpty {
                    return r.defaultVariant
                }
            }
        }
        return card.variants.first?.variant ?? .q8
    }

    @ViewBuilder var overlayButtons: some View {
        HStack(spacing: Theme.s1) {
            if operation == nil {
                if card.isInstalled {
                    if hover || changing {
                        if !card.isFixed {
                            OverlayButton(symbol: "arrow.left.arrow.right", title: "Change variant", help: "Switch to another variant") {
                                changing.toggle(); pick = nil
                            }
                        }
                        // Mockup contract: a model an installed app needs is removed with that app, not from here.
                        OverlayButton(symbol: "trash", help: card.neededBy.isEmpty ? "Remove\u{2026}" : "Needed by an installed app",
                                      enabled: card.neededBy.isEmpty) { portal.requestRemove(modelId: card.modelId) }
                        OverlayButton(symbol: "doc.text", help: "License") { portal.showLicense(card) }
                    }
                } else {
                    let v = defaultVariant
                    OverlayButton(symbol: "arrow.down.to.line", title: "Get", accent: true,
                                  help: "Download \(v.rawValue)\(card.size(of: v).map { " (\(Library.formatBytes($0)))" } ?? "") for every app that uses it") {
                        portal.get(card, variant: v)
                    }
                    OverlayButton(symbol: "doc.text", help: "License") { portal.showLicense(card) }
                }
            }
        }
        .padding(.leading, PortalMetrics.hoverBackdropPad)
        .background(Theme.panel)
        .padding(PortalMetrics.hoverInset)
    }

    var changeRow: some View {
        let current = card.installedVariant ?? .q8
        let target = pick ?? current
        return HStack(spacing: Theme.s2) {
            QSegmented(items: [Variant.q8, .q6, .q4].map { v in
                QSegItem(id: v, label: v.rawValue, enabled: card.size(of: v) != nil)
            }, selected: target) { pick = $0 }
            Text(card.size(of: target).map { Library.formatBytes($0) } ?? "\u{2014}").font(Theme.monoSM).foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
            Button {
                portal.switchVariant(modelId: card.modelId, from: current, to: target)
                changing = false
            } label: { QButtonLabel(symbol: "arrow.left.arrow.right", title: "Switch to \(target.rawValue)") }
            .buttonStyle(QButtonStyle(kind: .primary)).disabled(target == current)
        }
    }
}
