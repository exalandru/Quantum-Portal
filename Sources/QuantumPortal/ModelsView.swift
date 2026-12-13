import SwiftUI
import PortalCore
import QuantumStore
import QuantumUI

struct ModelsView: View {
    @Environment(PortalModel.self) private var portal

    var body: some View {
        ScrollView {
            // The chip row pins to the top while the sections scroll under it (mockup `.kinds`: sticky).
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                header.padding(.bottom, Theme.s3)
                stateLines.padding(.bottom, Theme.s3)
                StorageCard().padding(.bottom, Theme.s4)
                if portal.catalogue == nil || portal.allCards.isEmpty {
                    QHint(portal.catalogue == nil ? "The model catalogue is not available yet" : "No models match this filter")
                        .frame(maxWidth: .infinity).padding(.top, Theme.s5)
                } else {
                    Section {
                        ForEach(portal.modelGroups) { SectionView(group: $0) }
                    } header: { sectionChips }
                }
            }
            .padding(.horizontal, Theme.s5).padding(.top, Theme.s4).padding(.bottom, Theme.s5)
        }
    }

    /// The catalogue state in words: the update sentence, and the entries this Portal could not read.
    @ViewBuilder var stateLines: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let s = portal.catalogueFailure?.sentence { Text(s) }
            if let s = CatalogueFailure.skippedEntriesLine(count: portal.catalogue?.skippedEntryCount ?? 0) { Text(s) }
        }
        .font(Theme.fontXS()).foregroundStyle(Theme.muted)
        .fixedSize(horizontal: false, vertical: true)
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
    static func sentenceList(_ names: [String]) -> String {
        names.count <= 1 ? (names.first ?? "") : names.dropLast().joined(separator: ", ") + " and " + names.last!
    }

    /// One chip per section with its number of models (after the filter); click = only that section, click again = all.
    var sectionChips: some View {
        HStack(spacing: Theme.s1 + 2) {
            ForEach(portal.sectionChips, id: \.section) { chip in
                let on = portal.selectedSection == chip.section
                Button { portal.toggleSection(chip: chip.section) } label: {
                    HStack(spacing: Theme.s1 + 2) {
                        Image(systemName: chip.section.symbol).font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(chip.section.color).frame(width: 15, height: 15)
                        Text(chip.section.title).font(Theme.fontSM()).foregroundStyle(on ? Theme.text : Theme.text.opacity(0.85))
                        Text("\(chip.count)").font(Theme.fontXS()).foregroundStyle(Theme.muted)
                    }
                    .padding(.horizontal, 13).frame(height: 32)
                    .background(Capsule().fill(on ? Theme.accentTint : Theme.sunken))
                    .overlay(Capsule().strokeBorder(on ? Theme.accent : Theme.line, lineWidth: 1))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Theme.s2).padding(.bottom, Theme.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.bg)
    }
}

extension ModelSection {
    /// Mockup `K` table: section colour and icon (SF Symbols standing for the mockup's strokes).
    var color: Color {
        switch self {
        case .video: return PortalMetrics.rgb(0xf472b6)
        case .image: return PortalMetrics.rgb(0x5bb3ff)
        case .upscaler: return PortalMetrics.rgb(0xa78bfa)
        case .music: return PortalMetrics.rgb(0xf5b942)
        case .text: return PortalMetrics.rgb(0x2dd4bf)
        case .safety: return PortalMetrics.rgb(0xfb7185)
        case .other: return Theme.muted
        }
    }
    var symbol: String {
        switch self {
        case .video: return "video"
        case .image: return "photo"
        case .upscaler: return "arrow.up.to.line"
        case .music: return "music.note"
        case .text: return "text.alignleft"
        case .safety: return "checkmark.shield"
        case .other: return "square.grid.2x2"
        }
    }
}

/// A section: foldable title (icon, name, "N installed · M in catalogue") over the 2-column cards.
struct SectionView: View {
    @Environment(PortalModel.self) private var portal
    let group: ModelsLibrary.Group

    var body: some View {
        let s = group.section
        let closed = portal.foldedSections.contains(s)
        VStack(alignment: .leading, spacing: 0) {
            Button { portal.toggleFold(s) } label: {
                HStack(spacing: Theme.s2) {
                    Image(systemName: s.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(s.color)
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: 8).fill(s.color.opacity(0.13)))
                    Text(s.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
                    Text("\(group.installedCount) installed \u{00B7} \(group.catalogueCount) in catalogue")
                        .font(Theme.fontSM()).foregroundStyle(Theme.muted)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                        .rotationEffect(.degrees(closed ? -90 : 0))
                }
                .padding(.horizontal, 4).padding(.top, 8).padding(.bottom, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !closed {
                if group.cards.isEmpty {
                    Text("Nothing here for this filter.").font(Theme.fontSM()).foregroundStyle(Theme.muted)
                        .padding(.horizontal, 4).padding(.vertical, 6)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.s3, alignment: .top),
                                             count: PortalMetrics.cardColumns), spacing: Theme.s3) {
                        ForEach(group.cards) { ModelCardView(card: $0) }
                    }
                }
            }
        }
        .padding(.bottom, 22)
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
    @State private var choosing = false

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
                else if let d = card.downloadingElsewhere, operation == nil { QTag("Downloading in \(portal.downloaderName(d))…", style: .acc, icon: "arrow.down") }
                else { QTag("Not installed") }
                QTag(licenseLabel, style: card.entry.license.acceptance == .clickThrough ? .warn : .plain, icon: "doc.text")
                if card.entry.origin == .localConversion { QTag("Converted on this Mac", style: .warn) }
                if card.entry.origin == .upstream { QTag("From publisher, as is") }
                ForEach(card.listedBy, id: \.self) { id in
                    HStack(spacing: Theme.s1) {
                        AppIconView(appId: id, size: Theme.iconL)
                        Text(id.uppercased()).font(Theme.fontXS()).foregroundStyle(Theme.muted)
                    }
                    .padding(.leading, PortalMetrics.uappLeading).padding(.trailing, PortalMetrics.uappTrailing)
                    .frame(height: Theme.hTag)
                    .background(Capsule().fill(Theme.sunken))
                    .overlay(Capsule().strokeBorder(Theme.lineSoft, lineWidth: 1))
                }
            }
            if card.section == .text || card.section == .safety, let used = usedByLine {
                Text(used).font(Theme.fontXS()).foregroundStyle(Theme.muted)
            }
            if let operation {
                OperationStrip(key: operation.key, state: operation.state,
                               onCancel: { portal.ops.cancel(operation.key) }, onRetry: { portal.ops.retry(operation.key) })
            } else if let d = card.downloadingElsewhere, !card.isInstalled {
                HStack(spacing: Theme.s2) {
                    QProgressBar(fraction: d.fraction)
                    Text("\(d.variant.rawValue) · \(Library.formatBytes(d.bytesDone)) of \(Library.formatBytes(d.bytesTotal))")
                        .font(Theme.mono).foregroundStyle(Theme.muted)
                }
                Text("\(portal.downloaderName(d)) is downloading it; it shows as installed here when that finishes. Nothing is downloaded twice.")
                    .font(Theme.fontXS()).foregroundStyle(Theme.faint)
            } else if card.isInstalled {
                Text(why).font(Theme.fontXS()).foregroundStyle(Theme.faint)
                if changing { changeRow }
            } else if choosing && card.offersVariantChoice {
                getRow
            }
        }
        .padding(.horizontal, Theme.s4).padding(.vertical, Theme.s3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Theme.radiusXl).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusXl).strokeBorder(hover ? Theme.line : Theme.lineSoft, lineWidth: 1))
        .overlay(alignment: .topTrailing) { overlayButtons }
        .onHover { hover = $0 }
    }

    /// Text encoders and rewriters say which model needs them (from the apps' requirement groups); a generic rewriter
    /// names the apps that list it instead.
    var usedByLine: String? {
        let ids = card.listedBy
        let names = card.usedBy.isEmpty ? ids.map { portal.appName($0) } : card.usedBy
        return names.isEmpty ? nil : "Used by " + ModelsView.sentenceList(names)
    }

    var licenseLabel: String { card.entry.license.label ?? card.entry.license.name ?? card.entry.license.id }

    var why: String { card.whyLine }

    var defaultVariant: Variant { card.recommendedVariant(apps: portal.apps) }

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
                        // A model an installed app needs is locked; the tooltip says by whom.
                        OverlayButton(symbol: "trash", help: card.removeHelp,
                                      enabled: card.isRemovable) { portal.requestRemove(modelId: card.modelId) }
                        if !card.retired { OverlayButton(symbol: "doc.text", help: "License") { portal.showLicense(card) } }
                    }
                } else if card.downloadingElsewhere != nil {
                    OverlayButton(symbol: "doc.text", help: "License") { portal.showLicense(card) }
                } else {
                    let v = defaultVariant
                    OverlayButton(symbol: "arrow.down.to.line", title: "Get", accent: true,
                                  help: "Download \(v.rawValue)\(card.size(of: v).map { " (\(Library.formatBytes($0)))" } ?? "") for every app that uses it") {
                        if card.offersVariantChoice { choosing.toggle(); pick = nil } else { portal.get(card, variant: v) }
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

    /// Not-installed model with several quantizations: pick before downloading (same pattern as `changeRow`).
    var getRow: some View {
        let target = pick ?? defaultVariant
        return HStack(spacing: Theme.s2) {
            QSegmented(items: ModelCard.pickable.map { v in
                QSegItem(id: v, label: v == defaultVariant ? "\(v.rawValue) \u{2605}" : v.rawValue, enabled: card.size(of: v) != nil)
            }, selected: target) { pick = $0 }
            Text(card.size(of: target).map { Library.formatBytes($0) } ?? "\u{2014}").font(Theme.monoSM).foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
            Button {
                portal.get(card, variant: target)
                choosing = false
            } label: { QButtonLabel(symbol: "arrow.down.to.line", title: "Get \(target.rawValue)") }
            .buttonStyle(QButtonStyle(kind: .primary))
            Button("") { choosing = false }.keyboardShortcut(.cancelAction).opacity(0).frame(width: 0, height: 0)
        }
    }
}
