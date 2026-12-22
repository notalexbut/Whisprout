import SwiftUI

private func adaptive(_ regular: NSColor, _ dark: NSColor) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua,.darkAqua]) == .darkAqua ? dark : regular
    })
}
let pine = adaptive(NSColor(srgbRed: 0.025, green: 0.405, blue: 0.33, alpha: 1),
                    NSColor(srgbRed: 0.37, green: 0.86, blue: 0.72, alpha: 1))
private let ink = Color.primary
private let light = adaptive(NSColor(srgbRed: 0.958, green: 0.974, blue: 0.966, alpha: 1),
                             NSColor(srgbRed: 0.09, green: 0.12, blue: 0.115, alpha: 1))
private let quiet = adaptive(NSColor(srgbRed: 0.29, green: 0.36, blue: 0.34, alpha: 1), .lightGray)
private let surface = adaptive(.white, NSColor(srgbRed: 0.152, green: 0.18, blue: 0.175, alpha: 1))
private let deepGreen = Color(red: 0.025, green: 0.405, blue: 0.33)

struct Wave: View {
    var level: CGFloat
    var live: Bool
    var body: some View {
        HStack(spacing: 3) {
            let heights: [CGFloat] = [4,7,13,9,5,12,24,15,8,19,38,23,10,16,27,13,6,12,6]
            bars(heights)
            ZStack {
                Circle().fill(pine.opacity(0.09)).frame(width: 82, height: 82)
                Circle().fill(deepGreen.gradient).frame(width: 66, height: 66)
                Image(systemName: live ? "waveform" : "mic.fill")
                    .font(.system(size: 27, weight: .medium)).foregroundStyle(.white)
            }.padding(.horizontal, 5)
            bars(heights.reversed())
        }.accessibilityHidden(true)
    }
    private func bars(_ values: [CGFloat]) -> some View {
        HStack(spacing: 3) {
            ForEach(values.indices, id: \.self) { index in
                Capsule().fill(pine.opacity(0.22 + Double(values[index]) / 72))
                    .frame(width: 3, height: values[index] * (live ? 0.55 + level : 1))
            }
        }.animation(.linear(duration: 0.07), value: level)
    }
}

private struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 17).background(surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(ink.opacity(0.08)))
    }
}

private struct MainAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 15, weight: .semibold))
            .frame(maxWidth: .infinity).frame(height: 44)
            .foregroundStyle(.white)
            .background(deepGreen.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct Home: View {
    @ObservedObject var state: Dictation
    @State private var startAtModels = false
    private var required: Permission? { Permission.required(mic: state.mic, access: state.accessibility) }
    private var setup: Bool {
        [.welcome, .failed, .preparing].contains(state.phase) || (state.phase == .ready && required != nil)
    }
    private var intro: Bool { state.phase == .welcome }
    private func settings(_ models: Bool = false) {
        state.endKeyCapture()
        startAtModels = models
        state.preferences = true
    }
    var body: some View {
        Group {
            if state.preferences {
                SettingsPage(state: state, atModels: startAtModels)
                    .onDisappear { startAtModels = false; state.endKeyCapture() }
            } else {
                VStack(spacing: 16) {
                    HStack {
                        Image(systemName: "leaf.fill").foregroundStyle(pine)
                        Text(appDisplayName).font(.system(size: 16, weight: .bold, design: .rounded))
                        Spacer()
                        if !setup, !state.changingEditor, let memory = state.modelMemory {
                            Text(memory).font(.callout).foregroundStyle(quiet)
                                .help(tr("模型加载后的估算值，不含运行环境、缓存或听写时的临时内存。",
                                         "Estimated after loading. Excludes the runtime, cache and temporary memory used during dictation."))
                        }
                        Button { settings() } label: {
                            Image(systemName: "gearshape").font(.system(size: 17)).frame(width: 30, height: 30).contentShape(Rectangle())
                        }.buttonStyle(.plain).foregroundStyle(quiet)
                            .accessibilityLabel(tr("设置", "Settings")).help(tr("设置", "Settings"))
                            .disabled(state.active || state.changingEditor || state.phase == .preparing)
                            .keyboardShortcut(",", modifiers: .command)
                    }
                    if setup {
                        Spacer(minLength: 0)
                        Wave(level: 0, live: false)
                        VStack(spacing: 10) {
                            Text(headline).font(.system(size: 26, weight: .bold, design: .rounded))
                                .multilineTextAlignment(.center).minimumScaleFactor(0.85)
                            subtitle
                        }
                        Spacer(minLength: 0)
                        setupView
                    } else {
                        Dashboard(state: state)
                    }
                }
                .padding(.horizontal, 28).padding(.top, 9).padding(.bottom, 26)
            }
        }.frame(width: 486, height: 570).foregroundStyle(ink).background(light).tint(pine)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if state.capturingKey { state.endKeyCapture() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            if state.capturingKey { state.endKeyCapture() }
        }
        .alert(tr("用普通按键录音？", "Use a typing key?"), isPresented: Binding(
            get: { state.typingKey != nil }, set: { if !$0 { state.typingKey = nil } }
        ), presenting: state.typingKey) { key in
            Button(tr("使用 \(key.title)", "Use \(key.title)")) { state.chooseTrigger(key) }
            Button(tr("取消", "Cancel"), role: .cancel) { state.typingKey = nil }
        } message: { key in
            Text(tr("声芽运行时，\(key.title) 会在其他应用中触发听写，无法正常打出该字符。建议使用组合键。",
                    "While Whisprout runs, \(key.title) will trigger dictation instead of typing that character in other apps. A combination avoids this."))
        }
    }

    private var headline: String {
        if intro { return tr("在 Mac 上用声音打字", "Type with your voice") }
        if setup && state.phase == .ready { return tr("完成授权", "Finish setup") }
        return state.status
    }
    @ViewBuilder private var subtitle: some View {
        if intro {
            Text(tr("支持 30 种语言，可混合多种语言听写。",
                    "30 languages supported. Mix languages as you speak."))
                .foregroundStyle(quiet).multilineTextAlignment(.center).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        } else if setup {
            if state.phase == .preparing || state.phase == .ready {
                Text(tr("按顺序开启下方权限，已授权的项目会自动跳过。", "Allow the remaining permissions below."))
                    .foregroundStyle(quiet)
            }
        }
    }

    @ViewBuilder private var setupView: some View {
        if state.phase == .welcome || state.phase == .failed {
            let local = state.plan.filesPresent
            let recommended = state.plan == .recommended()
            Card {
                setupRow(local ? "checkmark.circle" : "arrow.down.circle",
                         local ? tr("已找到本地模型", "Models found on this Mac") :
                            (recommended ? tr("已为这台 Mac 选好模型", "Models chosen for your Mac") :
                                           tr("使用你选择的模型", "Using your selected models")),
                         local ? tr("验证后即可使用，无需重复下载。", "We’ll check the files and reuse them.") :
                            tr("只下载缺少的文件，之后可以离线听写。", "We’ll download missing files so you can dictate offline."))
                Divider()
                if required == nil {
                    setupRow("checkmark.shield", tr("权限已就绪", "Permissions ready"),
                             tr("麦克风和辅助功能都已开启，无需重新授权。",
                                "Microphone and Accessibility are already enabled."))
                } else if state.mic || state.accessibility, let required {
                    setupRow("lock.shield", tr("只需开启\(required.title)", "Allow \(required.title)"), required.detail)
                } else {
                    setupRow("lock.shield", tr("允许听写所需的权限", "Allow dictation access"),
                             tr("麦克风用来听写，辅助功能用来输入文字。",
                                "The microphone picks up your voice. Accessibility types the text at your cursor."))
                }
            }
            if state.phase == .failed {
                Text(state.message).lineLimit(3).font(.caption).foregroundStyle(.red).textSelection(.enabled)
            }
            Button(state.phase == .failed ? tr("重新准备", "Retry setup") : tr("开始设置", "Start setup")) {
                state.startSetup(state.plan)
            }.buttonStyle(MainAction())
            Button(tr("查看或更改模型", "View or change models")) { settings(true) }.buttonStyle(.plain).foregroundStyle(pine)
        } else {
            Card {
                step(.mic, granted: state.mic)
                Divider()
                step(.access, granted: state.accessibility)
            }
            if let next = required {
                Button(next == .mic ? tr("允许使用麦克风", "Allow microphone") : tr("打开辅助功能设置", "Open Accessibility settings")) {
                    if next == .mic { state.requestMic() } else { state.requestAccess() }
                }.buttonStyle(MainAction())
            } else {
                Label(tr("权限已就绪，模型载入后就能听写。", "Permissions ready. Dictation starts after loading."), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(pine)
            }
            if state.phase == .preparing {
                ProgressView(value: state.progress).progressViewStyle(.linear)
                HStack {
                    Text(state.message).lineLimit(1)
                    Spacer()
                    if state.progress > 0 && state.progress < 1 { Text("\(Int(state.progress * 100))%").monospacedDigit() }
                    Button(tr("取消", "Cancel"), action: state.interruptSetup).buttonStyle(.plain)
                }.foregroundStyle(quiet)
            }
        }
    }

    private func step(_ item: Permission, granted: Bool) -> some View {
        HStack(spacing: 13) {
            Image(systemName: granted ? "checkmark.circle.fill" : (item == .mic ? "1.circle" : "2.circle"))
                .font(.title2).foregroundStyle(granted || item == required ? pine : quiet)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).fontWeight(.semibold)
                Text(item.detail).font(.callout).foregroundStyle(quiet)
            }
            Spacer()
        }.frame(height: 63)
    }

    private func setupRow(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: symbol).font(.title2).foregroundStyle(pine).frame(width: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.callout).foregroundStyle(quiet).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }.padding(.vertical, 14)
    }

}

private struct Dashboard: View {
    @ObservedObject var state: Dictation
    private var shortcutDetail: String {
        if state.capturingKey { return tr("按下新快捷键，Esc 取消。", "Press a new shortcut. Esc cancels.") }
        if !state.shortcutError.isEmpty { return state.shortcutError }
        if state.conflict { return tr("按键有冲突，点右侧更换。", "Shortcut in use. Choose another key.") }
        switch state.recordStyle {
        case .automatic: return tr("按住说话，或轻按一次开始、再按结束。", "Hold to talk, or tap to start and stop.")
        case .hold: return tr("按住说话，松开输入。", "Hold to talk. Release to type.")
        case .toggle: return tr("轻按一次开始，再按一次结束。", "Tap to start, then tap again to finish.")
        }
    }
    private var busy: Bool { state.active || state.changingEditor }
    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            Card {
                HStack(spacing: 12) {
                    icon("keyboard")
                    detail(tr("录音快捷键", "Recording shortcut"), shortcutDetail)
                    Spacer(minLength: 0)
                    Button {
                        if state.capturingKey { state.endKeyCapture() } else { state.captureKey() }
                    } label: {
                        HStack(spacing: 6) {
                            Text(state.capturingKey ? tr("录入中", "Listening") : state.trigger.title)
                                .fontWeight(.medium)
                            Image(systemName: state.capturingKey ? "xmark" : "pencil").font(.caption)
                        }.padding(.vertical, 6).padding(.horizontal, 9)
                        .background(light, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(ink.opacity(0.12)))
                    }.buttonStyle(.plain).help(tr("按下一个键或组合键", "Record a key or combination"))
                }.frame(minHeight: 74)
                Divider()
                HStack(spacing: 12) {
                    icon("mic")
                    Text(InputDevice.title).font(.system(size: 14, weight: .medium)).fixedSize()
                    Spacer(minLength: 4)
                    Picker(InputDevice.title, selection: Binding(get: { state.inputUID }, set: state.selectInput)) {
                        ForEach(state.inputOptions) { input in
                            Text(input.name).tag(input.id).disabled(!input.available)
                        }
                    }.labelsHidden().pickerStyle(.menu)
                        .frame(width: 205).help(state.selectedInput.name).disabled(state.capturingKey)
                }.frame(height: 52)
                Divider()
                HStack(spacing: 12) {
                    icon("wand.and.stars")
                    detail(tr("智能改写", "Smart Rewrite"),
                           tr("本地小型语言模型会去掉语气词、补上标点。\n每次听写会截取当前窗口一次，用来核对术语拼写。",
                              "A small local language model edits your text. It checks spelling using one screenshot of the active window per dictation."))
                    Spacer(minLength: 0)
                    Toggle(tr("智能改写", "Smart Rewrite"), isOn: Binding(get: { state.smart }, set: state.setSmart))
                        .labelsHidden().toggleStyle(.switch)
                }.padding(.vertical, 13).disabled(state.capturingKey)
                Divider()
                Button { state.editingDictionary = true } label: {
                    HStack(spacing: 12) {
                        icon("character.book.closed")
                        Text(tr("个人词典", "Personal dictionary")).font(.system(size: 14, weight: .medium))
                        Spacer(minLength: 4)
                        let count = Vocabulary.terms(state.dictionary).count
                        if count > 0 {
                            Text(tr("\(count) 个词", count == 1 ? "1 term" : "\(count) terms")).foregroundStyle(quiet)
                        }
                        Image(systemName: "chevron.right").font(.callout.weight(.medium)).foregroundStyle(quiet)
                    }.frame(height: 55).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(state.capturingKey)
            }.disabled(busy)
            if state.active || state.changingEditor {
                HStack {
                    if state.phase == .recording && !state.starting {
                        Image(systemName: "waveform").foregroundStyle(pine)
                    } else { ProgressView().controlSize(.small) }
                    Text(state.handsFree ? state.recordingHint : state.status)
                    Spacer()
                    if state.handsFree { Button(tr("结束并输入", "Stop and type"), action: state.finish) }
                    if state.active { Button(tr("取消", "Cancel"), action: state.cancel) }
                }
            } else if !state.message.isEmpty && state.message != tr("已复制", "Copied") {
                Text(state.message).font(.callout).foregroundStyle(quiet).lineLimit(2)
            }
            HistoryList(state: state)
        }
        .sheet(isPresented: $state.editingDictionary) {
            DictionaryEditor(state: state)
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name).foregroundStyle(pine).font(.system(size: 17, weight: .medium))
            .frame(width: 23).accessibilityHidden(true)
    }

    private func detail(_ title: String, _ line: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 14, weight: .medium))
            Text(line).font(.callout).lineSpacing(2).foregroundStyle(quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct DictionaryEditor: View {
    @ObservedObject var state: Dictation
    @FocusState private var focused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(tr("个人词典", "Personal dictionary")).font(.title2.bold())
                Spacer()
                Text("\(Vocabulary.terms(state.dictionary).count) / 32").foregroundStyle(quiet)
            }
            Text(tr("添加常用人名、产品名或术语。每行一个，最多 32 个，每词不超过 64 字。", "Add names and terms, one per line. Up to 32 terms of 64 characters each."))
                .fixedSize(horizontal: false, vertical: true).foregroundStyle(quiet)
            TextEditor(text: $state.dictionary).font(.system(size: 15)).disableAutocorrection(true)
                .scrollContentBackground(.hidden).padding(10).frame(height: 200)
                .background(surface, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(ink.opacity(0.12)))
                .focused($focused).accessibilityLabel(tr("个人词典", "Personal dictionary"))
            HStack {
                Text(tr("仅保存在本机", "Saved on this Mac")).foregroundStyle(quiet).font(.callout)
                Spacer()
                Button(tr("完成", "Done")) { state.editingDictionary = false }.buttonStyle(.borderedProminent)
            }
        }.padding(24).frame(width: 414).background(light)
            .onAppear { focused = true }
    }
}

private struct HistoryList: View {
    @ObservedObject var state: Dictation
    @State private var expanded: UUID?
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tr("听写历史", "Dictation history")).font(.system(size: 15, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(tr("最近 20 条，退出后清空", "Last 20 · Cleared on quit")).font(.caption).foregroundStyle(quiet)
            }.padding(.horizontal, 3)
            if state.history.entries.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "waveform").font(.system(size: 28, weight: .medium)).foregroundStyle(pine)
                    Text(tr("在输入框里试着说一句话", "Try dictating into a text field")).font(.headline)
                    Text(tr("听写内容会显示在这里，方便随时复制。", "Your dictations will appear here for easy copying."))
                        .foregroundStyle(quiet)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(state.history.entries) { item in
                                if state.history.entries.first?.id != item.id { Divider() }
                                HStack(alignment: .top, spacing: 10) {
                                    Text(item.time, style: .time).font(.caption.monospacedDigit())
                                        .foregroundStyle(quiet).padding(.top, 4)
                                    Button { expanded = expanded == item.id ? nil : item.id } label: {
                                        Text(item.text).font(.system(size: 14)).lineSpacing(3)
                                            .multilineTextAlignment(.leading)
                                            .lineLimit(expanded == item.id ? nil : 3)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.vertical, 2).contentShape(Rectangle())
                                    }.buttonStyle(.plain).help(tr("展开或收起全文", "Expand or collapse"))
                                    HStack(spacing: 2) {
                                        Button { state.copyText(item.text) } label: {
                                            Image(systemName: "doc.on.doc").frame(width: 26, height: 24)
                                        }.accessibilityLabel(tr("复制", "Copy")).help(tr("复制", "Copy"))
                                        Button {
                                            state.history.remove(item.id)
                                            state.message = ""
                                        } label: {
                                            Image(systemName: "trash").frame(width: 26, height: 24)
                                        }.accessibilityLabel(tr("删除", "Delete")).help(tr("删除", "Delete"))
                                    }.buttonStyle(.plain).foregroundStyle(quiet)
                                }.padding(.vertical, 13).id(item.id)
                            }
                        }.padding(.horizontal, 15)
                    }.background(surface, in: RoundedRectangle(cornerRadius: 14))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .onChange(of: state.history.entries.first?.id) { _, id in
                            if let id { proxy.scrollTo(id, anchor: .top) }
                        }
                }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct SettingsPage: View {
    @ObservedObject var state: Dictation
    let atModels: Bool
    @State private var choice: Plan
    @State private var remove: String?
    @State private var local = [String]()
    @State private var failure = ""
    init(state: Dictation, atModels: Bool = false) {
        self.state = state
        self.atModels = atModels
        _choice = State(initialValue: state.plan)
    }
    private var dirty: Bool { choice != state.plan }
    private var locked: Bool { state.active || state.changingEditor || state.phase == .preparing }
    private func refresh() {
        local = (Plan.voices + Plan.editors).filter {
            ![state.plan.voice, state.plan.editor].contains($0) && FileManager.default.fileExists(atPath: Runtime.model($0).path)
        }
    }
    private func close() {
        state.endKeyCapture()
        state.preferences = false
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("设置", "Settings")).font(.system(size: 21, weight: .bold))
                Spacer()
                if dirty {
                    Button(tr("撤销模型更改", "Reset changes")) { choice = state.plan }.buttonStyle(.plain)
                }
                Button(dirty ? tr("应用模型", "Apply models") : tr("完成", "Done")) {
                    close()
                    if dirty { state.startSetup(choice) }
                }.buttonStyle(.borderedProminent).disabled(locked || state.capturingKey)
            }.padding(.horizontal, 24).frame(height: 54)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        section(tr("录音", "Recording")) { controls }
                        section(tr("听写", "Dictation")) { dictation }
                        section(tr("本地模型", "Local models")) { models }.id("models")
                        section(tr("通用", "General")) { general }
                    }.padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 24)
                        .disabled(locked)
                }
                .onAppear {
                    refresh()
                    if atModels { DispatchQueue.main.async { proxy.scrollTo("models", anchor: .top) } }
                }
            }
        }
        .confirmationDialog(tr("删除本机上的 \(remove ?? "")？", "Delete \(remove ?? "") from this Mac?"),
                            isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }),
                            titleVisibility: .visible) {
            Button(tr("删除模型", "Delete model"), role: .destructive) {
                if let name = remove, ![state.plan.voice, state.plan.editor].contains(name) {
                    do { try FileManager.default.removeItem(at: Runtime.model(name)); refresh() }
                    catch { failure = tr("未能删除模型，请检查文件权限后重试。", "Could not delete the model. Check file permissions and try again.") }
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).padding(.leading, 4).accessibilityAddTraits(.isHeader)
            Card { content() }
        }
    }

    private func row<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Text(title).fixedSize(horizontal: true, vertical: true)
            Spacer(minLength: 0)
            content()
        }.frame(minHeight: 42)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(quiet).lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 12)
    }

    private func toggle(_ title: String, _ binding: Binding<Bool>) -> some View {
        row(title) { Toggle(title, isOn: binding).labelsHidden().toggleStyle(.switch).controlSize(.small) }
    }

    @ViewBuilder private var controls: some View {
        row(tr("录音方式", "Mode")) {
            Picker(tr("录音方式", "Recording mode"), selection: $state.recordStyle) {
                ForEach(RecordingStyle.allCases, id: \.self) { Text($0.title).tag($0) }
            }.labelsHidden().pickerStyle(.segmented).frame(width: 282)
        }
        note(state.recordStyle.hint)
    }

    @ViewBuilder private var dictation: some View {
        row(tr("听写语言", "Dictation language")) {
            Picker(tr("听写语言", "Dictation language"), selection: $state.language) {
                Text(tr("自动检测", "Auto-detect")).tag("")
                Divider()
                ForEach(Vocabulary.languages, id: \.self) { code in
                    Text(InterfaceLanguage.current.locale.localizedString(forLanguageCode: code) ?? code).tag(code)
                }
            }.labelsHidden().frame(width: 216)
        }
        Divider()
        toggle(tr("用前台应用名辅助拼写", "Use active app name for spelling"), $state.appHints)
    }

    @ViewBuilder private var models: some View {
        model(tr("语音识别", "Speech"), $choice.voice, Plan.voices)
        Divider()
        model(tr("智能改写", "Smart Rewrite"), $choice.editor, Plan.editors)
        Divider()
        HStack {
            Text(Plan.computer + "  ·  " + choice.storageLabel)
                .font(.callout).foregroundStyle(quiet)
            Spacer()
            if choice != .recommended() {
                Button(tr("恢复推荐", "Use recommended")) { choice = .recommended() }
                    .buttonStyle(.plain).foregroundStyle(pine)
            }
        }.frame(minHeight: 42)
        if dirty {
            note(tr("点「应用模型」下载缺少的文件并切换模型。", "Apply models to download any missing files and switch."))
        } else if state.editorFailed || state.phase == .failed {
            Button(tr("重新准备模型", "Retry setup")) { close(); state.startSetup(choice) }.padding(.bottom, 12)
        }
        if !local.isEmpty {
            Divider()
            DisclosureGroup {
                ForEach(local, id: \.self) { name in
                    row(Plan.pretty(name)) {
                        Button(tr("删除", "Delete"), role: .destructive) { remove = name }
                            .disabled([choice.voice,choice.editor].contains(name))
                    }
                }
            } label: {
                Text(tr("其他已下载模型", "Other downloads")).frame(height: 42)
            }
        }
        if !failure.isEmpty { note(failure) }
    }

    private func model(_ title: String, _ binding: Binding<String>, _ names: [String]) -> some View {
        row(title) {
            Picker(title, selection: binding) {
                ForEach(names, id: \.self) { Text(Plan.pretty($0)).tag($0) }
            }.labelsHidden().frame(width: 245)
        }
    }

    @ViewBuilder private var general: some View {
        toggle(tr("登录时启动", "Launch at login"), Binding(get: { state.login }, set: state.setLogin))
        Divider()
        row(tr("自动输入", "Text insertion")) {
            Button(tr("测试输入", "Test insertion")) { close(); state.testInput() }
                .disabled(!state.accessibility || state.phase != .ready || dirty)
        }
        note(tr("测试时请点击其他应用的空白输入框。", "For the test, click an empty field in another app."))
    }
}

struct CapsuleHUD: View {
    @ObservedObject var state: Dictation
    let title: String
    var body: some View {
        HStack(spacing: 10) {
            if state.phase == .recording && !state.starting {
                HStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { i in
                        Capsule().fill(Color.mint).frame(width: 3, height: 5 + state.level * CGFloat([8,15,22,13,19,9,13][i]))
                    }
                }.animation(.linear(duration: 0.06), value: state.level)
            } else if state.phase == .processing || state.starting {
                ProgressView().controlSize(.small).colorScheme(.dark)
            }
            Text(title).lineLimit(1).font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
            if state.handsFree && state.phase == .recording {
                Button(action: state.finish) {
                    Image(systemName: "stop.circle.fill").font(.system(size: 21)).foregroundStyle(Color.mint)
                }.buttonStyle(.plain).accessibilityLabel(tr("结束并输入", "Stop and type"))
            }
            if state.active {
                Button(action: state.cancel) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 19))
                        .foregroundStyle(.white.opacity(0.9)).frame(width: 26,height: 32)
                }.buttonStyle(.plain).help(tr("取消听写 (Esc)", "Cancel dictation (Esc)")).accessibilityLabel(tr("取消听写", "Cancel dictation"))
            }
        }.padding(.horizontal, 21).frame(height: 46)
            .background(Color(red: 0.08, green: 0.17, blue: 0.15).opacity(0.97), in: Capsule())
    }
}
