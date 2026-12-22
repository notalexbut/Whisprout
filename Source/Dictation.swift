import SwiftUI
import AVFoundation
import ServiceManagement

enum Phase { case welcome, preparing, ready, recording, processing, failed }

struct DictationEntry: Identifiable {
    let id = UUID()
    let text: String
    let time: Date
}

struct SessionHistory {
    private(set) var entries: [DictationEntry] = []
    mutating func add(_ text: String, at time: Date = Date()) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        entries.insert(DictationEntry(text: text, time: time), at: 0)
        if entries.count > 20 { entries.removeLast() }
    }
    mutating func remove(_ id: UUID) { entries.removeAll { $0.id == id } }
}

final class Dictation: ObservableObject {
    @Published var language = UserDefaults.standard.string(forKey: "speechLanguage") ?? "" {
        didSet { UserDefaults.standard.set(language, forKey: "speechLanguage") }
    }
    @Published var dictionary = UserDefaults.standard.string(forKey: "dictionary") ?? "" {
        didSet { UserDefaults.standard.set(dictionary, forKey: "dictionary") }
    }
    @Published var appHints = UserDefaults.standard.object(forKey: "appHints") as? Bool ?? true {
        didSet { UserDefaults.standard.set(appHints, forKey: "appHints") }
    }
    private var hints = [String]()
    var guide: (Permission?) -> Void = { _ in }
    private(set) var guiding: Permission?
    @Published var plan = Plan.pending ?? Plan.saved ?? Plan.recommended()
    @Published var phase: Phase = .welcome
    @Published var progress: Double = 0
    @Published var message = ""
    @Published var history = SessionHistory()
    var last: String { history.entries.first?.text ?? "" }
    @Published var editingDictionary = false
    @Published var mic = false
    @Published var accessibility = false
    @Published var screen = false
    @Published private(set) var starting = false
    @Published var conflict = false
    @Published var level: CGFloat = 0
    @Published var preferences = false
    @Published private(set) var smart = false
    @Published private(set) var modelMemory: String?
    private var rewriteRequested = UserDefaults.standard.bool(forKey: "rewriteWithWindow") {
        didSet { UserDefaults.standard.set(rewriteRequested, forKey: "rewriteWithWindow") }
    }
    @Published private(set) var changingEditor = false
    @Published private(set) var editorFailed = false
    @Published private(set) var trigger = Trigger.saved()
    @Published var recordStyle = RecordingStyle.saved() {
        didSet {
            keyboard.disarm()
            keyboard.gesture.style = recordStyle
            UserDefaults.standard.set(recordStyle.rawValue, forKey: "recordStyle")
        }
    }
    @Published var typingKey: Trigger?
    @Published private(set) var capturingKey = false
    @Published private(set) var shortcutError = ""
    @Published private(set) var handsFree = false
    private var shortcutUnavailable = false
    @Published var login = SMAppService.mainApp.status == .enabled
    let runtime = Runtime()
    @Published private(set) var inputUID = UserDefaults.standard.string(forKey: "inputDeviceUID") ?? ""
    @Published private(set) var inputs: [InputDevice] = []
    private var inputMonitor: InputDeviceMonitor?
    var inputOptions: [InputDevice] { InputDevice.choices(devices: inputs, selected: inputUID) }
    var selectedInput: InputDevice { inputOptions.first(where: { $0.id == inputUID }) ?? .system }
    func selectInput(_ id: String) {
        guard !active, inputOptions.contains(where: { $0.id == id && $0.available }) else { return }
        inputUID = id
        if id.isEmpty { UserDefaults.standard.removeObject(forKey: "inputDeviceUID") }
        else { UserDefaults.standard.set(id, forKey: "inputDeviceUID") }
        message = ""
    }
    private func refreshInputs() {
        let devices = InputDevice.connected()
        if inputs != devices { inputs = devices }
        if phase == .recording && !selectedInput.available {
            cancel()
            reportMissingInput()
        }
    }
    private func reportMissingInput() {
        message = tr("麦克风已断开，请选择其他输入设备。", "Microphone disconnected. Choose another input device.")
        showHUD(message)
    }
    private let microphone = Microphone()
    private let audioQueue = DispatchQueue(label: "Whisprout.microphone", qos: .userInitiated)
    private let focusQueue = DispatchQueue(label: "Whisprout.focus", qos: .userInitiated)
    private let keyboard = Keyboard()
    private var target: Destination?
    private var interactionAtStart: UInt64 = 0
    private var testMonitor: Any?
    private var testExpiry: DispatchWorkItem?
    private var timer: Timer?
    private var capture: Task<Void, Never>?
    private var timeout: DispatchWorkItem?
    private var raw = ""
    private var withImage = false
    private var started = Date()
    private var session = UUID()
    private var pendingJob = false
    private var inFlight: VoiceInput?
    private var cancelWatch: [UUID: DispatchWorkItem] = [:]
    private var recovering = false
    var showHUD: (String) -> Void = { _ in }
    var openMain: () -> Void = {}

    var active: Bool { phase == .recording || phase == .processing }
    var usable: Bool { phase == .ready && !changingEditor && mic && accessibility && !conflict }
    var mode: String { smart ? tr("智能听写", "Smart dictation") : tr("快速听写", "Quick dictation") }
    var status: String {
        switch phase {
        case .welcome: return tr("为这台 Mac 准备听写", "Dictation for this Mac")
        case .preparing: return tr("正在准备本地模型", "Preparing models")
        case .recording: return starting ? tr("正在启动麦克风", "Starting microphone") : tr("正在聆听", "Listening")
        case .processing: return raw.isEmpty ? tr("正在识别", "Transcribing") : tr("正在整理", "Cleaning up")
        case .failed: return tr("准备未完成", "Setup incomplete")
        case .ready:
            if changingEditor { return smart ? tr("正在加载智能模型", "Loading cleanup") : tr("正在释放智能模型", "Unloading cleanup") }
            if conflict { return tr("快捷键正在被使用", "Shortcut in use") }
            if !mic || !accessibility { return tr("还差一步", "Finish setup") }
            return mode + tr("已就绪", " ready")
        }
    }

    init(monitor: Bool = true) {
        signal(SIGPIPE, SIG_IGN)
        runtime.onEvent = { [weak self] in self?.event($0) }
        guard monitor else { return }
        inputMonitor = InputDeviceMonitor { [weak self] in self?.refreshInputs() }
        refreshInputs()
        shortcutUnavailable = !keyboard.configure(trigger)
        keyboard.gesture.style = recordStyle
        keyboard.gesture.start = { [weak self] in
            guard let self, !((self.preferences || self.editingDictionary) && NSApp.isActive), !self.capturingKey, self.typingKey == nil, self.guiding == nil else { return false }
            self.begin()
            return self.phase == .recording
        }
        keyboard.gesture.onLatch = { [weak self] in
            guard let self, self.phase == .recording else { return }
            self.handsFree = true
            if !self.starting { self.showHUD(self.recordingHint) }
        }
        keyboard.gesture.stop = { [weak self] in self?.finish() }
        keyboard.gesture.cancel = { [weak self] in self?.cancel() }
        keyboard.copyLast = { [weak self] in self?.copyLast() }
        refresh()
        keyboard.listen()
        timer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in
            if let self, !self.active { self.refresh() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main) { [weak self] _ in self?.keyboard.noteInteraction() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification,
            object: nil, queue: .main) { [weak self] _ in self?.keyboard.reset() }
    }

    var recordingHint: String {
        handsFree ? tr("再按 \(trigger.title) 结束", "Press \(trigger.title) to finish") : mode
    }

    func chooseTrigger(_ choice: Trigger) {
        guard !active else { return }
        endKeyCapture()
        guard keyboard.configure(choice) else {
            shortcutError = tr("此快捷键已被占用，请换一个。", "That shortcut is in use. Try another.")
            return
        }
        trigger = choice
        shortcutUnavailable = false
        UserDefaults.standard.set(try? JSONEncoder().encode(choice), forKey: "shortcut")
        refresh()
    }

    func endKeyCapture() {
        typingKey = nil
        keyboard.recordingKey = nil
        capturingKey = false
        shortcutError = ""
    }

    func captureKey() {
        guard !active else { return }
        keyboard.disarm()
        shortcutError = ""
        capturingKey = true
        var possible: Trigger?
        var chord = false
        keyboard.recordingKey = { [weak self] event in
            guard let self, event.type == .flagsChanged || !event.isARepeat else { return }
            if event.keyCode == 53 { self.endKeyCapture(); return }
            let flags = event.modifierFlags.intersection([.command,.option,.control,.shift])
            if event.type == .flagsChanged {
                if flags.isEmpty {
                    if !chord, let candidate = possible, event.keyCode == candidate.code {
                        self.chooseTrigger(candidate)
                    }
                    chord = false
                    possible = nil
                } else {
                    if possible != nil { chord = true }
                    possible = Trigger.singles.first { $0.code == event.keyCode && $0.flag == flags }
                }
                return
            }
            possible = nil
            chord = !flags.isEmpty
            guard let key = Trigger.custom(event.keyCode, flags, event.charactersIgnoringModifiers ?? "") else {
                self.shortcutError = tr("请用修饰键、F 键或其他组合。Esc 取消。", "Use a modifier, F-key or another shortcut. Esc cancels.")
                return
            }
            if key.isTypingKey {
                self.endKeyCapture()
                self.typingKey = key
            } else { self.chooseTrigger(key) }
        }
    }

    func refresh() {
        let trusted = AXIsProcessTrusted()
        if trusted != accessibility {
            accessibility = trusted
            keyboard.listen()
        }
        let granted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        if mic != granted { mic = granted }
        let allowed = (rewriteRequested || smart || guiding == .screen) && CGPreflightScreenCaptureAccess()
        if screen != allowed { screen = allowed }
        if phase == .ready && !changingEditor {
            if smart && !screen { setSmart(false) }
            else if guiding == .screen && screen && !smart { setSmart(true) }
        }
        let competing = shortcutUnavailable || trigger == .command && NSWorkspace.shared.runningApplications.contains {
            $0.localizedName == "TypeWhisper" && !$0.isTerminated
        }
        if conflict != competing { conflict = competing }
        if let guiding, guiding.granted(mic: mic, access: accessibility, screen: screen) {
            dismissGuide()
        }
    }

    func requestMic() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                DispatchQueue.main.async { self.refresh() }
            }
        } else { privacy(.mic) }
    }

    func requestAccess() {
        privacy(.access)
    }

    func requestScreen() {
        privacy(.screen)
    }

    func dismissGuide() {
        if guiding == .screen && !screen { rewriteRequested = false }
        guiding = nil
        UserDefaults.standard.removeObject(forKey: "returnToSetup")
        guide(nil)
        openMain()
    }

    private func privacy(_ permission: Permission) {
        // Check the installed process again before opening Settings. Permission
        // can carry over from an update or change between timer ticks.
        refresh()
        if permission.granted(mic: mic, access: accessibility, screen: screen) {
            if permission == .screen && !smart { setSmart(true) }
            return
        }
        UserDefaults.standard.set(true, forKey: "returnToSetup")
        if guiding != permission {
            guiding = permission
            guide(permission)
        }
        let pane = permission.rawValue
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            login = SMAppService.mainApp.status == .enabled
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch { message = tr("请从「应用程序」打开应用后重试。", "Open from Applications and try again.") }
    }

    func startSetup(_ chosen: Plan) {
        prepare(chosen)
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined { requestMic() }
    }

    func prepare(_ chosen: Plan, install: Bool = true) {
        guard !active, !changingEditor else { return }
        clearWatches()
        recovering = false
        if install { Plan.pending = chosen }
        plan = chosen
        modelMemory = nil
        progress = 0
        phase = .preparing
        message = tr("准备离线运行环境…", "Preparing offline runtime…")
        screen = rewriteRequested && CGPreflightScreenCaptureAccess()
        smart = rewriteRequested && screen
        runtime.start(plan, install: install, smart: smart)
    }

    func setSmart(_ enabled: Bool) {
        guard phase == .ready, !changingEditor, enabled != smart else { return }
        rewriteRequested = enabled
        if enabled {
            screen = CGPreflightScreenCaptureAccess()
            guard screen else { requestScreen(); return }
        }
        stopTest()
        session = UUID()
        changingEditor = true
        smart = enabled
        message = ""
        runtime.configureEditor(enabled)
    }

    private func updateEditor(_ reply: Reply) {
        modelMemory = reply.modelMemory
        smart = reply.loaded == true
        rewriteRequested = smart
        changingEditor = false
        editorFailed = reply.label != nil
        message = reply.label ?? ""
        if smart { screen = CGPreflightScreenCaptureAccess() }
    }

    func interruptSetup() {
        runtime.stop()
        Plan.pending = nil
        phase = .welcome
        message = ""
    }

    func event(_ reply: Reply) {
        if reply.event == "cancelled" {
            if let id = reply.session { cancelWatch.removeValue(forKey: id)?.cancel() }
            return
        }
        if ["raw","error","result"].contains(reply.event) {
            guard reply.session == session, phase == .processing else { return }
        }
        switch reply.event {
        case "progress":
            guard !recovering else { return }
            progress = reply.fraction ?? 0
            message = reply.label ?? ""
        case "ready":
            if recovering {
                recovering = false
                if !changingEditor { updateEditor(reply) }
                return
            }
            phase = .ready
            plan.save()
            Plan.pending = nil
            updateEditor(reply)
            refresh()
        case "editor":
            updateEditor(reply)
        case "raw":
            raw = reply.text ?? ""
            showHUD(status)
        case "error", "result":
            guard phase == .processing else { return }
            let text = reply.text ?? ""
            var notice = reply.label ?? ""
            if reply.fallback == true { notice = tr("已保留原始转录", "Kept original transcript") }
            else if withImage && inFlight?.smart == false && !text.isEmpty { notice = tr("未能截取窗口，已保留原始听写", "Window unavailable. Kept the transcript.") }
            complete(text, notice: notice)
        case "fatal", "exit":
            modelMemory = nil
            if phase == .failed { return }
            recovering = false
            changingEditor = false
            if active { cancel() }
            clearWatches()
            runtime.stop()
            Plan.pending = nil
            phase = .failed
            message = reply.label ?? tr("本地模型无法加载。", "Unable to load models.")
            openMain()
        default: break
        }
    }

    private func begin() {
        guard usable else {
            if phase == .processing { showHUD(status) }
            else if phase == .preparing || changingEditor { showHUD(status) }
            return
        }
        guard selectedInput.available else { reportMissingInput(); return }
        let foreground = NSWorkspace.shared.frontmostApplication
        let expected = foreground?.processIdentifier
        interactionAtStart = keyboard.interaction
        let token = beginSession()
        hints = Vocabulary.terms(dictionary, app: appHints ? foreground?.localizedName : nil)
        // Never make the hotkey thread wait for an editor's AX response.
        focusQueue.async { [weak self] in
            let destination = Destination.recordingTarget(expected: expected)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.session == token, self.phase == .recording else { return }
                if destination?.secure == true {
                    self.cancel()
                    self.showHUD(tr("密码框已暂停听写", "Dictation paused for password field"))
                    return
                }
                self.target = destination
                self.startMicrophone(token)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.session == token, self.starting else { return }
            self.cancel()
            self.showHUD(tr("麦克风未就绪，请检查输入设备", "Microphone unavailable. Check input device."))
        }
    }

    @discardableResult func beginSession() -> UUID {
        stopTest()
        session = UUID()
        target = nil
        pendingJob = false
        message = ""
        raw = ""
        starting = true
        phase = .recording
        handsFree = false
        withImage = smart && screen
        showHUD(status)
        return session
    }

    private func startMicrophone(_ token: UUID) {
        let uid = inputUID
        audioQueue.async { [weak self] in
            guard let self else { return }
            let result = Result { try self.microphone.start(inputUID: uid) }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.session == token, self.phase == .recording else { return }
                if case .failure = result {
                    self.cancel()
                    self.message = tr("无法启动麦克风，请检查输入设备。", "Unable to start the microphone. Check input device.")
                    self.showHUD(self.message)
                    return
                }
                self.starting = false
                self.started = Date()
                self.showHUD(self.recordingHint)
                self.captureWindow(token)
                self.updateMeter(token)
            }
        }
    }

    private func captureWindow(_ token: UUID) {
        guard withImage && screen, let processID = target?.pid else { return }
        capture = Task { @MainActor [weak self] in
            guard let data = await WindowImage.capture(pid: processID), !Task.isCancelled,
                  let self, self.session == token, self.phase == .recording else { return }
            self.pendingJob = true
            self.runtime.submit(VoiceInput(session: token, pcm: Data(), rate: 0, smart: true, image: data))
        }
    }

    private func updateMeter(_ token: UUID) {
        guard phase == .recording, token == session else { return }
        level = microphone.level
        if Date().timeIntervalSince(started) >= 120 {
            finish()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.065) { [weak self] in self?.updateMeter(token) }
    }

    func finish() {
        guard let token = finishRecording() else { return }
        audioQueue.async { [weak self] in
            guard let self else { return }
            let (pcm, rate) = self.microphone.stop()
            DispatchQueue.main.async { [weak self] in
                self?.submitAudio(pcm, rate: rate, token: token)
            }
        }
    }

    func finishRecording() -> UUID? {
        guard phase == .recording else { return nil }
        keyboard.disarm()
        handsFree = false
        capture?.cancel()
        capture = nil
        starting = false
        phase = .processing
        level = 0
        showHUD(status)
        let token = session
        armDeadline(token, seconds: 4)
        return token
    }

    func submitAudio(_ pcm: Data, rate: Int, token: UUID) {
        guard token == session, phase == .processing else { return }
        let seconds = Double(pcm.count) / Double(max(1,rate)) / 4
        guard rate > 0, seconds >= 0.18 else {
            if pendingJob { interrupt(token) }
            complete("", notice: tr("录音太短，请再试一次", "Recording too short. Try again."))
            return
        }
        let useWindow = withImage && pendingJob
        pendingJob = true
        let clip = VoiceInput(session: token, pcm: pcm, rate: rate, smart: useWindow, image: nil,
                              language: Vocabulary.languages.contains(language) ? language : nil, terms: hints)
        inFlight = clip
        runtime.submit(clip)
        armDeadline(token, seconds: min(90, (smart ? 24 : 12) + seconds * (smart ? 1.6 : 0.7)))
    }

    private func armDeadline(_ token: UUID, seconds: Double) {
        timeout?.cancel()
        let deadline = DispatchWorkItem { [weak self] in
            guard let self, self.session == token, self.phase == .processing else { return }
            if !self.raw.isEmpty { self.history.add(self.raw) }
            self.cancel()
            self.message = tr("识别超时，可以重新听写", "Timed out. Try again.")
            self.showHUD(self.message)
        }
        timeout = deadline
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: deadline)
    }

    private func clearWatches() {
        for task in cancelWatch.values { task.cancel() }
        cancelWatch.removeAll()
    }

    private func interrupt(_ token: UUID) {
        runtime.cancel(token)
        // Restart only if the worker truly failed to acknowledge cancellation.
        let watch = DispatchWorkItem { [weak self] in
            guard let self, self.cancelWatch[token] != nil else { return }
            self.clearWatches()
            self.recovering = true
            self.modelMemory = nil
            self.changingEditor = false
            self.runtime.start(self.plan, install: false, smart: self.smart)
            // An immediate retry may be behind a wedged job. Replay only the
            // current uncommitted clip on the new, generation-fenced worker.
            if self.phase == .processing, let clip = self.inFlight, clip.session == self.session {
                self.runtime.submit(clip)
                self.armDeadline(self.session, seconds: self.smart ? 60 : 30)
                self.showHUD(tr("正在恢复识别", "Recovering"))
            }
        }
        cancelWatch[token] = watch
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: watch)
    }

    func cancel() {
        if testMonitor != nil { stopTest(); showHUD(tr("已取消", "Cancelled")); return }
        guard active else { return }
        keyboard.disarm()
        handsFree = false
        let token = session
        session = UUID()
        timeout?.cancel()
        timeout = nil
        capture?.cancel()
        capture = nil
        if phase == .recording {
            audioQueue.async { [microphone] in _ = microphone.stop() }
        }
        if pendingJob { interrupt(token) }
        inFlight = nil
        pendingJob = false
        starting = false
        raw = ""
        target = nil
        level = 0
        phase = .ready
        showHUD(tr("已取消", "Cancelled"))
    }

    private func complete(_ text: String, notice: String) {
        inFlight = nil
        timeout?.cancel()
        timeout = nil
        pendingJob = false
        phase = .ready
        defer { raw = ""; target = nil }
        if text.isEmpty {
            message = notice.isEmpty ? tr("没有听清，请再试一次", "No speech detected. Try again.") : notice
        } else {
            history.add(text)
            deliver(text, to: target, notice: notice, test: false)
            return
        }
        showHUD(message.isEmpty ? tr("听写完成", "Done") : message)
    }

    private func deliver(_ text: String, to destination: Destination?, notice: String, test: Bool) {
        let token = session
        Insertion.paste(text, target: destination, uninterrupted: { [weak self] in
            guard let self, !test else { return false }
            return self.keyboard.interaction == self.interactionAtStart
        }, isCurrent: { [weak self] in
            self?.session == token && self?.phase == .ready
        }) { [weak self] result in
            guard let self, token == self.session, self.phase == .ready else { return }
            let hint = test ? tr("请检查光标位置", "check cursor position") : tr("可按 ⌃⌥C 复制", "press ⌃⌥C to copy")
            switch result {
            case .changed: self.message = test ? tr("测试文字已输入", "Test text inserted") : notice
            case .dispatched:
                self.message = notice
                self.showHUD(notice.isEmpty ? tr("已发送粘贴指令", "Paste sent") : notice)
                return
            case .uncertain: self.message = tr("未能确认写入，", "Insertion unconfirmed, ") + hint
            case .moved: self.message = tr("输入位置已变化，", "Focus changed, ") + hint
            case .unavailable: self.message = tr("没有找到输入位置，", "No text field, ") + hint
            case .permission: self.message = tr("请在系统设置中重新允许声芽使用辅助功能", "Check Whisprout in System Settings → Accessibility")
            case .clipboard: self.message = tr("剪贴板不可用，", "Clipboard unavailable, ") + hint
            case .blocked: self.message = tr("密码框已暂停听写", "Dictation paused for password field")
            }
            self.showHUD(self.message.isEmpty ? tr("听写完成", "Done") : self.message)
        }
    }

    /// User-initiated, one click, one fixed string. No voice, screenshot or Return.
    func testInput() {
        guard accessibility && phase == .ready && !changingEditor else { return }
        stopTest()
        session = UUID()
        let id = session
        message = tr("请在 15 秒内点击其他应用的空白输入框，Esc 取消", "Click an empty field in another app within 15s. Esc cancels.")
        showHUD(message)
        testMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            guard let self else { return }
            self.stopTest()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self, self.session == id, self.phase == .ready else { return }
                guard let spot = Destination.current(prepare: true), !spot.secure, spot.editable,
                      spot.marker?.count == 0 || (Destination.read(spot.field, kAXValueAttribute) as? String) == ""
                else {
                    self.message = tr("未检测到空白输入框，已取消测试", "No empty field found. Test cancelled.")
                    self.showHUD(self.message)
                    return
                }
                self.deliver(tr("声芽测试", "Whisprout test"), to: spot, notice: "", test: true)
            }
        }
        let expiry = DispatchWorkItem { [weak self] in
            self?.stopTest()
            self?.message = tr("输入测试已结束", "Insertion test ended")
        }
        testExpiry = expiry
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: expiry)
    }

    private func stopTest() {
        if let testMonitor { NSEvent.removeMonitor(testMonitor) }
        testMonitor = nil
        testExpiry?.cancel()
        testExpiry = nil
    }

    func copyLast() {
        copyText(last)
    }

    func copyText(_ text: String) {
        guard !text.isEmpty else { return }
        guard Insertion.copy(text) else { showHUD(tr("复制失败", "Copy failed")); return }
        message = tr("已复制", "Copied")
        showHUD(message)
    }
}
