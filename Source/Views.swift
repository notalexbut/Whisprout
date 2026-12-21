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
    private var intro: Bool { state.phase == .welcome && !runningFromImage }
    private func settings(_ models: Bool = false) {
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
                        Text("Whisprout").font(.system(size: 16, weight: .bold, design: .rounded))
                        Spacer()
                        Button { settings() } label: {
                            Label(tr("设置", "Settings"), systemImage: "gearshape")
                                .padding(.vertical, 6).contentShape(Rectangle())
                        }.buttonStyle(.plain).foregroundStyle(quiet)
                            .disabled(state.active || runningFromImage || state.phase == .preparing)
                            .keyboardShortcut(",", modifiers: .command)
                    }
                    Spacer(minLength: 0)
                    Wave(level: state.level, live: state.phase == .recording && !state.starting)
                    VStack(spacing: 10) {
                        Text(headline).font(.system(size: 26, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center).minimumScaleFactor(0.85)
                        subtitle
                    }
                    Spacer(minLength: 0)
                    if setup { setupView } else { transcript }
                }
                .padding(.horizontal, 28).padding(.top, 9).padding(.bottom, 26)
            }
        }.frame(width: 486, height: 570).foregroundStyle(ink).background(light).tint(pine)
    }

    private var headline: String {
        if runningFromImage { return tr("先移到应用程序", "Move to Applications") }
        if intro { return tr("在 Mac 上用声音打字", "Type with your voice") }
        if setup && state.phase == .ready { return tr("完成授权", "Finish setup") }
        if state.usable { return tr("可以开始听写了", "Ready to dictate") }
        return state.status
    }
    @ViewBuilder private var subtitle: some View {
        if intro {
            Text(tr("支持 30 种语言，中英文可以混在一句话里说。",
                    "Dictate in 30 languages. Mix Chinese and English in one sentence."))
                .foregroundStyle(quiet).multilineTextAlignment(.center).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        } else if setup {
            if state.phase == .preparing || state.phase == .ready {
                Text(tr("按顺序开启下方权限，已授权的项目会自动跳过。", "Allow the remaining permissions below."))
                    .foregroundStyle(quiet)
            }
        } else if state.changingEditor {
            ProgressView().controlSize(.small)
        } else if state.active {
            HStack(spacing: 12) {
                if state.phase == .recording && state.handsFree {
                    Button(tr("结束并输入", "Stop and type"), action: state.finish).buttonStyle(.borderedProminent)
                } else {
                    Text(state.phase == .processing ? tr("正在处理录音", "Working on your recording") :
                         (state.recordStyle == .hold ? tr("松开按键输入", "Release to type") : tr("再按一次结束", "Press again to finish")))
                        .foregroundStyle(quiet)
                }
                Button(tr("取消", "Cancel"), action: state.cancel).buttonStyle(.bordered)
            }
        } else if state.usable {
            HStack(spacing: 7) {
                Text(state.recordStyle == .hold ? tr("按住", "Hold") : tr("轻按", "Tap"))
                Text(state.trigger.title).fontWeight(.semibold)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(surface, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(ink.opacity(0.16)))
                Text(state.recordStyle == .hold ? tr("说话，松开输入", "to talk, release to type") :
                        tr("开始，再按一次结束", "to start, tap again to finish"))
            }.font(.system(size: 15)).foregroundStyle(quiet)
        } else if state.conflict {
            Button(tr("在设置中更换快捷键", "Change shortcut in Settings")) { settings() }
        }
    }

    @ViewBuilder private var transcript: some View {
        if !state.message.isEmpty {
            Text(state.message).font(.callout).foregroundStyle(quiet).lineLimit(2)
                .multilineTextAlignment(.center)
        }
        if state.editorFailed && !state.active {
            Button(tr("检查模型", "Check models")) { settings(true) }
        }
        Card {
            HStack {
                Text(tr("上一次听写", "Last dictation")).font(.headline)
                Spacer()
                if !state.last.isEmpty {
                    Button(action: state.copyLast) {
                        Label(tr("复制", "Copy"), systemImage: "doc.on.doc")
                    }.buttonStyle(.plain).foregroundStyle(pine).help(tr("复制全文  ⌃⌥C", "Copy all  ⌃⌥C"))
                    Button { state.last = ""; state.message = "" } label: {
                        Image(systemName: "trash").frame(width: 26, height: 26)
                    }.buttonStyle(.plain).foregroundStyle(quiet)
                        .accessibilityLabel(tr("清除上一次听写", "Clear last dictation"))
                        .help(tr("清除上一次听写", "Clear last dictation"))
                }
            }.frame(height: 28).padding(.top, 12)
            if state.last.isEmpty {
                Text(tr("先点进输入框试说一句。如果文字没有填进去，可以回来复制。", "Start in a text field. If your words don’t appear there, you can copy them here."))
                    .lineSpacing(4).foregroundStyle(quiet)
                    .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
                    .padding(.bottom, 10)
            } else {
                ScrollView {
                    Text(state.last).font(.system(size: 15)).lineSpacing(4).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 80).padding(.vertical, 12)
            }
        }
    }

    @ViewBuilder private var setupView: some View {
        if runningFromImage {
            Text(tr("把 Whisprout 拖到 Applications 文件夹，然后退出此副本。", "Drag Whisprout into Applications, then quit this copy."))
                .multilineTextAlignment(.center)
            Button(tr("在访达中显示并退出", "Show in Finder and quit")) {
                NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                NSApp.terminate(nil)
            }.buttonStyle(MainAction())
        } else if state.phase == .welcome || state.phase == .failed {
            Card {
                HStack {
                    Text(Plan.computer).fontWeight(.medium)
                    Spacer()
                    Text(state.plan.size + tr(" 模型", " of models")).foregroundStyle(quiet)
                }.frame(height: 43)
                Divider()
                modelRow("waveform", tr("语音识别", "Speech"), state.plan.voice)
                Divider()
                modelRow("sparkles", tr("看图与清理", "Vision & cleanup"), state.plan.editor)
            }
            if state.phase == .failed {
                Text(state.message).lineLimit(3).font(.caption).foregroundStyle(.red).textSelection(.enabled)
            } else {
                Text(tr("下载所需模型后即可离线使用。需要麦克风和辅助功能权限。", "Download once to dictate offline. Setup needs Microphone and Accessibility access."))
                    .font(.callout).foregroundStyle(quiet).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(state.phase == .failed ? tr("重新准备", "Retry setup") : (state.plan == .recommended() ? tr("使用推荐配置", "Use recommended models") : tr("使用当前配置", "Use selected models"))) {
                state.startSetup(state.plan)
            }.buttonStyle(MainAction())
            Button(tr("手动选择模型", "Choose models manually")) { settings(true) }.buttonStyle(.plain).foregroundStyle(pine)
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

    private func modelRow(_ symbol: String, _ title: String, _ model: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(pine).frame(width: 20)
            Text(title).fontWeight(.medium)
            Spacer()
            Text(Plan.pretty(model)).foregroundStyle(quiet).font(.system(size: 13, design: .rounded))
        }.frame(height: 44)
    }

}

struct SettingsPage: View {
    @ObservedObject var state: Dictation
    let atModels: Bool
    @State private var choice: Plan
    @State private var remove: String?
    @State private var local = [String]()
    @State private var failure = ""
    @State private var dictionaryOpen = false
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
            Text(tr("Whisprout 运行时，\(key.title) 会在其他应用中触发听写，无法正常打出该字符。建议使用组合键。",
                    "While Whisprout runs, \(key.title) will trigger dictation instead of typing that character in other apps. A combination avoids this."))
        }
        .confirmationDialog(tr("删除本机上的 \(remove ?? "")？", "Delete \(remove ?? "") from this Mac?"),
                            isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }),
                            titleVisibility: .visible) {
            Button(tr("删除模型", "Delete model"), role: .destructive) {
                if let name = remove, ![state.plan.voice, state.plan.editor].contains(name) {
                    do { try FileManager.default.removeItem(at: Runtime.model(name)); refresh() }
                    catch { failure = error.localizedDescription }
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
        row(tr("录音快捷键", "Shortcut")) {
            if state.trigger != .command && !state.capturingKey {
                Button(tr("恢复默认", "Reset")) { state.chooseTrigger(.command) }.buttonStyle(.plain).foregroundStyle(pine)
            }
            Button {
                if state.capturingKey { state.endKeyCapture() } else { state.captureKey() }
            } label: {
                HStack(spacing: 8) {
                    Text(state.capturingKey ? tr("请按键…", "Press keys…") : state.trigger.title).fontWeight(.medium)
                    Image(systemName: state.capturingKey ? "xmark" : "pencil").font(.caption)
                }.frame(minWidth: 84)
            }.controlSize(.large).help(tr("按下想用的键或组合键", "Record a key or shortcut"))
        }
        if !state.shortcutError.isEmpty {
            note(state.shortcutError)
        } else if state.capturingKey {
            note(tr("按下一个键或组合键。Esc 取消。", "Press a key or combination. Esc cancels."))
        } else if state.conflict {
            note(tr("此按键有冲突，请重新录入。", "This shortcut is in use. Record another one."))
        }
        Divider()
        row(tr("录音方式", "Mode")) {
            Picker(tr("录音方式", "Recording mode"), selection: $state.recordStyle) {
                ForEach(RecordingStyle.allCases, id: \.self) { Text($0.title).tag($0) }
            }.labelsHidden().pickerStyle(.segmented).frame(width: 216)
        }
        note(state.recordStyle.hint)
    }

    @ViewBuilder private var dictation: some View {
        row(tr("语言", "Language")) {
            Picker(tr("语言", "Language"), selection: $state.language) {
                Text(tr("自动检测", "Auto-detect")).tag("")
                Divider()
                ForEach(Vocabulary.languages, id: \.self) { code in
                    Text(Locale.current.localizedString(forLanguageCode: code) ?? code).tag(code)
                }
            }.labelsHidden().frame(width: 216)
        }
        Divider()
        toggle(tr("智能清理", "Smart cleanup"), Binding(get: { state.smart }, set: state.setSmart))
        note(state.smart ? tr("去除口头禅和重复词。关闭可释放模型内存。", "Removes fillers and repeats. Turn off to free memory.") :
                tr("快速听写只运行语音识别，不截图。", "Quick dictation uses speech recognition only."))
        if state.smart {
            Divider()
            toggle(tr("截图上下文", "Window context"), Binding(get: { state.context && state.screen }, set: { on in
                state.context = on
                if on && !state.screen { state.requestScreen() }
            }))
            note(tr("每次听写截取前台窗口一次，在本机校对术语拼写。", "Use one image of the active window for spelling hints."))
        }
        Divider()
        toggle(tr("用前台应用名辅助拼写", "Use active app name for spelling"), $state.appHints)
        Divider()
        DisclosureGroup(isExpanded: $dictionaryOpen) {
            TextEditor(text: $state.dictionary).disableAutocorrection(true).font(.body)
                .frame(height: 84).padding(6).scrollContentBackground(.hidden)
                .background(light, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel(tr("个人词典", "Personal dictionary"))
            note(tr("每行一个词，最多 32 个，每词不超过 64 字。", "One term per line. Up to 32 terms, 64 characters each."))
        } label: {
            HStack {
                Text(tr("个人词典", "Personal dictionary"))
                Spacer()
                Text("\(Vocabulary.terms(state.dictionary).count) / 32").foregroundStyle(quiet)
            }.frame(height: 42)
        }
    }

    @ViewBuilder private var models: some View {
        model(tr("语音识别", "Speech"), $choice.voice, Plan.voices)
        Divider()
        model(tr("清理与截图", "Cleanup & vision"), $choice.editor, Plan.editors)
        Divider()
        HStack {
            Text(Plan.computer + "  ·  " + choice.size + tr(" 模型", " of models"))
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
