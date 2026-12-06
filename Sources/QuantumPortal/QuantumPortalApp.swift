import AppKit
import SwiftUI
import QuantumUI

@main
struct QuantumPortalApp: App {
    @NSApplicationDelegateAdaptor(PortalAppDelegate.self) private var delegate

    var body: some Scene {
        // One main window: closing it quits the app (after a warning when work is in flight).
        Window("Quantum Portal", id: PortalAppDelegate.mainWindowID) {
            PortalWindow()
                .environment(delegate.model)
                .frame(minWidth: PortalMetrics.windowWidth, minHeight: PortalMetrics.windowHeight)
                .background(Theme.bg)
                .preferredColorScheme(.dark)
                .modifier(OpenMainWindowCapture(delegate: delegate))
                .task { await delegate.model.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: PortalMetrics.windowWidth, height: PortalMetrics.windowHeight)
    }
}

/// Hands SwiftUI's `openWindow` to the app delegate so it can bring the main window back.
private struct OpenMainWindowCapture: ViewModifier {
    let delegate: PortalAppDelegate
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear {
            let open = openWindow
            delegate.openMainWindow = { open(id: PortalAppDelegate.mainWindowID) }
        }
    }
}

@MainActor
final class PortalAppDelegate: NSObject, NSApplicationDelegate {
    static let mainWindowID = "main"

    let model = PortalModel()
    var openMainWindow: (() -> Void)?

    /// Closing the main window is quitting the Portal.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Covers ⌘Q and the last window closing: warn while downloads, app installs or a store move run.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let running = model.runningCount
        guard running > 0 else { return .terminateNow }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = running == 1 ? "An operation is in progress" : "\(running) operations are in progress"
        alert.informativeText = "Quitting stops them. Model downloads resume where they stopped the next time you get them."
        alert.addButton(withTitle: "Keep Working")
        alert.addButton(withTitle: "Quit Anyway")
        if alert.runModal() == .alertSecondButtonReturn { return .terminateNow }
        // The window may already be closed (close button): bring it back so the work stays visible.
        if !hasVisibleMainWindow(sender) { openMainWindow?() }
        return .terminateCancel
    }

    /// Dock click with no window open reopens the main window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { openMainWindow?() }
        return true
    }

    private func hasVisibleMainWindow(_ app: NSApplication) -> Bool {
        app.windows.contains { $0.isVisible && $0.canBecomeMain }
    }
}
