import AppKit
import QuantumModels
import SwiftUI

/// The suite icon of an app (`QuantumModels` resources, `img/<appId>.png`: one home for the Portal and the in-app Models sheet), installed or not.
/// The Portal wears per-app colours the apps' own bundles do not carry yet, so it never reads the
/// installed bundle's icon (`.hermes/mockups/qp-icon-colors.html`, variant A).
struct AppIconView: View {
    let appId: String
    let size: CGFloat

    var body: some View {
        if let image = Self.image(appId: appId) {
            Image(nsImage: image).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            Image(systemName: "app.dashed").resizable().scaledToFit().frame(width: size, height: size)
        }
    }

    static func image(appId: String) -> NSImage? { SuiteApp.icon(id: appId) }
}
