import AppKit
import SwiftUI
import PortalCore
import QuantumUI

@main
struct QuantumPortalApp: App {
    @NSApplicationDelegateAdaptor(PortalAppDelegate.self) private var delegate
    private let seam: TestSeam

    init() {
        seam = TestSeam(arguments: ProcessInfo.processInfo.arguments)
        if seam.isolated { UserDefaults.standard.register(defaults: TestSeam.stateRestorationDefaults) }
    }

    var body: some Scene {
        // One main window: closing it quits the app (after a warning when work is in flight).
        Window("Quantum Portal", id: PortalAppDelegate.mainWindowID) {
            PortalWindow()
                .environment(delegate.model)
                .frame(minWidth: PortalMetrics.windowWidth, minHeight: PortalMetrics.windowHeight)
                .background(Theme.bg)
                .preferredColorScheme(.dark)
                .modifier(OpenMainWindowCapture(delegate: delegate))
                .modifier(IsolatedWindowState(isolated: seam.isolated))
                .task { await delegate.model.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: PortalMetrics.windowWidth, height: PortalMetrics.windowHeight)
    }
}

/// With `--defaults-suite`, the window must not write `NSWindow Frame <name>` into the standard domain:
/// AppKit does so for any window with a frame autosave name, on move, resize and close. An empty name turns
/// autosave off, and `isRestorable = false` keeps the window out of saved state (see `TestSeam.stateRestorationDefaults`).
struct IsolatedWindowState: ViewModifier {
    let isolated: Bool

    func body(content: Content) -> some View {
        if isolated {
            content.background(WindowIsolation())
        } else {
            content
        }
    }
}

private struct WindowIsolation: NSViewRepresentable {
    func makeNSView(context: Context) -> IsolationView { IsolationView() }
    func updateNSView(_ nsView: IsolationView, context: Context) {}
}

private final class IsolationView: NSView {
    private var updateObserver: NSObjectProtocol?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let updateObserver { NotificationCenter.default.removeObserver(updateObserver) }
        updateObserver = nil
        guard let window else { return }
        Self.isolate(window)
        // SwiftUI names the scene's window ("main") after this view attaches, so clear the name on every update.
        updateObserver = NotificationCenter.default.addObserver(forName: NSWindow.didUpdateNotification, object: window, queue: .main) { [weak window] _ in
            MainActor.assumeIsolated { window.map(Self.isolate) }
        }
    }

    private static func isolate(_ window: NSWindow) {
        window.setFrameAutosaveName("")
        window.isRestorable = false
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
        let downloading = model.ops.activeCount > 0
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = downloading ? "A model is downloading" : (running == 1 ? "An operation is in progress" : "\(running) operations are in progress")
        alert.informativeText = downloading
            ? "Quitting pauses it; it resumes next time (the part already downloaded is kept). Other operations in progress are stopped."
            : "Quitting stops it."
        alert.addButton(withTitle: "Quit")
        alert.addButton(withTitle: downloading ? "Keep downloading" : "Keep Working")
        if alert.runModal() == .alertFirstButtonReturn {
            if downloading { model.recordPausedDownloads() }
            return .terminateNow
        }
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
