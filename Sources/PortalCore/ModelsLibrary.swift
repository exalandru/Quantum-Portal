import Foundation
import QuantumStore

/// Model type shown in Models (spec §3.1 `category`). Unknown or absent values are `other`.
public enum ModelCategory: String, Sendable, Hashable, CaseIterable {
    case image, video, upscaling, music, language
    case textEncoder = "text-encoder"
    case other

    public init(raw: String?) { self = raw.flatMap(ModelCategory.init(rawValue:)) ?? .other }

    public var title: String {
        switch self {
        case .image: return "Image generation"
        case .video: return "Video generation"
        case .upscaling: return "Upscaling"
        case .music: return "Music & audio"
        case .language: return "Language models"
        case .textEncoder: return "Text encoders"
        case .other: return "Other"
        }
    }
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
    public var category: ModelCategory { ModelCategory(raw: entry.category) }
    public var installedVariants: [Variant]
    /// Distinct blob bytes of the installed variants (nil when not installed).
    public var installedBytes: Int64?
    public var variants: [VariantSize]
    /// appIds of every app whose apps.json list the model, in apps.json order.
    public var listedBy: [String]
    /// The subset of `listedBy` that is installed on this Mac.
    public var neededBy: [String]
    public var isInstalled: Bool { !installedVariants.isEmpty }
    /// The variant a card shows: the installed one, else the first requirement default, else the smallest listed.
    public var installedVariant: Variant? { installedVariants.first }
    public var isFixed: Bool { variants.allSatisfy { $0.variant == .native } }
    public func size(of v: Variant) -> Int64? { variants.first { $0.variant == v }?.bytes }
}

/// Pure join for the Models view.
public enum ModelsLibrary {
    public static func cards(catalogue: Catalogue?, apps: AppsCatalogue, installs: Installs,
                             installed: [InstalledBlobs], installedAppIds: Set<String>,
                             filter: ModelFilter = .all, category: ModelCategory? = nil) -> [ModelCard] {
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
            return ModelCard(entry: e, installedVariants: have, installedBytes: have.isEmpty ? nil : blobs.values.reduce(0, +),
                             variants: sizes, listedBy: listing.map(\.appId),
                             neededBy: listing.map(\.appId).filter { installedAppIds.contains($0) })
        }
        let kept = cards.filter { c in
            switch filter {
            case .all: return true
            case .published: return c.entry.origin == .published && c.isInstalled
            case .converted: return c.entry.origin == .localConversion
            case .available: return !c.isInstalled
            }
        }.filter { category == nil || $0.category == category }
        // Installed first (stable within each group).
        return kept.filter(\.isInstalled) + kept.filter { !$0.isInstalled }
    }

    /// Categories present in `cards`, in `ModelCategory.allCases` order, with their counts.
    public static func categoryCounts(_ cards: [ModelCard]) -> [(category: ModelCategory, count: Int)] {
        ModelCategory.allCases.compactMap { c in
            let n = cards.filter { $0.category == c }.count
            return n == 0 ? nil : (c, n)
        }
    }
}
