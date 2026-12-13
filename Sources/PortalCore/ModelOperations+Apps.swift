import Foundation
@_exported import QuantumModels
import QuantumStore

// The generic model operations live in QuantumKit (`QuantumModels`); what needs the Portal's apps catalogue stays here.

extension RemovalPlan {
    /// The plan of a removal, from the store's requirement records. `appNames` are the installed apps that hold one (the
    /// Kit's sentence names them); the plan removes every record on an installed variant, so the records of apps that are
    /// gone leave with the model. A model whose manifest cannot be read is still removable (nothing to count).
    public static func make(modelId: String, installs: Installs, installed: [InstalledBlobs],
                            installedBundleIds: Set<String>, names: [String: String]) -> RemovalPlan? {
        let records = installs.installed.filter { $0.modelId == modelId }.map(\.variant)
        let variants = installed.filter { $0.modelId == modelId }.map(\.variant)
        let use = ModelUsage.use(modelId: modelId, installedVariants: variants.isEmpty ? records : variants,
                                 requirements: installs.requirements, installedBundleIds: installedBundleIds, names: names,
                                 rules: RequirementRules(apps: nil))   // the plan names who uses it; the lock is the card's
        if var plan = make(modelId: modelId, installs: installs, installed: installed, appNames: use.neededBy) {
            plan.requirements = use.requirements
            return plan
        }
        guard !records.isEmpty else { return nil }
        return RemovalPlan(modelId: modelId, variants: records, requirements: use.requirements, appNames: use.neededBy, bytesFreed: 0)
    }
}

extension ModelOperations {
    /// The apps that get a requirement when a model is fetched from the Models view (decision D-b).
    public static func holders(modelId: String, apps: AppsCatalogue, fallbackApp: String) -> [AppHolder] {
        let list = apps.apps.compactMap { app -> AppHolder? in
            guard let r = app.requirements.first(where: { $0.modelId == modelId }) else { return nil }
            return AppHolder(app: app.bundleId, minRelease: r.minRelease)
        }
        return list.isEmpty ? [AppHolder(app: fallbackApp, minRelease: 1)] : list
    }
}
