import SwiftUI
import QuantumUI

@main
struct QuantumPortalApp: App {
    @State private var model = PortalModel()

    var body: some Scene {
        WindowGroup("Quantum Portal") {
            PortalWindow()
                .environment(model)
                .frame(minWidth: PortalMetrics.windowWidth, minHeight: PortalMetrics.windowHeight)
                .background(Theme.bg)
                .preferredColorScheme(.dark)
                .task { await model.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: PortalMetrics.windowWidth, height: PortalMetrics.windowHeight)
    }
}
