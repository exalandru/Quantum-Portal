import AppKit
import SwiftUI

/// The installed bundle's icon when the app is installed, else the bundled PNG (plan D7).
struct AppIconView: View {
    let appId: String
    let installedURL: URL?
    let size: CGFloat

    var body: some View {
        if let image = Self.image(appId: appId, installedURL: installedURL) {
            Image(nsImage: image).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            Image(systemName: "app.dashed").resizable().scaledToFit().frame(width: size, height: size)
        }
    }

    static func image(appId: String, installedURL: URL?) -> NSImage? {
        if let installedURL { return NSWorkspace.shared.icon(forFile: installedURL.path) }
        guard let url = Bundle.module.url(forResource: appId, withExtension: "png", subdirectory: "img") else { return nil }
        return NSImage(contentsOf: url)
    }
}
