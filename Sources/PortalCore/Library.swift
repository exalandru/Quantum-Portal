import Foundation
import QuantumStore

public enum AppState: Sendable, Hashable {
    case installed(version: String)
    case notInstalled
}

public enum ModelState: Sendable, Hashable {
    /// The catalogue has no entry for this modelId.
    case notPublished
    case installed(Variant)
    case notInstalled
}

public struct VariantSize: Sendable, Hashable {
    public var variant: Variant
    /// Catalogue `totalBytes`, else `estimatedBytes`, else nil.
    public var bytes: Int64?
    public var isEstimate: Bool
    public init(variant: Variant, bytes: Int64?, isEstimate: Bool) { self.variant = variant; self.bytes = bytes; self.isEstimate = isEstimate }
}

public struct ModelRow: Sendable, Hashable, Identifiable {
    public var id: String { modelId }
    public var modelId: String
    public var displayName: String
    public var licenseLabel: String?
    public var clickThrough: Bool
    public var origin: Origin?
    public var optional: Bool
    public var defaultVariant: Variant
    public var variants: [VariantSize]
    public var state: ModelState
    /// appIds of the OTHER apps whose requirements name this model.
    public var alsoUsedBy: [String]
    /// Another process is downloading this model right now (store `downloads/` record, spec §4.4): shown instead of "Not installed".
    public var downloadingElsewhere: DownloadRecord? = nil
    public var installedVariant: Variant? {
        if case .installed(let v) = state { return v }
        return nil
    }
    public func size(of variant: Variant) -> Int64? { variants.first { $0.variant == variant }?.bytes }
}

public struct AppRow: Sendable, Hashable, Identifiable {
    public var id: String { entry.appId }
    public var entry: AppEntry
    public var state: AppState
    /// The release version when it is newer than the installed one.
    public var updateAvailable: String?
    /// What the Portal knows about the app's latest GitHub release (nil: not asked yet).
    public var lookup: ReleaseLookup?
    public var release: AppRelease? { lookup?.release }
    public var models: [ModelRow]
    /// Sum of the installed variants of the app's requirements; when none is installed, the sum of the
    /// default variants and `modelBytesAreDefaults == true`. nil when a counted size is unknown.
    public var modelBytes: Int64?
    public var modelBytesAreDefaults: Bool
}

/// Pure join of apps.json × catalogue × installs.json × detected bundles.
public enum Library {
    public static func rows(apps: AppsCatalogue, catalogue: Catalogue?, installs: Installs,
                            installedVersions: [String: String?], releases: [String: ReleaseLookup] = [:],
                            downloads: [DownloadRecord] = []) -> [AppRow] {
        let entries = Dictionary(uniqueKeysWithValues: (catalogue?.models ?? []).map { ($0.modelId, $0) })
        return apps.apps.map { app in
            let models = app.requirements.map { r in
                modelRow(r, app: app, apps: apps, entry: entries[r.modelId], installs: installs, downloads: downloads)
            }
            let state: AppState
            var update: String?
            if let found = installedVersions[app.bundleId] {
                state = .installed(version: found ?? "")
                if let found, let release = releases[app.appId]?.release, let have = AppVersion(found),
                   let want = AppVersion(release.version), want > have { update = release.version }
            } else {
                state = .notInstalled
            }
            let installed = models.filter { $0.installedVariant != nil }
            let counted: [(ModelRow, Variant)] = installed.isEmpty
                ? models.map { ($0, $0.defaultVariant) }
                : installed.map { ($0, $0.installedVariant!) }
            var total: Int64? = 0
            for (row, variant) in counted {
                guard let b = row.size(of: variant), let t = total else { total = nil; break }
                total = t + b
            }
            return AppRow(entry: app, state: state, updateAvailable: update, lookup: releases[app.appId], models: models,
                          modelBytes: total, modelBytesAreDefaults: installed.isEmpty && !models.isEmpty)
        }
    }

    static func modelRow(_ r: AppRequirement, app: AppEntry, apps: AppsCatalogue, entry: CatalogueEntry?,
                         installs: Installs, downloads: [DownloadRecord] = []) -> ModelRow {
        let others = apps.apps.filter { $0.appId != app.appId && $0.requirements.contains { $0.modelId == r.modelId } }
            .map(\.appId)
        let order: [Variant] = [.q8, .q6, .q4, .native]
        let variants: [VariantSize] = order.compactMap { v in
            guard let cv = entry?.variants[v.rawValue] else { return nil }
            return VariantSize(variant: v, bytes: cv.totalBytes ?? cv.estimatedBytes, isEstimate: cv.totalBytes == nil)
        }
        let state: ModelState
        if entry == nil {
            state = .notPublished
        } else {
            let mine = installs.requirements.filter { ($0.app == app.appId || $0.app == app.bundleId) && $0.modelId == r.modelId }
                .map(\.variant)
            let have = Set(installs.installed.filter { $0.modelId == r.modelId }.map(\.variant))
            if let v = order.first(where: { mine.contains($0) && have.contains($0) }) ?? order.first(where: { have.contains($0) }) {
                state = .installed(v)
            } else {
                state = .notInstalled
            }
        }
        return ModelRow(modelId: r.modelId, displayName: entry?.displayName ?? r.modelId,
                        licenseLabel: entry.map { $0.license.label ?? $0.license.name ?? $0.license.id },
                        clickThrough: entry?.license.acceptance == .clickThrough,
                        origin: entry?.origin, optional: r.optional, defaultVariant: r.defaultVariant,
                        variants: variants, state: state, alsoUsedBy: others,
                        downloadingElsewhere: state == .notInstalled ? downloads.first { $0.modelId == r.modelId } : nil)
    }

    public static func formatBytes(_ bytes: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowsNonnumericFormatting = false
        return f.string(fromByteCount: bytes)
    }
}
