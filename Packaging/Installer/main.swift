import AppKit

@MainActor
final class InstallationGuide: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let installer = Installer(installation: Installation(
        source: Bundle.main.bundleURL.appendingPathComponent(Installation.payloadPath),
        destination: URL(fileURLWithPath: "/Applications/Whisprout.app")))
    private lazy var window = installer.makeWindow(delegate: self)

    func applicationDidFinishLaunching(_ notification: Notification) {
        installer.check()
        show()
    }

    private func show() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        installer.inProgress ? .terminateCancel : .terminateNow
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { !installer.inProgress }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
let guide = MainActor.assumeIsolated { InstallationGuide() }
app.delegate = guide
app.setActivationPolicy(.regular)
app.run()
