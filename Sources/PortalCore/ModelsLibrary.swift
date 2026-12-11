import Foundation
import QuantumStore

/// A section of the Models view (spec §3.2 `kind`; mockup `qp-models-grouped.html`). Order and titles are the mockup's.
/// An absent or unknown `kind` is `other`, a section shown only when a model lands in it.
public enum ModelSection: String, Sendable, Hashable, CaseIterable {
    case video, image, upscaler, music, text, safety, other

    public init(kind: ModelKind?) { self = kind.flatMap { ModelSection(rawValue: $0.rawValue) } ?? .other }

    public var title: String {
        switch self {
        case .video: return "Video"
        case .image: return "Image"
        case .upscaler: return "Upscalers"
        case .music: return "Music & audio"
        case .text: return "Text encoders & Prompt rewriters"
        case .safety: return "Safety"
        case .other: return "Other"
        }
    }

    /// The five sections that always exist, in display order.
    public static let standard: [ModelSection] = [.video, .image, .upscaler, .music, .text, .safety]
}

public enum ModelFilter: Sendable, Hashable, CaseIterable {
    case all, published, converted, available
    public var title: String {
        switch self {
        case .all: return "All"
        case .published: return "Published"
        case .converted: return "Converted on this Mac"
        case .available: return "Available"
        }
    }
}

public struct ModelCard: Sendable, Hashable, Identifiable {
    public var id: String { modelId }
    public var entry: CatalogueEntry
    public var modelId: String { entry.modelId }
    public var section: ModelSection { ModelSection(kind: entry.modelKind) }
    /// Text encoders and rewriters only: display names of the models that need this one (apps.json requirements of
    /// one `group`, e.g. the H3-Image encoder is grouped with MiniMax H3-Image). Empty = no particular model (a
    /// generic rewriter): the card then names the apps that list it.
    public var usedBy: [String]
    public var installedVariants: [Variant]
    /// Distinct blob bytes of the installed variants (nil when not installed).
    public var installedBytes: Int64?
    public var variants: [VariantSize]
    /// appIds of every app whose apps.json list the model, in apps.json order.
    public var listedBy: [String]
    /// The subset of `listedBy` that is installed on this Mac.
    public var neededBy: [String]
    /// Another process (a suite app) is downloading this model right now (store `downloads/` record, spec §4.4).
    public var downloadingElsewhere: DownloadRecord? = nil
    public var isInstalled: Bool { !installedVariants.isEmpty }
    /// The variant a card shows: the installed one, else the first requirement default, else the smallest listed.
    public var installedVariant: Variant? { installedVariants.first }
    public var isFixed: Bool { variants.allSatisfy { $0.variant == .native } }
    public func size(of v: Variant) -> Int64? { variants.first { $0.variant == v }?.bytes }
    /// The quantizations a user can pick between, in segmented order (q8, q6, q4); native/fixed models have none.
    public static let pickable: [Variant] = [.q8, .q6, .q4]
    /// A not-installed model with more than one quantization asks which one before Get; anything else is one click.
    public var offersVariantChoice: Bool { !isInstalled && ModelCard.pickable.filter { size(of: $0) != nil }.count > 1 }
    /// Display names of the installed apps whose requirement row for this model is NOT optional (apps.json order).
    public func requiredBy(apps: AppsCatalogue?) -> [String] {
        (apps?.apps ?? []).filter { a in
            neededBy.contains(a.appId) && a.requirements.contains { $0.modelId == modelId && !$0.optional }
        }.map(\.displayName)
    }
    /// Removable from Portal unless an installed app lists the model as required (optional-only or unlisted = removable).
    public func isRemovable(apps: AppsCatalogue?) -> Bool { requiredBy(apps: apps).isEmpty }
    /// Trash button help: "Remove…", or why it is locked.
    public func removeHelp(apps: AppsCatalogue?) -> String {
        let names = requiredBy(apps: apps)
        return names.isEmpty ? "Remove\u{2026}" : "Needed by \(ModelCard.list(names)) \u{00B7} removed with the app"
    }
    /// The card's 'why' line for an installed model.
    public func whyLine(apps: AppsCatalogue?) -> String {
        let used = neededBy.compactMap { id in apps?.apps.first { $0.appId == id }?.displayName }
        guard !used.isEmpty else { return "No installed app needs it." }
        let required = requiredBy(apps: apps)
        if required.isEmpty { return "Used by \(ModelCard.list(used)) \u{00B7} optional" }
        return "Needed by \(ModelCard.list(required)) \u{00B7} removed with the app"
    }
    static func list(_ n: [String]) -> String {
        n.count <= 1 ? (n.first ?? "") : n.dropLast().joined(separator: ", ") + " and " + n.last!
    }
    /// The ★ variant: the first app requirement default for this model that the catalogue offers, else the first listed.
    public func recommendedVariant(apps: AppsCatalogue?) -> Variant {
        for a in apps?.apps ?? [] {
            if let r = a.requirements.first(where: { $0.modelId == modelId }), size(of: r.defaultVariant) != nil || variants.isEmpty {
                return r.defaultVariant
            }
        }
        return variants.first?.variant ?? .q8
    }
}

/// Pure join for the Models view.
public enum ModelsLibrary {
    public static func cards(catalogue: Catalogue?, apps: AppsCatalogue, installs: Installs,
                             installed: [InstalledBlobs], installedAppIds: Set<String>,
                             downloads: [DownloadRecord] = [], filter: ModelFilter = .all) -> [ModelCard] {
        let order: [Variant] = [.q8, .q6, .q4, .native]
        let cards: [ModelCard] = (catalogue?.models ?? []).map { e in
            let mine = installed.filter { $0.modelId == e.modelId }
            let have = order.filter { v in mine.contains { $0.variant == v } }
            var blobs: [String: Int64] = [:]
            for m in mine { blobs.merge(m.blobs) { a, _ in a } }
            let listing = apps.apps.filter { a in a.requirements.contains { $0.modelId == e.modelId } }
            let sizes: [VariantSize] = order.compactMap { v in
                guard let cv = e.variants[v.rawValue] else { return nil }
                return VariantSize(variant: v, bytes: cv.totalBytes ?? cv.estimatedBytes, isEstimate: cv.totalBytes == nil)
            }
            return ModelCard(entry: e, usedBy: ModelSection(kind: e.modelKind) == .text ? usedBy(e.modelId, apps: apps, catalogue: catalogue) : [],
                             installedVariants: have, installedBytes: have.isEmpty ? nil : blobs.values.reduce(0, +),
                             variants: sizes, listedBy: listing.map(\.appId),
                             neededBy: listing.map(\.appId).filter { installedAppIds.contains($0) },
                             downloadingElsewhere: have.isEmpty ? downloads.first { $0.modelId == e.modelId } : nil)
        }
        let kept = cards.filter { c in
            switch filter {
            case .all: return true
            case .published: return c.entry.origin == .published && c.isInstalled
            case .converted: return c.entry.origin == .localConversion
            case .available: return !c.isInstalled
            }
        }
        // Installed first, then by name (the mockup's order inside a section; stable for equal names).
        func byName(_ x: ModelCard, _ y: ModelCard) -> Bool {
            x.entry.displayName.localizedStandardCompare(y.entry.displayName) == .orderedAscending
        }
        return kept.filter(\.isInstalled).sorted(by: byName) + kept.filter { !$0.isInstalled }.sorted(by: byName)
    }

    /// Models that are not in the catalogue (a local conversion is named by its app's converter, not by a catalogue
    /// entry) but that a text encoder is grouped with: their card name. Everything else is read from the catalogue.
    public static let namesOfModelsOutsideTheCatalogue: [String: String] = [
        "minimax-h3-image": "MiniMax H3-Image",
        "anima": "Anima",
    ]

    /// The models a text encoder / rewriter serves: in every app that lists it with a `group`, the other requirements of
    /// that group which are not text models themselves (HeartMuLa 3B for its tokenizer, H3-Image for its encoder).
    static func usedBy(_ modelId: String, apps: AppsCatalogue, catalogue: Catalogue?) -> [String] {
        var names: [String] = []
        for app in apps.apps {
            guard let mine = app.requirements.first(where: { $0.modelId == modelId }), let group = mine.group else { continue }
            for r in app.requirements where r.group == group && r.modelId != modelId {
                let entry = catalogue?.models.first { $0.modelId == r.modelId }
                if entry?.modelKind == .text { continue }
                let name = entry?.displayName ?? namesOfModelsOutsideTheCatalogue[r.modelId] ?? group
                if !names.contains(name) { names.append(name) }
            }
        }
        return names
    }

    /// One section of the view: the cards that pass the filters, plus the unfiltered counts shown in its header.
    public struct Group: Sendable, Hashable, Identifiable {
        public var id: ModelSection { section }
        public var section: ModelSection
        public var cards: [ModelCard]
        public var installedCount: Int
        public var catalogueCount: Int
    }

    /// The sections in display order. The five standard ones are always present (an empty one says so); `Other` only when
    /// some model has no known kind. `visible` = cards after the filters, `all` = every catalogue card (header counts).
    public static func groups(visible: [ModelCard], all: [ModelCard]) -> [Group] {
        var sections = ModelSection.standard
        if all.contains(where: { $0.section == .other }) { sections.append(.other) }
        return sections.map { s in
            let mine = all.filter { $0.section == s }
            return Group(section: s, cards: visible.filter { $0.section == s },
                         installedCount: mine.filter(\.isInstalled).count, catalogueCount: mine.count)
        }
    }
}
