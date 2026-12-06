import SwiftUI
import QuantumUI

/// Sizes the mockup states explicitly (`qp-main.html`, layout B). Everything else comes from `Theme`.
enum PortalMetrics {
    static let windowWidth: CGFloat = 1280
    static let windowHeight: CGFloat = 820
    static let listWidth: CGFloat = 300
    static let rowIcon: CGFloat = 44
    static let heroIcon: CGFloat = 112
    static let heroHeight: CGFloat = 230
    static let tagIcon: CGFloat = Theme.iconL
    static let sizeColumn: CGFloat = 72
    static let stateColumn: CGFloat = 150
}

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
