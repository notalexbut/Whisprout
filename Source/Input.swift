import AppKit
import AVFoundation
import ScreenCaptureKit
import CoreAudio

struct InputDevice: Identifiable, Equatable {
    let id: String // Persistent Core Audio UID. Empty follows the system input.
    let name: String
    let deviceID: AudioDeviceID?
    var available: Bool { id.isEmpty || deviceID != nil }
    static var system: Self { Self(id: "", name: tr("系统默认", "System default", traditional: "系統預設"), deviceID: nil) }
    static let title = tr("输入设备", "Input device", traditional: "輸入裝置")

    static func choices(devices: [Self], selected: String) -> [Self] {
        var options = [system] + devices
        if !options.contains(where: { $0.id == selected }) {
            options.append(Self(id: selected, name: tr("设备已断开", "Device disconnected", traditional: "裝置已中斷連接"), deviceID: nil))
        }
        return options
    }

    static let systemID = AudioObjectID(kAudioObjectSystemObject)
    static var listAddress: AudioObjectPropertyAddress {
        .init(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
              mElement: kAudioObjectPropertyElementMain)
    }
    private static func string(_ device: AudioDeviceID, _ property: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: property, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: value))
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
    static func connected() -> [Self] {
        var list = listAddress
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(systemID, &list, 0, nil, &size) == noErr, size > 0 else { return [] }
        let stride = MemoryLayout<AudioDeviceID>.stride
        var devices = [AudioDeviceID](repeating: 0, count: Int(size) / stride)
        guard AudioObjectGetPropertyData(systemID, &list, 0, nil, &size, &devices) == noErr else { return [] }
        return devices.prefix(Int(size) / stride).compactMap { id -> Self? in
            var streams = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioObjectPropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
            var bytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &bytes) == noErr, bytes > 0,
                  let uid = string(id, kAudioDevicePropertyDeviceUID), !uid.isEmpty,
                  let name = string(id, kAudioObjectPropertyName), !name.isEmpty else { return nil }
            return Self(id: uid, name: name, deviceID: id)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

final class InputDeviceMonitor {
    private let listener: AudioObjectPropertyListenerBlock
    init(_ update: @escaping () -> Void) {
        listener = { _, _ in update() }
        var address = InputDevice.listAddress
        AudioObjectAddPropertyListenerBlock(InputDevice.systemID, &address, .main, listener)
    }
    deinit {
        var address = InputDevice.listAddress
        AudioObjectRemovePropertyListenerBlock(InputDevice.systemID, &address, .main, listener)
    }
}

final class Microphone {
    private var engine: AVAudioEngine?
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

    func start(inputUID: String) throws {
        // A new graph avoids stale formats after a device or sample rate change.
        let engine = AVAudioEngine()
        let node = engine.inputNode
        if !inputUID.isEmpty {
            guard let id = InputDevice.connected().first(where: { $0.id == inputUID })?.deviceID else {
                throw CocoaError(.fileNoSuchFile)
            }
            try node.auAudioUnit.setDeviceID(id)
            guard node.auAudioUnit.deviceID == id else { throw CocoaError(.fileReadUnknown) }
        }
        let format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0,
              format.commonFormat == .pcmFormatFloat32 else { throw CocoaError(.fileReadUnknown) }
        self.engine = engine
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
        guard let engine, active else { return (Data(), 0) }
        self.engine = nil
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
