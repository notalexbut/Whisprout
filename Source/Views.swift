import SwiftUI

let pine = Color(red: 0.03, green: 0.43, blue: 0.35)
private let ink = Color(red: 0.08, green: 0.19, blue: 0.17)
private let light = Color(red: 0.96, green: 0.973, blue: 0.964)
private let quiet = Color(red: 0.32, green: 0.4, blue: 0.38)

struct Wave: View {
    var level: CGFloat
    var live: Bool
    var body: some View {
        HStack(spacing: 3) {
            let heights: [CGFloat] = [4,7,13,9,5,12,24,15,8,19,38,23,10,16,27,13,6,12,6]
            bars(heights)
            ZStack {
                Circle().fill(pine.opacity(0.09)).frame(width: 82, height: 82)
                Circle().fill(pine.gradient).frame(width: 66, height: 66)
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
            .padding(.horizontal, 17).background(.white, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(ink.opacity(0.08)))
    }
}

private struct MainAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 15, weight: .semibold))
            .frame(maxWidth: .infinity).frame(height: 44)
            .foregroundStyle(.white)
            .background(pine.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct Home: View {
    @ObservedObject var state: Dictation
    @State private var models = false
    private var required: Permission? {
        Permission.required(mic: state.mic, access: state.accessibility)
    }
    private var setup: Bool {
        [.welcome, .failed, .preparing].contains(state.phase) || (state.phase == .ready && required != nil)
    }
    var body: some View {
        VStack(spacing: 15) {
            HStack {
                Image(systemName: "leaf.fill").foregroundStyle(pine)
                Text("Whisprout").font(.system(size: 16, weight: .bold, design: .rounded))
                Spacer()
                Button { state.preferences = true } label: {
                    Image(systemName: "gearshape").font(.system(size: 17))
                }.buttonStyle(.plain).disabled(state.active || runningFromImage).help(tr("偏好设置", "Preferences"))
            }
            Spacer(minLength: 0)
            Wave(level: state.level, live: state.phase == .recording)
            VStack(spacing: 9) {
                Text(runningFromImage ? tr("先移到应用程序", "Move to Applications") :
                     (setup && state.phase == .ready ? tr("设置听写", "Finish setup") : state.status))
                    .font(.system(size: 25, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                if setup {
                    Text(runningFromImage ? tr("请在应用程序中打开后再授权。", "Open the installed app before granting access.") :
                         Plan.computer + "  ·  " + state.plan.size + tr(" 模型", " models"))
                        .foregroundStyle(quiet)
                } else if state.changingEditor {
                    ProgressView().controlSize(.small)
                } else if state.active {
                    HStack(spacing: 10) {
                        Text(state.phase == .recording ? tr("按住说话，松开输入", "Hold to talk, release to type") : tr("按 Esc 取消", "Press Esc to cancel")).foregroundStyle(quiet)
                        Button(tr("取消", "Cancel"), action: state.cancel).buttonStyle(.borderless).foregroundStyle(pine)
                    }
                } else if state.usable {
                    HStack(spacing: 6) {
                        Text(tr("按住", "Hold"))
                        Text(state.trigger.title).fontWeight(.semibold).padding(.horizontal, 7)
                            .padding(.vertical, 3).background(.white, in: RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(ink.opacity(0.16)))
                        Text(tr("说话，松开输入", "to talk, release to type"))
                    }.foregroundStyle(quiet)
                } else {
                    Text(state.conflict ? tr("请退出 TypeWhisper，或在设置中更换按键。", "Quit TypeWhisper or change the shortcut in Preferences.") : tr("完成授权后即可在任意输入框使用。", "Allow access to type in other apps."))
                        .foregroundStyle(quiet)
                }
            }
            Spacer(minLength: 0)
            if setup {
                setupView
            } else {
                // Window access is optional and never blocks the shortcut.
                Card {
                    setting("wand.and.stars", tr("智能清理", "Smart cleanup"),
                            state.smart ? tr("去掉口头禅，关闭可释放模型内存", "Remove fillers. Turn off to free memory.") : tr("仅语音识别，开启时加载清理模型", "Off saves memory. On loads the editor."),
                            Binding(get: { state.smart }, set: state.setSmart))
                    Divider()
                    if state.needsScreen {
                        HStack(spacing: 12) {
                            Image(systemName: "macwindow").font(.system(size: 17)).frame(width: 22).foregroundStyle(pine)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(tr("截图上下文（可选）", "Window context · optional")).fontWeight(.medium)
                                Text(tr("截取前台窗口一次，辅助拼写", "One window image for spelling hints."))
                                    .font(.system(size: 12)).foregroundStyle(quiet)
                            }
                            Spacer(minLength: 0)
                            Button(tr("跳过", "Skip")) { state.context = false }.buttonStyle(.plain)
                            Button(tr("开启", "Enable"), action: state.requestScreen).foregroundStyle(pine)
                        }.frame(height: 61)
                    } else {
                        setting("macwindow", tr("截图上下文", "Window context"),
                                state.smart ? tr("参考当前窗口，校正术语拼写", "Use the active window for spelling hints.") :
                                    tr("快速听写不截图", "Quick dictation never captures the screen."),
                                Binding(get: { state.smart && state.context && state.screen }, set: { value in
                                    state.context = value
                                    if value && !state.screen { state.requestScreen() }
                                }))
                            .disabled(!state.smart).opacity(state.smart ? 1 : 0.45)
                    }
                }.disabled(state.active || state.changingEditor)
                if state.mic && state.accessibility {
                    Card {
                        HStack {
                            Text(tr("上一次听写", "Last dictation")).fontWeight(.medium)
                            Spacer()
                            Button(action: state.copyLast) {
                                Label(tr("复制", "Copy"), systemImage: "doc.on.doc")
                            }.buttonStyle(.plain).foregroundStyle(pine).disabled(state.last.isEmpty)
                                .opacity(state.last.isEmpty ? 0.5 : 1).help(tr("复制全文  ⌃⌥C", "Copy all  ⌃⌥C"))
                        }.padding(.top, 14)
                        Text(state.last.isEmpty ? tr("未能输入时，可在这里复制全文。", "If insertion fails, copy the text here.") : state.last)
                            .font(.system(size: 13)).lineLimit(2).foregroundStyle(quiet)
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
                            .padding(.vertical, 10)
                    }
                }
                if !state.message.isEmpty {
                    Text(state.message).foregroundStyle(quiet).font(.caption).lineLimit(2)
                }
                HStack {
                    Label(tr("本地运行", "On device"), systemImage: "lock.fill").foregroundStyle(pine)
                    Spacer()
                    Button { models = true } label: {
                        HStack { Text(tr("模型管理", "Models")); Image(systemName: "chevron.right").font(.caption) }
                    }.buttonStyle(.plain).disabled(state.active || state.changingEditor)
                }.padding(.horizontal, 4).foregroundStyle(quiet)
            }
        }
        .padding(.horizontal, 27).padding(.top, 7).padding(.bottom, 24)
        .frame(width: 454, height: 565).foregroundStyle(ink).background(light)
        .preferredColorScheme(.light).tint(pine)
        .sheet(isPresented: $models) { Models(state: state, plan: state.plan) }
        .sheet(isPresented: $state.preferences) { Preferences(state: state) }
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
                modelRow("waveform", tr("语音识别", "Speech"), state.plan.voice)
                Divider()
                modelRow("sparkles", tr("看图与清理", "Vision & cleanup"), state.plan.editor)
            }
            if state.phase == .failed {
                Text(state.message).lineLimit(3).font(.caption).foregroundStyle(.red).textSelection(.enabled)
            } else {
                Label(tr("下载缺少的模型，随后授权麦克风和辅助功能。", "Download missing models and allow mic and Accessibility access."), systemImage: "lock")
                    .font(.system(size: 12)).foregroundStyle(quiet).fixedSize(horizontal: false, vertical: true)
                Text(tr("语音和窗口画面只在本机处理。", "Your voice and window images stay on this Mac.")).foregroundStyle(quiet)
            }
            Button(state.phase == .failed ? tr("重新准备", "Retry setup") : (state.plan == .recommended() ? tr("使用推荐配置", "Use recommended models") : tr("使用当前配置", "Use selected models"))) {
                state.startSetup(state.plan)
            }.buttonStyle(MainAction())
            Button(tr("手动选择模型", "Choose models manually")) { models = true }.buttonStyle(.plain).foregroundStyle(pine)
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
        }.frame(height: 53)
    }

    private func setting(_ icon: String, _ title: String, _ detail: String, _ binding: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 17)).frame(width: 22).foregroundStyle(pine)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .medium))
                Text(detail).font(.system(size: 12)).foregroundStyle(quiet)
            }
            Spacer()
            Toggle(title, isOn: binding).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }.frame(height: 61)
    }
}

struct Preferences: View {
    @ObservedObject var state: Dictation
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(tr("偏好设置", "Preferences")).font(.title2.bold())
            Picker(tr("按住听写", "Hold to talk"), selection: $state.trigger) {
                ForEach(Trigger.allCases, id: \.self) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            Picker(tr("听写语言", "Speech language"), selection: $state.language) {
                Text(tr("自动检测（推荐）", "Auto-detect (recommended)")).tag("")
                ForEach(Vocabulary.languages, id: \.self) { code in
                    Text(Locale.current.localizedString(forLanguageCode: code) ?? code).tag(code)
                }
            }
            Toggle(tr("将前台应用名称用作拼写提示", "Use the active app’s name as a spelling hint"), isOn: $state.appHints)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(tr("个人词典", "Personal dictionary")).fontWeight(.semibold)
                    Spacer()
                    Text("\(Vocabulary.terms(state.dictionary).count) / 32").foregroundStyle(.secondary)
                }
                TextEditor(text: $state.dictionary).font(.body).disableAutocorrection(true)
                    .frame(height: 72).padding(4).background(.background, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(.secondary.opacity(0.3)))
                Text(tr("每行一个词，最长 64 字。仅使用前 32 个有效词。", "One term per line, up to 64 characters. First 32 valid terms apply."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle(tr("登录时启动", "Launch at login"), isOn: Binding(get: { state.login }, set: state.setLogin))
            HStack {
                Button(tr("测试自动输入", "Test insertion")) { dismiss(); state.testInput() }
                    .disabled(!state.accessibility || state.phase != .ready || state.changingEditor)
                Text(tr("点击另一个应用的空白输入框，将写入「Whisprout 测试」。", "Click an empty field in another app to insert “Whisprout test”.")).font(.caption)
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            Text(tr("⌃⌥C  复制上一次听写       Esc  取消", "⌃⌥C  Copy last dictation        Esc  Cancel"))
            Text("Whisprout 0.2.0").font(.caption).foregroundStyle(.secondary)
            Text(tr("截图仅用于智能听写。声音和截图不保存到文件，最近一次文字仅保留到退出。单次听写最长 2 分钟。", "Audio and screenshots stay in memory. Last text clears on quit. Dictation is limited to two minutes."))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(tr("清除上一次听写", "Clear last dictation")) { state.last = ""; state.message = "" }.disabled(state.last.isEmpty)
                Spacer()
                Button(tr("完成", "Done")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.frame(width: 350).padding(26)
    }
}

struct Models: View {
    @ObservedObject var state: Dictation
    @Environment(\.dismiss) var dismiss
    @State private var voice: String
    @State private var editor: String
    @State private var remove: String?
    @State private var local: [String] = []
    @State private var failure = ""
    init(state: Dictation, plan: Plan) {
        self.state = state
        _voice = State(initialValue: plan.voice)
        _editor = State(initialValue: plan.editor)
    }
    private var choice: Plan { Plan(voice: voice, editor: editor) }
    private func refresh() {
        local = (Plan.voices + Plan.editors).filter { FileManager.default.fileExists(atPath: Runtime.model($0).path) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(tr("模型管理", "Models")).font(.title2.bold())
                Spacer()
                Button(tr("恢复推荐", "Restore defaults")) { voice = Plan.recommended().voice; editor = Plan.recommended().editor }
            }
            Text(Plan.computer + "  ·  " + choice.size + tr(" 模型", " models")).foregroundStyle(.secondary)
            Picker(tr("语音识别", "Speech"), selection: $voice) {
                ForEach(Plan.voices, id: \.self) { Text(Plan.pretty($0)).tag($0) }
            }
            Picker(tr("智能听写", "Smart dictation"), selection: $editor) {
                ForEach(Plan.editors, id: \.self) { Text(Plan.pretty($0)).tag($0) }
            }
            if choice != .recommended() {
                Text(tr("自选配置会影响响应速度与内存占用。", "Model choice affects speed and memory use.")).font(.caption).foregroundStyle(.secondary)
            }
            if !local.isEmpty {
                Divider()
                Text(tr("本地模型", "Installed models")).font(.headline)
                ForEach(local, id: \.self) { name in
                    HStack {
                        Text(Plan.pretty(name))
                        Spacer()
                        if state.phase == .ready && [state.plan.voice, state.plan.editor].contains(name) {
                            Text(name == state.plan.editor && !state.smart ? tr("未加载", "Unloaded") : tr("使用中", "Active")).font(.caption).foregroundStyle(pine)
                        } else {
                            Button(tr("删除", "Delete")) { remove = name }.buttonStyle(.borderless)
                        }
                    }
                }
            }
            if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
            HStack {
                Button(tr("取消", "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(state.editorFailed && choice == state.plan ? tr("重新准备", "Retry setup") : tr("应用配置", "Apply")) { dismiss(); state.startSetup(choice) }
                    .keyboardShortcut(.defaultAction).disabled(state.phase == .ready && choice == state.plan && !state.editorFailed)
            }
        }.frame(width: 350).padding(26).onAppear { refresh() }
            .confirmationDialog(tr("删除本机上的 \(remove ?? "")？", "Delete \(remove ?? "") from this Mac?"), isPresented: Binding(
                get: { remove != nil }, set: { if !$0 { remove = nil } }
            ), titleVisibility: .visible) {
                Button(tr("删除模型", "Delete model"), role: .destructive) {
                    if let name = remove {
                        do { try FileManager.default.removeItem(at: Runtime.model(name)); refresh() }
                        catch { failure = error.localizedDescription }
                    }
                }
            }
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
            if state.active {
                Button(action: state.cancel) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 19))
                        .foregroundStyle(.white.opacity(0.9)).frame(width: 26,height: 32)
                }.buttonStyle(.plain).help(tr("取消听写 (Esc)", "Cancel dictation (Esc)")).accessibilityLabel(tr("取消听写", "Cancel dictation"))
            }
        }.padding(.horizontal, 21).frame(height: 46)
            .background(ink.opacity(0.96), in: Capsule())
    }
}
