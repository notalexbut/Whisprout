import AppKit
import AVFoundation
import ScreenCaptureKit

final class Microphone {
    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var samples = Data()
    private var rate = 0
    private var amplitude: Float = 0
    private var active = false

    var level: CGFloat {
        lock.lock()
        defer { lock.unlock() }
        return min(1, CGFloat(amplitude) * 10)
    }

    func start() throws {
        let node = engine.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0,
              format.commonFormat == .pcmFormatFloat32 else { throw CocoaError(.fileReadUnknown) }
        rate = Int(format.sampleRate.rounded())
        lock.lock()
        samples = Data()
        amplitude = 0
        active = true
        lock.unlock()
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self, let floats = buffer.floatChannelData?[0] else { return }
            let count = Int(buffer.frameLength)
            guard count > 0 else { return }
            let bytes = UnsafeRawBufferPointer(start: floats, count: count * 4)
            let peak = abs(floats[0])
            let envelope = stride(from: 0, to: count, by: 12).reduce(peak) { max($0, abs(floats[$1])) }
            self.lock.lock()
            if self.active {
                self.samples.append(contentsOf: bytes)
                self.amplitude = envelope
            }
            self.lock.unlock()
        }
        do {
            engine.prepare()
            try engine.start()
        } catch {
            _ = stop()
            throw error
        }
    }

    func stop() -> (Data, Int) {
        guard active else { return (Data(), 0) }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        lock.lock()
        defer { lock.unlock() }
        active = false
        let result = (samples, rate)
        samples = Data()
        return result
    }
}

enum WindowImage {
    static func capture(pid: pid_t) async -> Data? {
        guard CGPreflightScreenCaptureAccess(),
              let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                     kCGNullWindowID) as? [[String: Any]],
              let number = info.first(where: {
                  $0[kCGWindowOwnerPID as String] as? Int32 == pid &&
                  $0[kCGWindowLayer as String] as? Int == 0
              })?[kCGWindowNumber as String] as? UInt32,
              let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true),
              let window = content.windows.first(where: {
                  $0.windowID == number && $0.owningApplication?.processID == pid
              }), window.frame.width > 50, window.frame.height > 50 else { return nil }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        let scale = min(2, 1024 / max(window.frame.width, window.frame.height))
        config.width = Int(window.frame.width * scale)
        config.height = Int(window.frame.height * scale)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        guard !Task.isCancelled, let image = try? await SCScreenshotManager.captureImage(
            contentFilter: filter, configuration: config
        ) else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.86])
    }
}

enum Trigger: Int, CaseIterable {
    case command = 54, option = 61, control = 59
    var title: String {
        switch self {
        case .command: return tr("右 ⌘", "Right ⌘")
        case .option: return tr("右 ⌥", "Right ⌥")
        case .control: return tr("左 ⌃", "Left ⌃")
        }
    }
    var flag: NSEvent.ModifierFlags {
        switch self {
        case .command: return .command
        case .option: return .option
        case .control: return .control
        }
    }
}

final class Keyboard {
    var pressed: () -> Void = {}
    var released: () -> Void = {}
    var cancelled: () -> Void = {}
    var copyLast: () -> Void = {}
    var trigger = Trigger.command
    private var pending: DispatchWorkItem?
    private var down = false
    private var monitors = [Any]()

    func listen() {
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors.removeAll()
        let events: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] in
            self?.handle($0)
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            self?.handle(event)
            return event
        }) { monitors.append(local) }
    }

    private func handle(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if event.type == .keyDown {
            if event.keyCode == 8, flags == [.control, .option], !event.isARepeat { copyLast() }
            if event.keyCode == 53 || down { reset() }
            return
        }
        if event.keyCode != trigger.rawValue {
            if down && flags != trigger.flag { reset() }
            return
        }
        if down && !flags.contains(trigger.flag) {
            pending?.cancel()
            down = false
            released()
        } else if !down && flags == trigger.flag {
            down = true
            // Let ordinary keyboard shortcuts finish before opening the microphone.
            let action = DispatchWorkItem { [weak self] in
                guard let self, self.down else { return }
                self.pressed()
            }
            pending = action
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.025, execute: action)
        }
    }

    func reset() {
        disarm()
        cancelled()
    }

    func disarm() {
        down = false
        pending?.cancel()
        pending = nil
    }
}
