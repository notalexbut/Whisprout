import Foundation
import Metal

enum Vocabulary {
    static let languages = "zh en yue ar de fr es pt id it ko ru th vi ja tr hi ms nl sv da fi pl cs fil fa el ro hu mk"
        .split(separator: " ").map(String.init)
    static func terms(_ words: String, app: String? = nil) -> [String] {
        var seen = Set<String>()
        var hints: [String] = []
        for raw in [app ?? ""] + words.components(separatedBy: .newlines) {
            let term = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !term.isEmpty, term.count <= 64, !term.contains(where: { "<>|".contains($0) || $0.isNewline }),
                  seen.insert(term.lowercased()).inserted else { continue }
            hints.append(term)
            if hints.count == (app == nil ? 32 : 33) { break }
        }
        return hints
    }
}

struct Plan: Equatable {
    static var pending: Plan? {
        get {
            guard let pair = UserDefaults.standard.stringArray(forKey: "pendingModels"), pair.count == 2,
                  voices.contains(pair[0]), editors.contains(pair[1]) else { return nil }
            return Plan(voice: pair[0], editor: pair[1])
        }
        set { UserDefaults.standard.set(newValue.map { [$0.voice, $0.editor] }, forKey: "pendingModels") }
    }
    var voice: String
    var editor: String
    static let voices = ["Qwen3-ASR-0.6B-6bit", "Qwen3-ASR-1.7B-6bit", "Qwen3-ASR-1.7B-8bit"]
    static let editors = ["Qwen3.5-0.8B-4bit", "Qwen3.5-2B-4bit", "Qwen3.5-4B-4bit", "Qwen3.5-9B-4bit"]
    static let memory = Int(ProcessInfo.processInfo.physicalMemory >> 30)
    static let computer = "\(MTLCreateSystemDefaultDevice()?.name ?? "Mac") · \(memory) GB " + tr("内存", "RAM", traditional: "記憶體")

    static func recommended(_ gb: Int = memory) -> Plan {
        let voice = gb < 16 ? 0 : (gb < 32 ? 1 : 2)
        let editor: Int
        switch gb {
        case ..<16: editor = 0
        case ..<24: editor = 1
        case ..<48: editor = 2
        default: editor = 3
        }
        return Plan(voice: voices[voice], editor: editors[editor])
    }

    static var saved: Plan? {
        let defaults = UserDefaults.standard
        guard let voice = defaults.string(forKey: "voice"), voices.contains(voice),
              let editor = defaults.string(forKey: "editor"), editors.contains(editor) else { return nil }
        return Plan(voice: voice, editor: editor)
    }

    func save() {
        UserDefaults.standard.set(voice, forKey: "voice")
        UserDefaults.standard.set(editor, forKey: "editor")
    }

    struct Entry: Decodable {
        struct File: Decodable { let bytes: Int64 }
        let files: [String: File]
        var bytes: Int64 { files.values.reduce(0) { $0 + $1.bytes } }
    }

    static let catalog: [String: Entry] = {
        guard let url = Bundle.main.url(forResource: "models", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let items = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return items
    }()
    // Fast local hint for the welcome page. The worker still verifies every digest.
    var filesPresent: Bool {
        [voice, editor].allSatisfy { name in
            guard let entry = Self.catalog[name], !entry.files.isEmpty else { return false }
            let directory = Runtime.model(name)
            return entry.files.allSatisfy { filename, meta in
                let file = directory.appendingPathComponent(filename)
                let bytes = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize
                return bytes.map(Int64.init) == meta.bytes
            }
        }
    }

    var storageLabel: String { tr("模型占用 \(size) 磁盘空间", "Models · \(size) on disk", traditional: "模型佔用 \(size) 磁碟空間") }

    var size: String {
        let bytes = [voice, editor].compactMap { Self.catalog[$0]?.bytes }.reduce(0, +)
        return String(format: "%.1f GB", Double(bytes) / 1e9)
    }
    static func pretty(_ name: String) -> String {
        name.replacingOccurrences(of: "-ASR", with: " ASR")
            .replacingOccurrences(of: "-4bit", with: " · Q4")
            .replacingOccurrences(of: "-6bit", with: " · Q6")
            .replacingOccurrences(of: "-8bit", with: " · Q8")
            .replacingOccurrences(of: "-", with: " ")
    }
}

struct Reply: Decodable {
    let event: String
    var session: UUID?
    var fraction: Double?
    var label: String?
    var text: String?
    var visual: Bool?
    var fallback: Bool?
    var loaded: Bool?
    var modelBytes: Int64?

    var modelMemory: String? {
        guard let modelBytes, modelBytes > 0 else { return nil }
        let size = String(format: "%.1f GB", Double(modelBytes) / 1e9)
        return tr("模型内存约 \(size)", "Model RAM ≈ \(size)", traditional: "模型記憶體約 \(size)")
    }
}
struct VoiceInput: Encodable {
    let session: UUID
    let pcm: Data
    let rate: Int
    let smart: Bool
    let image: Data?
    var language: String? = nil
    var terms: [String] = []
}

/// One serial worker owns both models. Its pipes never listen on a network port.
final class Runtime {
    static let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Whisprout", isDirectory: true)
    static func model(_ id: String) -> URL {
        base.appendingPathComponent("Models").appendingPathComponent(id)
    }
    private let queue = DispatchQueue(label: "Whisprout.engine", qos: .userInitiated)
    // A large audio write must never prevent termination or reading a response.
    private let outbound = DispatchQueue(label: "Whisprout.pipe", qos: .userInitiated)
    private var process: Process?
    private var writer: FileHandle?
    private var reader: FileHandle?
    private var buffer = Data()
    private var generation = UUID()
    var onEvent: ((Reply) -> Void)?

    private func emit(_ reply: Reply, _ id: UUID) {
        DispatchQueue.main.async { [weak self] in
            if self?.generation == id { self?.onEvent?(reply) }
        }
    }

    func start(_ plan: Plan, install: Bool, smart: Bool) {
        stop()
        let id = generation
        queue.async { [self] in
            do {
                let fm = FileManager.default
                try fm.createDirectory(at: Self.base, withIntermediateDirectories: true)
                guard let resources = Bundle.main.resourceURL else { throw CocoaError(.fileNoSuchFile) }
                #if DEVELOPER_ID
                // Keep the signed worker with its signed libraries. Never load an old extracted copy.
                let python = resources.appendingPathComponent("Runtime/python/bin/python3.12")
                guard fm.isExecutableFile(atPath: python.path) else { throw CocoaError(.fileReadCorruptFile) }
                #else
                let runtime = Self.base.appendingPathComponent("Runtime-1")
                let python = runtime.appendingPathComponent("python/bin/python3.12")
                if !fm.isExecutableFile(atPath: python.path) {
                    let temporary = Self.base.appendingPathComponent("Extract-\(id.uuidString)")
                    try fm.createDirectory(at: temporary, withIntermediateDirectories: true)
                    defer { try? fm.removeItem(at: temporary) }
                    let unpack = Process()
                    unpack.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
                    unpack.arguments = ["-xzf", resources.appendingPathComponent("runtime.tar.gz").path,
                                        "-C", temporary.path]
                    try unpack.run()
                    unpack.waitUntilExit()
                    guard unpack.terminationStatus == 0 else { throw CocoaError(.fileReadCorruptFile) }
                    if fm.fileExists(atPath: runtime.path) { try fm.removeItem(at: runtime) }
                    try fm.moveItem(at: temporary, to: runtime)
                }
                #endif
                let child = Process(), input = Pipe(), output = Pipe()
                child.executableURL = python
                child.arguments = ["-I", "-u", "-B", resources.appendingPathComponent("engine.py").path,
                                   Self.base.path, plan.voice, plan.editor, install ? "--install" : "--offline"]
                    + (smart ? [] : ["--quick"]) + InterfaceLanguage.current.engineFlags
                child.currentDirectoryURL = Self.base
                child.standardInput = input
                child.standardOutput = output
                child.standardError = FileHandle.nullDevice
                let handle = output.fileHandleForReading
                handle.readabilityHandler = { [weak self] file in
                    let block = file.availableData
                    if block.isEmpty { file.readabilityHandler = nil }
                    self?.queue.async { [weak self] in
                        guard let self, self.process === child else { return }
                        if block.isEmpty {
                            self.emit(Reply(event: "exit", label: tr("本地引擎已退出，请重试。", "Local engine stopped. Retry setup.")), id)
                            return
                        }
                        self.buffer.append(block)
                        while let end = self.buffer.firstIndex(of: 10) {
                            let line = self.buffer[..<end]
                            if var reply = try? JSONDecoder().decode(Reply.self, from: line) {
                                // Only the worker's UI label is localized. Never convert dictated text.
                                reply.label = reply.label.map(InterfaceLanguage.current.chineseLabel)
                                self.emit(reply, id)
                            }
                            self.buffer.removeSubrange(...end)
                        }
                    }
                }
                process = child
                reader = handle
                writer = input.fileHandleForWriting
                try child.run()
            } catch {
                emit(Reply(event: "fatal", label: tr("无法启动本地听写引擎，请重新打开应用。", "Could not start dictation. Reopen the app.")), id)
            }
        }
    }

    func configureEditor(_ enabled: Bool) {
        submit(["editor": enabled])
    }

    func cancel(_ id: UUID) {
        struct Cancel: Encodable { let session: UUID; let cancel: Bool }
        submit(Cancel(session: id, cancel: true))
    }

    func submit<T: Encodable>(_ input: T) {
        let id = generation
        queue.async { [self] in
            guard let writer else {
                emit(Reply(event: "fatal", label: tr("与本地引擎的连接已中断。", "Lost connection to the local engine.")), id)
                return
            }
            outbound.async { [self] in
                do {
                    let encoder = JSONEncoder()
                    encoder.outputFormatting = .withoutEscapingSlashes
                    var data = try encoder.encode(input)
                    data.append(10)
                    try writer.write(contentsOf: data)
                } catch {
                    emit(Reply(event: "fatal", label: tr("与本地引擎的连接已中断。", "Lost connection to the local engine.")), id)
                }
            }
        }
    }

    func stop() {
        generation = UUID()
        queue.async { [self] in
            reader?.readabilityHandler = nil
            if process?.isRunning == true { process?.terminate() }
            if let old = writer { outbound.async { try? old.close() } }
            process = nil
            writer = nil
            reader = nil
            buffer.removeAll()
        }
    }
}
