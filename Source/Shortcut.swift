import AppKit
import Carbon.HIToolbox

enum RecordingStyle: String, CaseIterable {
    case automatic, hold, toggle
    var title: String {
        switch self {
        case .automatic: return tr("自动", "Auto")
        case .hold: return tr("按住说话", "Hold")
        case .toggle: return tr("按一下切换", "Toggle")
        }
    }
    var hint: String {
        switch self {
        case .automatic: return tr("按住说话，松开输入。轻按一次开始，再按一次结束。", "Hold to talk, or tap once to start and again to finish.")
        case .hold: return tr("按住说话，松开输入。", "Hold to talk. Release to type.")
        case .toggle: return tr("按一次开始录音，再按一次结束并输入。", "Press once to start and again to finish.")
        }
    }
    static func saved(_ defaults: UserDefaults = .standard) -> Self {
        if let raw = defaults.string(forKey: "recordStyle"), let style = Self(rawValue: raw) { return style }
        return .automatic
    }
}

struct Trigger: Codable, Equatable {
    let code: UInt16
    let modifiers: UInt32
    let key: String
    static let codes: [UInt16] = [54,55,61,58,62,59,60,56]
    static let functionCodes: [UInt16] = [122,120,99,118,96,97,98,100,101,109,103,111,105,107,113,106,64,79,80,90]
    static let command = Trigger(code: 54, modifiers: 0, key: "")
    static let singles = codes.map { Trigger(code: $0, modifiers: 0, key: "") }
    static func saved(_ defaults: UserDefaults = .standard) -> Self {
        if let data = defaults.data(forKey: "shortcut"),
           let value = try? JSONDecoder().decode(Self.self, from: data),
           value.flag != nil || value.modifiers != 0 || value.isTypingKey || functionCodes.contains(value.code) { return value }
        return .command
    }
    var flag: NSEvent.ModifierFlags? {
        switch code {
        case 54,55: return .command
        case 61,58: return .option
        case 62,59: return .control
        case 60,56: return .shift
        default: return nil
        }
    }
    var title: String {
        if let index = Self.codes.firstIndex(of: code) {
            let side = index % 2 == 0 ? tr("右", "Right") : tr("左", "Left")
            return side + " " + ["⌘","⌥","⌃","⇧"][index / 2]
        }
        var result = ""
        for (mask, symbol) in [(controlKey,"⌃"),(optionKey,"⌥"),(shiftKey,"⇧"),(cmdKey,"⌘")] {
            if modifiers & UInt32(mask) != 0 { result += symbol }
        }
        return result + (code == 49 ? tr("空格", "Space", traditional: "空白鍵") : key)
    }
    var isTypingKey: Bool { flag == nil && modifiers == 0 && !Self.functionCodes.contains(code) && !key.isEmpty }
    static func custom(_ code: UInt16, _ flags: NSEvent.ModifierFlags, _ label: String) -> Trigger? {
        let function = functionCodes.firstIndex(of: code)
        guard code != 53, !codes.contains(code), code != 57, code != 63 else { return nil }
        if function == nil {
            guard !label.isEmpty, label.count <= 3, !label.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
            if flags.isEmpty && (code == 49 || label.trimmingCharacters(in: .whitespaces).isEmpty) { return nil }
            if flags == [.control,.option] && code == 8 { return nil }
            if flags == .command && [0,6,7,8,9,12,13,46,43,4,48,49].contains(code) { return nil }
        }
        var raw: UInt32 = 0
        if flags.contains(.control) { raw |= UInt32(controlKey) }
        if flags.contains(.option) { raw |= UInt32(optionKey) }
        if flags.contains(.shift) { raw |= UInt32(shiftKey) }
        if flags.contains(.command) { raw |= UInt32(cmdKey) }
        return Trigger(code: code, modifiers: raw,
                       key: function.map { "F\($0 + 1)" } ?? (code == 49 ? " " : label.uppercased()))
    }
}

/// Hold follows key-down/up. Toggle records between two complete presses.
/// Only start once the shortcut is isolated from ordinary command chords.
final class KeyGesture {
    static let holdThreshold: TimeInterval = 0.32
    var style: RecordingStyle = .automatic
    private var pressedAt: TimeInterval = 0
    var start: () -> Bool = { false }
    var stop: () -> Void = {}
    var cancel: () -> Void = {}
    var onLatch: () -> Void = {}
    private var downNow = false
    private var pending: DispatchWorkItem?
    private var started = false
    private(set) var latched = false

    func down(at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard !downNow else { return }
        downNow = true
        pressedAt = time
        guard style != .toggle, !latched else { return }
        let work = DispatchWorkItem { [weak self] in self?.beginPending() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.025, execute: work)
    }
    func beginPending() {
        guard pending != nil, downNow else { return }
        pending = nil
        started = start()
    }
    func up(at time: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard downNow else { return }
        let tap = style == .toggle || (style == .automatic && time - pressedAt < Self.holdThreshold)
        let needsStart = pending != nil || style == .toggle
        downNow = false
        pending?.cancel()
        pending = nil
        if latched || (started && !tap) {
            clear()
            stop()
        } else if tap && (started || (needsStart && start())) {
            started = false
            latched = true
            onLatch()
        }
    }
    func chord() {
        guard downNow else { return }
        downNow = false
        if latched { return }
        let shouldCancel = started
        clear()
        if shouldCancel { cancel() }
    }
    func clear() {
        pending?.cancel()
        pending = nil
        downNow = false
        latched = false
        started = false
    }
}

final class Keyboard {
    let gesture = KeyGesture()
    var copyLast: () -> Void = {}
    // Only track whether a user interaction occurred, never its contents.
    private(set) var interaction: UInt64 = 0
    func noteInteraction() { interaction &+= 1 }
    var recordingKey: ((NSEvent) -> Void)?
    private var trigger = Trigger.command
    private var monitors = [Any]()
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var ident: UInt32 = 0
    private static let signature: OSType = 0x57535052
    private static let mask: NSEvent.ModifierFlags = [.command,.control,.option,.shift]

    func configure(_ choice: Trigger) -> Bool {
        if choice == trigger && (choice.flag != nil || hotKey != nil) { return true }
        var next: EventHotKeyRef?
        if choice.flag == nil {
            if handler == nil {
                var events = [UInt32(kEventHotKeyPressed),UInt32(kEventHotKeyReleased)].map {
                    EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: $0)
                }
                let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
                    guard let event, let context else { return OSStatus(eventNotHandledErr) }
                    let owner = Unmanaged<Keyboard>.fromOpaque(context).takeUnretainedValue()
                    return owner.receive(event)
                }, 2, &events, Unmanaged.passUnretained(self).toOpaque(), &handler)
                guard status == noErr else { return false }
            }
            let id = EventHotKeyID(signature: Self.signature, id: ident &+ 1)
            guard RegisterEventHotKey(UInt32(choice.code), choice.modifiers, id, GetApplicationEventTarget(), 0, &next) == noErr
            else { return false }
        }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        ident &+= 1
        hotKey = next
        gesture.clear()
        trigger = choice
        return true
    }
    private func receive(_ event: EventRef) -> OSStatus {
        var id = EventHotKeyID()
        guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                 nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
              id.signature == Self.signature, id.id == ident else { return OSStatus(eventNotHandledErr) }
        guard recordingKey == nil else { return noErr }
        if GetEventKind(event) == kEventHotKeyPressed { gesture.down(at: GetEventTime(event)) }
        else { gesture.up(at: GetEventTime(event)) }
        return noErr
    }
    func listen() {
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors.removeAll()
        let events: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        let globalEvents = events.union([.leftMouseDown, .rightMouseDown, .otherMouseDown])
        if let global = NSEvent.addGlobalMonitorForEvents(matching: globalEvents, handler: { [weak self] event in
            guard let self else { return }
            if event.type != .flagsChanged && !(event.type == .keyDown && event.keyCode == self.trigger.code) {
                self.noteInteraction()
            }
            if event.type == .flagsChanged || event.type == .keyDown { self.handle(event) }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            if let capture = self?.recordingKey {
                capture(event)
                return nil
            }
            self?.handle(event)
            return event
        }) { monitors.append(local) }
    }
    func handle(_ event: NSEvent) {
        guard recordingKey == nil else { return }
        let flags = event.modifierFlags.intersection(Self.mask)
        if event.type == .keyDown {
            if event.keyCode == 53 { reset(); return }
            if trigger.flag != nil { gesture.chord() }
            if event.keyCode == 8, flags == [.control,.option], !event.isARepeat { copyLast() }
            return
        }
        guard let flag = trigger.flag else { return }
        if event.keyCode != trigger.code { gesture.chord(); return }
        if !flags.contains(flag) { gesture.up(at: event.timestamp) }
        else if flags == flag { gesture.down(at: event.timestamp) }
        else { gesture.chord() }
    }
    func reset() { disarm(); gesture.cancel() }
    func disarm() { gesture.clear() }
    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        monitors.forEach(NSEvent.removeMonitor)
    }
}
