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
    /// appIds of every app whose apps.json list the model, in apps.json order (icons, Get holders).
    public var listedBy: [String]
    /// Display names of the apps installed on this Mac that hold a requirement record for an installed variant of the
    /// model (`installs.json`, via `ModelUsage`). An unknown bundle id is shown as itself.
    public var neededBy: [String]
    /// The subset of `neededBy` whose app says it cannot work without the model (`RequirementRules`): these lock it.
    public var requiredBy: [String] = []
    /// The model is installed but the catalogue no longer offers it (shown under Other, removable).
    public var retired: Bool = false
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
    /// Locked while an installed app that cannot work without it holds a requirement record for it. A model an installed
    /// app merely uses (optional) is removable: the confirmation names the app.
    public var isLocked: Bool { !requiredBy.isEmpty }
    public var isRemovable: Bool { !isLocked }
    /// What deleting the app does: nothing to the model. It stays until it is removed here once no installed app needs it.
    static let lockSentence = "it stays while the app is installed"
    /// Trash button help: "Remove…", or why it is locked.
    public var removeHelp: String {
        isLocked ? "Needed by \(ModelCard.list(requiredBy)) \u{00B7} \(ModelCard.lockSentence)" : "Remove\u{2026}"
    }
    /// The card's 'why' line for an installed model.
    public var whyLine: String {
        let needed = isLocked ? "Needed by \(ModelCard.list(requiredBy)) \u{00B7} \(ModelCard.lockSentence)"
                   : neededBy.isEmpty ? nil : "Used by \(ModelCard.list(neededBy)) \u{00B7} optional"
        // A locally converted model was never in the catalogue: only a published one can have left it.
        if retired, entry.origin == .published { return ["No longer in the catalogue.", needed].compactMap { $0 }.joined(separator: " ") }
        return needed ?? "No installed app needs it."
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

/// Who needs a model, read from the store's requirement records (`installs.json`), not from the bundled apps.json.
public struct ModelUse: Equatable, Sendable {
    /// Display names of the installed apps that hold a requirement for an installed variant, sorted by name.
    public var neededBy: [String]
    /// The subset of `neededBy` that cannot work without the model (`RequirementRules`): these lock it.
    public var requiredBy: [String] = []
    /// Every requirement record on an installed variant: removing the model removes them all, so the records of
    /// apps that are no longer installed do not stay behind.
    public var requirements: [InstallRequirement]
    /// The records whose app is not installed any more (they do not lock the model).
    public var stale: [InstallRequirement]
    public var locked: Bool { !requiredBy.isEmpty }
}

/// Whether an app can work without a model. The store's requirement records do not say it, so the answer comes from the
/// app itself: the `quantum-requirements.json` inside the INSTALLED bundle (the truth for that version of the app), then
/// the row of the bundled apps.json, and with neither the model counts as required (an unknown app is never broken by
/// a guess).
public struct RequirementRules: Sendable, Equatable {
    /// bundle id -> model id -> optional, read from each installed app's own bundle.
    public var own: [String: [String: Bool]]
    /// bundle id -> model id -> optional, from the bundled apps.json.
    public var listed: [String: [String: Bool]]

    public init(own: [String: [String: Bool]] = [:], apps: AppsCatalogue?) {
        self.own = own
        var listed: [String: [String: Bool]] = [:]
        for a in apps?.apps ?? [] {
            listed[a.bundleId] = Dictionary(a.requirements.map { ($0.modelId, $0.optional) }, uniquingKeysWith: { a, b in a && b })
        }
        self.listed = listed
    }

    public func isRequired(app: String, modelId: String) -> Bool {
        // The installed app's own list wins; a model it does not list is one it no longer asks for.
        if let mine = own[app] { return mine[modelId].map { !$0 } ?? false }
        if let optional = listed[app]?[modelId] { return !optional }
        return true
    }

    /// `Contents/Resources/quantum-requirements.json` of an installed app: model id -> optional. nil when the app has
    /// none or it cannot be read (the caller then falls back to apps.json). A row without `optional` is required.
    public static func read(appURL: URL) -> [String: Bool]? {
        let url = appURL.appendingPathComponent("Contents/Resources/quantum-requirements.json")
        guard let data = try? Data(contentsOf: url),
              let top = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = top["models"] as? [[String: Any]] else { return nil }
        var out: [String: Bool] = [:]
        for m in models {
            guard let id = m["modelId"] as? String else { continue }
            out[id] = (out[id] ?? true) && ((m["optional"] as? Bool) ?? false)
        }
        return out
    }
}

public enum ModelUsage {
    /// - Parameters:
    ///   - installedVariants: the variants of the model that are installed; a record for another variant is ignored.
    ///   - installedBundleIds: bundle ids of the apps found on this Mac.
    ///   - names: bundle id -> display name (apps.json), used only to turn an id into a name.
    public static func use(modelId: String, installedVariants: [Variant], requirements: [InstallRequirement],
                           installedBundleIds: Set<String>, names: [String: String], rules: RequirementRules) -> ModelUse {
        let mine = requirements.filter { $0.modelId == modelId && installedVariants.contains($0.variant) }
        let live = mine.filter { installedBundleIds.contains($0.app) }
        var shown: [String] = [], required: [String] = []
        for r in live {
            let name = names[r.app] ?? r.app
            if !shown.contains(name) { shown.append(name) }
            if rules.isRequired(app: r.app, modelId: modelId), !required.contains(name) { required.append(name) }
        }
        shown.sort { $0.localizedStandardCompare($1) == .orderedAscending }
        required.sort { $0.localizedStandardCompare($1) == .orderedAscending }
        return ModelUse(neededBy: shown, requiredBy: required, requirements: mine,
                        stale: mine.filter { !installedBundleIds.contains($0.app) })
    }

    /// The bundle ids among `candidates` that are installed on this Mac. Portal itself is never one: it holds requirement
    /// records only as the fallback holder of a download, and must not lock a model for good.
    public static func installedBundleIds(candidates: [String], ownBundleId: String?, isInstalled: (String) -> Bool) -> Set<String> {
        Set(candidates.filter { $0 != ownBundleId && isInstalled($0) })
    }

    public static func names(apps: AppsCatalogue?) -> [String: String] {
        Dictionary((apps?.apps ?? []).map { ($0.bundleId, $0.displayName) }, uniquingKeysWith: { a, _ in a })
    }
}

/// Pure join for the Models view.
public enum ModelsLibrary {
    public static func cards(catalogue: Catalogue?, apps: AppsCatalogue, installs: Installs,
                             installed: [InstalledBlobs], installedBundleIds: Set<String>,
                             rules: RequirementRules? = nil,
                             downloads: [DownloadRecord] = [], filter: ModelFilter = .all) -> [ModelCard] {
        let order: [Variant] = [.q8, .q6, .q4, .native]
        let rules = rules ?? RequirementRules(apps: apps)   // without the installed bundles: apps.json, else required
        let names = ModelUsage.names(apps: apps)
        let catalogueCards: [ModelCard] = (catalogue?.models ?? []).map { e in
            let mine = installed.filter { $0.modelId == e.modelId }
            let have = order.filter { v in mine.contains { $0.variant == v } }
            var blobs: [String: Int64] = [:]
            for m in mine { blobs.merge(m.blobs) { a, _ in a } }
            let listing = apps.apps.filter { a in a.requirements.contains { $0.modelId == e.modelId } }
            let use = ModelUsage.use(modelId: e.modelId, installedVariants: have, requirements: installs.requirements,
                                     installedBundleIds: installedBundleIds, names: names, rules: rules)
            let sizes: [VariantSize] = order.compactMap { v in
                guard let cv = e.variants[v.rawValue] else { return nil }
                return VariantSize(variant: v, bytes: cv.totalBytes ?? cv.estimatedBytes, isEstimate: cv.totalBytes == nil)
            }
            return ModelCard(entry: e, usedBy: ModelSection(kind: e.modelKind) == .text ? usedBy(e.modelId, apps: apps, catalogue: catalogue) : [],
                             installedVariants: have, installedBytes: have.isEmpty ? nil : blobs.values.reduce(0, +),
                             variants: sizes, listedBy: listing.map(\.appId),
                             neededBy: use.neededBy, requiredBy: use.requiredBy,
                             downloadingElsewhere: have.isEmpty ? downloads.first { $0.modelId == e.modelId } : nil)
        }
        let cards = catalogueCards + retiredCards(catalogue: catalogue, installs: installs, installed: installed, apps: apps,
                                                  installedBundleIds: installedBundleIds, names: names, rules: rules, order: order)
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

    /// Installed models that match no catalogue entry (withdrawn or renamed): one card each, in the `Other` section,
    /// with the same Remove action and lock rule. Only when a catalogue is known: without one nothing can be called
    /// withdrawn.
    static func retiredCards(catalogue: Catalogue?, installs: Installs, installed: [InstalledBlobs], apps: AppsCatalogue,
                             installedBundleIds: Set<String>, names: [String: String], rules: RequirementRules,
                             order: [Variant]) -> [ModelCard] {
        guard let catalogue else { return [] }
        let known = Set(catalogue.models.map(\.modelId))
        var ids: [String] = []
        for m in installs.installed where !known.contains(m.modelId) && !ids.contains(m.modelId) { ids.append(m.modelId) }
        return ids.map { id in
            let records = installs.installed.filter { $0.modelId == id }
            let have = order.filter { v in records.contains { $0.variant == v } }
            let mine = installed.filter { $0.modelId == id }
            var blobs: [String: Int64] = [:]
            for m in mine { blobs.merge(m.blobs) { a, _ in a } }
            let first = records[0]
            let entry = CatalogueEntry(modelId: id, displayName: namesOfModelsOutsideTheCatalogue[id] ?? id, origin: first.origin,
                                       license: CatalogueLicense(id: first.licenseId ?? "unknown", acceptance: .none), variants: [:])
            let use = ModelUsage.use(modelId: id, installedVariants: have, requirements: installs.requirements,
                                     installedBundleIds: installedBundleIds, names: names, rules: rules)
            return ModelCard(entry: entry, usedBy: [], installedVariants: have, installedBytes: mine.isEmpty ? nil : blobs.values.reduce(0, +),
                             variants: [], listedBy: apps.apps.filter { a in a.requirements.contains { $0.modelId == id } }.map(\.appId),
                             neededBy: use.neededBy, requiredBy: use.requiredBy, retired: true)
        }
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
                         installedCount: mine.filter(\.isInstalled).count, catalogueCount: mine.filter { !$0.retired }.count)
        }
    }
}
