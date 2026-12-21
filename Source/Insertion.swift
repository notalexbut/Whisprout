import AppKit
import Carbon.HIToolbox

/// Snapshot the destination, never its text or the clipboard, when recording begins.
struct Destination {
    let pid: pid_t
    let window: AXUIElement?
    let number: CGWindowID?
    let field: AXUIElement?
    let role: String?
    let identifier: String?
    let frame: CGRect?
    let secure: Bool
    let web: Bool
    var editable: Bool {
        ["AXTextArea", "AXTextField", "AXComboBox", "AXSearchField"].contains(role ?? "")
    }
    static func read(_ element: AXUIElement?, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard let element, AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }
    private static func element(_ parent: AXUIElement, _ key: String) -> AXUIElement? {
        guard let value = read(parent, key), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
    private static func bounds(_ field: AXUIElement?) -> CGRect? {
        var origin = CGPoint.zero, size = CGSize.zero
        guard let pos = read(field, kAXPositionAttribute), let dim = read(field, kAXSizeAttribute),
              CFGetTypeID(pos) == AXValueGetTypeID(), CFGetTypeID(dim) == AXValueGetTypeID(),
              AXValueGetValue(pos as! AXValue, .cgPoint, &origin),
              AXValueGetValue(dim as! AXValue, .cgSize, &size), size.width > 0, size.height > 0 else { return nil }
        return CGRect(origin: origin, size: size)
    }
    private static func frontWindow(_ pid: pid_t) -> CGWindowID? {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]]
        return list?.first {
            $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowLayer as String] as? Int == 0
        }?[kCGWindowNumber as String] as? CGWindowID
    }
    static func current(prepare: Bool = false) -> Destination? {
        guard let front = NSWorkspace.shared.frontmostApplication, front != .current,
              AXIsProcessTrusted() else { return nil }
        let pid = front.processIdentifier
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.08)
        let electron = front.bundleIdentifier == "com.openai.codex" ||
            front.bundleURL.map { FileManager.default.fileExists(atPath:
                $0.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path) } == true
        if prepare && electron {
            _ = AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }
        let window = element(app, kAXFocusedWindowAttribute)
        var field = element(app, kAXFocusedUIElementAttribute)
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.08)
        if field == nil, let candidate = element(system, kAXFocusedUIElementAttribute) {
            var owner: pid_t = -1
            if AXUIElementGetPid(candidate, &owner) == .success && owner == pid { field = candidate }
        }
        if let field { AXUIElementSetMessagingTimeout(field, 0.08) }
        let role = read(field, kAXRoleAttribute) as? String
        let subrole = read(field, kAXSubroleAttribute) as? String
        let name = read(field, "AXDOMIdentifier") as? String ?? read(field, kAXIdentifierAttribute) as? String
        let web = electron || ["com.google.Chrome","com.apple.Safari","company.thebrowser.Browser",
                                "org.mozilla.firefox","com.microsoft.edgemac"].contains(front.bundleIdentifier ?? "")
        return Destination(pid: pid, window: window, number: frontWindow(pid), field: field, role: role,
                           identifier: name, frame: bounds(field),
                           secure: subrole == "AXSecureTextField" || IsSecureEventInputEnabled(), web: web)
    }

    func accepts(_ next: Destination) -> Bool {
        guard !secure, !next.secure, pid == next.pid else { return false }
        if let number, let other = next.number, number != other { return false }
        let sameWindow: Bool
        if let window, let other = next.window {
            guard CFEqual(window, other) else { return false }
            sameWindow = true
        } else { sameWindow = number != nil && number == next.number }
        if let field, let other = next.field, CFEqual(field, other) { return true }
        guard sameWindow, web, next.web else { return false }
        // Chromium can expose just the document until its accessibility tree is ready.
        let containers = ["","AXGroup","AXWebArea","AXWindow","AXScrollArea","AXApplication"]
        if containers.contains(role ?? "") {
            return next.editable || containers.contains(next.role ?? "")
        }
        guard editable, next.editable, role == next.role else { return false }
        if let identifier, !identifier.isEmpty, let second = next.identifier {
            return identifier == second
        }
        guard let frame, let other = next.frame else { return false }
        return abs(frame.minX - other.minX) < 3 && abs(frame.minY - other.minY) < 3 &&
               abs(frame.width - other.width) < 3 && abs(frame.height - other.height) < 3
    }

    struct Marker: Equatable {
        let count: Int?
        let selection: CFRange?
        static func == (a: Self, b: Self) -> Bool {
            a.count == b.count && a.selection?.location == b.selection?.location &&
            a.selection?.length == b.selection?.length
        }
    }
    var marker: Marker? {
        let count = Self.read(field, kAXNumberOfCharactersAttribute) as? Int
        var selection = CFRange()
        if let value = Self.read(field, kAXSelectedTextRangeAttribute),
           CFGetTypeID(value) == AXValueGetTypeID(), AXValueGetValue(value as! AXValue, .cfRange, &selection) {
            return Marker(count: count, selection: selection)
        }
        return count.map { Marker(count: $0, selection: nil) }
    }
}

enum Insertion {
    enum Outcome { case changed, uncertain, moved, blocked, unavailable }
    @discardableResult static func copy(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }

    /// Never retry a dispatched paste. Some editors update their AX trees late.
    static func paste(_ text: String, target: Destination?, completion: @escaping (Outcome) -> Void) {
        guard let target, let now = Destination.current() else { completion(.unavailable); return }
        guard !now.secure else { completion(.blocked); return }
        guard target.accepts(now) else { completion(.moved); return }
        let before = now.marker
        let key = kAXSelectedTextAttribute as CFString
        var writable = DarwinBoolean(false)
        if !now.web, now.editable, let field = now.field,
           AXUIElementIsAttributeSettable(field, key, &writable) == .success, writable.boolValue,
           AXUIElementSetAttributeValue(field, key, text as CFString) == .success {
            verify(now, before, completion)
            return
        }

        guard let source = CGEventSource(stateID: .combinedSessionState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
        else { completion(.unavailable); return }
        let board = NSPasteboard.general
        let oldCount = board.changeCount
        let original = (board.pasteboardItems ?? []).map { item in
            let clone = NSPasteboardItem()
            for type in item.types {
                if let value = item.data(forType: type) { clone.setData(value, forType: type) }
            }
            return clone
        }
        guard let latest = Destination.current(), now.accepts(latest), oldCount == board.changeCount
        else { completion(.moved); return }
        let written = copy(text)
        let checkpoint = board.changeCount
        func restore() {
            guard board.changeCount == checkpoint else { return }
            board.clearContents()
            if !original.isEmpty { board.writeObjects(original) }
        }
        guard written, NSWorkspace.shared.frontmostApplication?.processIdentifier == target.pid,
              !IsSecureEventInputEnabled() else { restore(); completion(.unavailable); return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.25) { restore() }
        verify(now, before, completion)
    }

    private static func verify(_ target: Destination, _ before: Destination.Marker?,
                               _ completion: @escaping (Outcome) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            if let before, let now = Destination.current(), target.accepts(now),
               let after = now.marker, after != before {
                completion(.changed)
            } else { completion(.uncertain) }
        }
    }
}
