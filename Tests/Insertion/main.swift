import AppKit

// Stand-in references only. No AX requests, pasteboard use, or key events.
func spot(_ key: pid_t, process: pid_t = 123, window: CGWindowID = 4,
          role: String? = "AXTextArea", identifier: String? = "composer",
          secure: Bool = false, web: Bool = true, y: CGFloat = 20) -> Destination {
    Destination(pid: process, window: nil, number: window,
                field: key == 0 ? nil : AXUIElementCreateApplication(key),
                role: role, identifier: identifier,
                frame: CGRect(x: 8, y: y, width: 200, height: 32), secure: secure, web: web)
}
let original = spot(1111111)
let updated = spot(1111112)
precondition(original.accepts(original))
precondition(original.accepts(updated))
precondition(!original.accepts(spot(1111111, process: 999)))
precondition(!original.accepts(spot(1111111, window: 8)))
precondition(!original.accepts(spot(1111111, secure: true)))
precondition(!original.accepts(spot(1111112, identifier: "search")))
precondition(!original.accepts(spot(1111112, role: "AXButton")))
precondition(spot(0, role: nil).accepts(updated))
precondition(spot(1111111, identifier: nil).accepts(spot(1111112,identifier: nil)))
precondition(!spot(1111111, identifier: nil).accepts(spot(1111112,identifier: nil,y: 100)))
precondition(!spot(1111111, web: false).accepts(updated))
print("Passed 11 target matching and rejection checks.")

// Native controls must match both a stable identifier and their geometry.
let native = spot(1111111, web: false)
let rebuilt = spot(1111112, web: false)
let missing = spot(0, role: nil, identifier: nil, web: false)
precondition(native.accepts(rebuilt))
precondition(!native.accepts(spot(1111112, web: false, y: 100)))
precondition(!native.accepts(spot(1111112, identifier: "search", web: false)))
precondition(!native.accepts(spot(1111112, role: "AXButton", web: false)))
precondition(!spot(1111111, identifier: nil, web: false).accepts(spot(1111112, identifier: nil, web: false)))
precondition(!native.accepts(spot(1111112, window: 10, web: false)))
precondition(!native.accepts(spot(1111112, secure: true, web: false)))
precondition(native.match(missing) == .missing)
precondition(native.match(spot(0, window: 7, role: nil, web: false)) == .moved)

// Deterministic simulated focus reads. No keystrokes, microphone or real clipboard.
func resolve(_ start: Destination, _ snapshots: [Destination?], expected: String, invalidate: Bool = false, uninterrupted: Bool = true) {
    var reads = 0
    var valid = true
    var outcomes = [String]()
    Insertion.resolve(start, isCurrent: { valid }, uninterrupted: { uninterrupted }, read: {
        precondition(reads < snapshots.count)
        defer { reads += 1 }
        return snapshots[reads]
    }, retry: { check in
        if invalidate { valid = false }
        check()
    }, ready: { _ in outcomes.append("insert") },
       failure: { outcomes.append(String(describing: $0)) })
    precondition(reads == snapshots.count)
    precondition(outcomes == (invalidate ? [] : [expected]))
}
resolve(native, [rebuilt], expected: "insert")
resolve(native, [missing, rebuilt], expected: "insert")
resolve(native, [missing, missing, native], expected: "insert")
resolve(native, [missing, missing, missing], expected: "unavailable")
resolve(native, [missing, nil, nil], expected: "unavailable")
resolve(native, [nil, native], expected: "insert")
resolve(native, [missing, spot(1111112, window: 7, web: false)], expected: "moved")
resolve(native, [missing, spot(1111112, process: 456, web: false)], expected: "moved")
resolve(native, [missing, spot(1111112, identifier: "different", web: false)], expected: "moved")
resolve(native, [missing, spot(1111112, secure: true, web: false)], expected: "blocked")
resolve(native, [missing], expected: "", invalidate: true)
resolve(original, [spot(0, role: nil), updated], expected: "insert")
print("Passed native field replacement, transient focus, cancellation and single dispatch checks.")
resolve(spot(0, role: nil), [spot(0, role: nil), updated], expected: "insert")
resolve(spot(0, role: nil), Array(repeating: spot(0, role: nil), count: 3), expected: "unavailable")

// A window-only fallback must be supported by both the native and CG window identity,
// Paste readiness at both points, and no intervening keyboard/mouse interaction.
func opaque(number: CGWindowID = 42, window: pid_t = 1111111, enabled: Bool = true,
            web: Bool = true, secure: Bool = false) -> Destination {
    Destination(pid: 101, window: AXUIElementCreateApplication(window), number: number, field: nil,
        role: nil, identifier: nil, frame: nil, secure: secure, web: web, pasteAvailable: enabled)
}
let opaqueStart = opaque()
let attempts = Array<Destination?>(repeating: opaqueStart, count: 3)
resolve(opaqueStart, attempts, expected: "insert")
resolve(opaqueStart, attempts, expected: "moved", uninterrupted: false)
resolve(opaqueStart, [opaqueStart], expected: "", invalidate: true)
resolve(opaqueStart, [opaque(window: 2222222)], expected: "moved")
resolve(opaqueStart, [opaque(number: 43)], expected: "moved")
resolve(opaqueStart, [opaque(secure: true)], expected: "blocked")
resolve(opaqueStart, [opaqueStart, opaqueStart, opaque(enabled: false)], expected: "unavailable")
resolve(opaque(enabled: false), attempts, expected: "unavailable")
resolve(opaque(web: false), attempts, expected: "unavailable")
resolve(spot(0, role: nil), [updated], expected: "moved", uninterrupted: false)
precondition(!original.accepts(spot(1111111,role: "AXButton")))
print("Passed window-only web editor fallback, Paste validation, focus and secure input guards.")
let webGroup = spot(1111111,role:"AXGroup")
resolve(webGroup, [webGroup], expected: "moved", uninterrupted: false)
resolve(webGroup, [webGroup], expected: "insert")
func chatControl(_ role: String, enabled: Bool) -> Destination {
    Destination(pid: 101, window: opaqueStart.window, number: 42, field: AXUIElementCreateApplication(3333333),
        role: role, identifier: nil, frame: nil, secure: false, web: true, pasteAvailable: enabled)
}
let chatGroup = chatControl("AXGroup", enabled: true)
resolve(chatGroup, attempts, expected: "insert")
resolve(chatGroup, attempts, expected: "moved", uninterrupted: false)
resolve(chatControl("AXGroup", enabled: false), attempts, expected: "unavailable")
resolve(chatControl("AXTextArea", enabled: true), attempts, expected: "unavailable")
resolve(opaqueStart, [chatGroup], expected: "insert")
print("Passed chat editor transitions between AXGroup and missing focus.")
