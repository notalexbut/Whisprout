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
    // Some web hosts never expose their editor via AX. Only consider a
    // paste if the same window advertised an enabled standard Paste command.
    var pasteAvailable = false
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
    private static func hasPasteCommand(_ app: AXUIElement) -> Bool {
        func children(_ item: AXUIElement) -> [AXUIElement] {
            read(item, kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        guard let bar = element(app, kAXMenuBarAttribute) else { return false }
        // Start at the usual Edit position, without depending on menu language.
        var items = children(bar)
        if items.count > 3 { items.swapAt(0, 3) }
        for section in items {
            guard let menu = children(section).first else { continue }
            for command in children(menu) {
                guard (read(command, kAXMenuItemCmdCharAttribute) as? String)?.uppercased() == "V",
                      read(command, kAXMenuItemCmdModifiersAttribute) as? Int == 0 else { continue }
                return (read(command, kAXEnabledAttribute) as? Bool) == true
            }
        }
        return false
    }

    static func current(prepare: Bool = false) -> Destination? {
        guard let front = NSWorkspace.shared.frontmostApplication, front != .current,
              AXIsProcessTrusted() else { return nil }
        let pid = front.processIdentifier
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.08)
        let chatHost = ["com.openai.codex", "com.openai.chat"].contains(front.bundleIdentifier ?? "")
        let electron = front.bundleURL.map { FileManager.default.fileExists(atPath:
                $0.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path) } == true
        if prepare && (electron || front.bundleIdentifier == "com.openai.codex") {
            _ = AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }
        let window = element(app, kAXFocusedWindowAttribute)
        var field = element(app, kAXFocusedUIElementAttribute)
        if field == nil, let window {
            field = element(window, kAXFocusedUIElementAttribute)
        }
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
        let web = chatHost || electron || ["com.google.Chrome","com.apple.Safari","company.thebrowser.Browser",
                                "org.mozilla.firefox","com.microsoft.edgemac"].contains(front.bundleIdentifier ?? "")
        let secure = subrole == "AXSecureTextField" || IsSecureEventInputEnabled()
        let number = frontWindow(pid)
        // Codex and ChatGPT can alternate between AXGroup and no focused
        // element. Don't extend window-only paste to arbitrary browser tabs.
        let pasteAvailable = chatHost && !secure && window != nil && number != nil &&
            (field == nil || (prepare && role == "AXGroup")) && hasPasteCommand(app)
        return Destination(pid: pid, window: window, number: number, field: field, role: role,
                           identifier: name, frame: bounds(field),
                           secure: secure, web: web, pasteAvailable: pasteAvailable)
    }

    /// Require at least one matching window identity and no contradictory identity.
    private func sameWindow(as next: Destination) -> Bool {
        guard pid == next.pid else { return false }
        if let number, let other = next.number, number != other { return false }
        if let window, let other = next.window { return CFEqual(window, other) }
        return number != nil && number == next.number
    }

    private func sameBounds(as next: Destination) -> Bool {
        guard let frame, let other = next.frame else { return false }
        return abs(frame.minX - other.minX) < 3 && abs(frame.minY - other.minY) < 3 &&
               abs(frame.width - other.width) < 3 && abs(frame.height - other.height) < 3
    }

    fileprivate var webContainer: Bool {
        web && ["","AXGroup","AXWebArea","AXWindow","AXScrollArea","AXApplication"].contains(role ?? "")
    }

    func accepts(_ next: Destination) -> Bool {
        guard !secure, !next.secure, pid == next.pid else { return false }
        if let number, let other = next.number, number != other { return false }
        if let window, let other = next.window, !CFEqual(window, other) { return false }
        if let field, let other = next.field, CFEqual(field, other) {
            return role == next.role && !["AXButton", "AXCheckBox", "AXLink", "AXMenuItem"].contains(role ?? "")
        }
        guard sameWindow(as: next), web == next.web else { return false }

        // A native editor can replace an AX wrapper during dictation. Never
        // infer the identity of a native field from just the front window.
        if !web {
            guard field != nil, next.field != nil, editable, role == next.role,
                  let identifier, !identifier.isEmpty, identifier == next.identifier else { return false }
            return sameBounds(as: next)
        }
        // Chromium can expose just the document until its accessibility tree is ready.
        if webContainer { return next.editable || next.webContainer }
        guard editable, next.editable, role == next.role else { return false }
        if let identifier, !identifier.isEmpty, let second = next.identifier {
            return identifier == second
        }
        return sameBounds(as: next)
    }

    func permitsWindowPaste(_ next: Destination) -> Bool {
        web && next.web && !secure && !next.secure && ((field == nil && role == nil) || role == "AXGroup") &&
        next.field == nil && next.role == nil && pasteAvailable && next.pasteAvailable &&
        number != nil && number == next.number && window != nil && next.window != nil && sameWindow(as: next)
    }

    enum Match { case ready, missing, moved, blocked }
    func match(_ next: Destination) -> Match {
        guard !secure, !next.secure else { return .blocked }
        if sameWindow(as: next), next.field == nil || next.role == nil { return .missing }
        if accepts(next) { return .ready }
        return .moved
    }

    // Used on the focus queue before recording. Don't latch on to a different
    // app or window when the first AX query has no focused element.
    static func recordingTarget(expected: pid_t?) -> Destination? {
        guard let expected else { return nil }
        let initial = current(prepare: true)
        // A frontmost application lookup can momentarily be nil while a window activates.
        if initial == nil { Thread.sleep(forTimeInterval: 0.04) }
        guard let first = initial ?? current(prepare: true) else { return nil }
        if first.secure { return first }
        guard first.pid == expected else { return nil }
        guard first.field == nil || first.role == nil else { return first }
        if first.pasteAvailable { return first }
        guard let second = current() else { return first }
        if second.secure { return second }
        return first.sameWindow(as: second) ? second : nil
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
    enum Outcome { case changed, dispatched, uncertain, moved, blocked, unavailable, permission, clipboard }
    @discardableResult static func copy(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }

    // A missing AX reply is not a focus change. Retry only the read, never a
    // write. A new dictation or a different destination invalidates the retry.
    static func paste(_ text: String, target: Destination?, uninterrupted: @escaping () -> Bool = { false }, isCurrent: @escaping () -> Bool,
                      completion: @escaping (Outcome) -> Void) {
        guard AXIsProcessTrusted() else { completion(.permission); return }
        guard let target else { completion(.unavailable); return }
        resolve(target, isCurrent: isCurrent, uninterrupted: uninterrupted) { now in
            insert(text, target: target, now: now, isCurrent: isCurrent, uninterrupted: uninterrupted, completion: completion)
        } failure: { completion($0) }
    }

    static func resolve(_ target: Destination, isCurrent: @escaping () -> Bool,
                        uninterrupted: @escaping () -> Bool = { true },
                        read: @escaping () -> Destination? = { Destination.current() },
                        retry: @escaping (@escaping () -> Void) -> Void = { block in
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: block)
                        },
                        ready: @escaping (Destination) -> Void, failure: @escaping (Outcome) -> Void) {
        func check(_ remaining: Int) {
            guard isCurrent() else { return }
            guard let now = read() else {
                if remaining > 0 { retry { check(remaining - 1) } }
                else { failure(.unavailable) }
                return
            }
            switch target.match(now) {
            case .blocked: failure(.blocked)
            case .moved: failure(.moved)
            case .missing:
                guard remaining > 0 else {
                    if target.permitsWindowPaste(now) {
                        if uninterrupted() { ready(now) } else { failure(.moved) }
                    } else { failure(.unavailable) }
                    return
                }
                retry { check(remaining - 1) }
            case .ready:
                if target.webContainer && !uninterrupted() { failure(.moved) }
                else { ready(now) }
            }
        }
        check(2)
    }

    private static func insert(_ text: String, target: Destination, now: Destination,
                               isCurrent: @escaping () -> Bool, uninterrupted: @escaping () -> Bool,
                               completion: @escaping (Outcome) -> Void) {
        let before = now.marker
        let key = kAXSelectedTextAttribute as CFString
        var writable = DarwinBoolean(false)
        if !now.web, now.editable, let field = now.field,
           AXUIElementIsAttributeSettable(field, key, &writable) == .success, writable.boolValue {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target.pid,
                  !IsSecureEventInputEnabled() else { completion(.unavailable); return }
            let result = AXUIElementSetAttributeValue(field, key, text as CFString)
            // An AX timeout can mean the edit succeeded but its reply was late.
            if result == .success || result == .cannotComplete {
                verify(now, before, completion)
                return
            }
        }

        guard CGPreflightPostEventAccess() else { completion(.permission); return }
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
        // Keep the original window and Paste evidence across nil ↔ group changes.
        let checkpointTarget = target.webContainer && now.webContainer ? target : now
        resolve(checkpointTarget, isCurrent: isCurrent, uninterrupted: uninterrupted) { latest in
            guard target.accepts(latest), !target.webContainer || uninterrupted(),
                  latest.field != nil || target.permitsWindowPaste(latest) else { completion(.moved); return }
            guard oldCount == board.changeCount else { completion(.clipboard); return }
            let written = copy(text)
            let checkpoint = board.changeCount
            func restore() {
                guard board.changeCount == checkpoint else { return }
                board.clearContents()
                if !original.isEmpty { board.writeObjects(original) }
            }
            guard written else { restore(); completion(.clipboard); return }
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target.pid,
                  !IsSecureEventInputEnabled() else { restore(); completion(.unavailable); return }
            down.flags = .maskCommand
            up.flags = .maskCommand
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.25) { restore() }
            if latest.field == nil || (latest.webContainer && before == nil) { completion(.dispatched) }
            else { verify(latest, before, completion) }
        } failure: { completion($0) }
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
