import SwiftUI
import AppKit

final class Application: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var state: Dictation!
    private var window: NSWindow!
    private var statusItem: NSStatusItem!
    private let assistant = PermissionGuide()
    private var hud: NSPanel?
    private var hide: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        if let existing = others.first(where: { $0 != .current && $0.isFinishedLaunching }) {
            existing.activate(options: [])
            NSApp.terminate(nil)
            return
        }
        state = Dictation()
        state.guide = { [weak self] permission in
            guard let self else { return }
            self.assistant.hide()
            if let permission {
                self.assistant.show(permission, state: self.state)
            }
        }
        state.openMain = { [weak self] in self?.show() }
        state.showHUD = { [weak self] title in self?.overlay(title) }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Whisprout")
        statusItem.button?.toolTip = tr("Whisprout · 声芽", "Whisprout")
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu

        let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 486, height: 570),
                             styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: panel, queue: .main) { [weak self] _ in
            self?.state.endKeyCapture()
            self?.state.editingDictionary = false
            self?.state.preferences = false
        }
        panel.title = "Whisprout"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.backgroundColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(srgbRed: 0.09, green: 0.12, blue: 0.115, alpha: 1)
                : NSColor(srgbRed: 0.958, green: 0.974, blue: 0.966, alpha: 1)
        }
        panel.isMovableByWindowBackground = true
        panel.contentView = NSHostingView(rootView: Home(state: state))
        panel.center()
        window = panel
        let returning = UserDefaults.standard.bool(forKey: "returnToSetup")
        UserDefaults.standard.removeObject(forKey: "returnToSetup")
        if !runningFromImage {
            if let pending = Plan.pending { state.prepare(pending) }
            else if let plan = Plan.saved { state.prepare(plan, install: false) }
        }
        if returning || runningFromImage || Plan.pending != nil || Plan.saved == nil || !state.login || !state.accessibility || !state.mic || state.conflict { show() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        state?.refresh()
    }

    func applicationWillTerminate(_ notification: Notification) {
        state?.runtime.stop()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func item(_ title: String, _ action: Selector?, _ enabled: Bool = true) {
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
            entry.target = self
            entry.isEnabled = enabled
            menu.addItem(entry)
        }
        item("\(state.status)  ·  \(state.trigger.title)", nil, false)
        menu.addItem(.separator())
        item(tr("复制上一次听写    ⌃⌥C", "Copy last dictation    ⌃⌥C"), #selector(copyLast), !state.last.isEmpty)
        item(tr("打开 Whisprout", "Open Whisprout"), #selector(show))
        item(tr("设置…", "Settings…"), #selector(preferences), !state.active && !runningFromImage && state.phase != .preparing)
        menu.addItem(.separator())
        item(tr("退出 Whisprout", "Quit Whisprout"), #selector(quit))
    }

    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func copyLast() { state.copyLast() }
    @objc private func preferences() { state.endKeyCapture(); show(); state.preferences = true }

    @objc private func show() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func overlay(_ title: String) {
        hide?.cancel()
        let panel = hud ?? NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered, defer: false)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = !state.active
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: CapsuleHUD(state: state, title: title))
        panel.setContentSize(panel.contentView!.fittingSize)
        let visible = NSScreen.main?.visibleFrame ?? window.frame
        panel.setFrameOrigin(NSPoint(x: visible.midX - panel.frame.width / 2, y: visible.minY + 36))
        panel.orderFrontRegardless()
        panel.displayIfNeeded()
        hud = panel
        if !state.active || title == tr("已取消", "Cancelled") {
            let work = DispatchWorkItem { [weak panel] in panel?.orderOut(nil) }
            hide = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.7, execute: work)
        }
    }
}

let application = NSApplication.shared
let delegate = Application()
application.delegate = delegate
application.run()
