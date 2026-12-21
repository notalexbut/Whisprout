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
