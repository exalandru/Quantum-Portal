import Foundation
@_exported import QuantumModels
import QuantumStore

// The generic model operations live in QuantumKit (`QuantumModels`); what needs the Portal's apps catalogue stays here.

extension RemovalPlan {
    public static func make(modelId: String, installs: Installs, installed: [InstalledBlobs], apps: AppsCatalogue) -> RemovalPlan? {
        let names = apps.apps.filter { a in a.requirements.contains { $0.modelId == modelId } }.map(\.displayName)
        return make(modelId: modelId, installs: installs, installed: installed, appNames: names)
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
