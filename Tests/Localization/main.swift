import Foundation

let expected = CommandLine.arguments[1]
let selected = InterfaceLanguage.current
let english = expected == "en"
let traditional = expected == "zh-Hant"
print("Language", selected.rawValue, appDisplayName, InstallView.title(.offer), Permission.access.title)
precondition(selected.rawValue == expected)
precondition(appDisplayName == (english ? "Whisprout" : traditional ? "聲芽" : "声芽"))
precondition(selected.engineFlags == (english ? ["--english"] : []))
precondition(Permission.access.title == (english ? "Accessibility" : traditional ? "輔助使用" : "辅助功能"))
precondition(Trigger.command.title == (english ? "Right ⌘" : "右 ⌘"))
for space in ["空格", "Space", " "] {
    let shortcut = Trigger(code: 49, modifiers: 0, key: space)
    precondition(shortcut.title == (english ? "Space" : traditional ? "空白鍵" : "空格"))
}
func check(_ value: String) {
    precondition(!value.isEmpty)
    let hasChinese = value.unicodeScalars.contains { (0x3400...0x9fff).contains($0.value) }
    precondition(hasChinese != english, value)
    if !english { precondition(!value.contains("Whisprout"), value) }
}
for key in ["NSMicrophoneUsageDescription", "NSScreenCaptureUsageDescription"] {
    check(Bundle.main.object(forInfoDictionaryKey: key) as! String)
}
for step in Installer.Step.allCases {
    check(InstallView.title(step))
    if !InstallView.detail(step).isEmpty { check(InstallView.detail(step)) }
}
for permission in [Permission.mic, .access, .screen] {
    check(permission.title)
    check(permission.detail)
    check(permission.listInstruction)
    check(permission.repairInstruction)
    precondition(permission.repairInstruction.contains("−") == (permission != .mic))
}
for style in RecordingStyle.allCases { check(style.title); check(style.hint) }
for code in Vocabulary.languages { check(selected.locale.localizedString(forLanguageCode: code)!) }
check(InputDevice.title)
check(InputDevice.system.name)
precondition(Plan.computer.contains(english ? "RAM" : traditional ? "記憶體" : "内存"))
check(Plan.recommended().storageLabel)
let sample = try JSONDecoder().decode(Reply.self, from: Data(#"{"event":"ready","modelBytes":3790000000}"#.utf8))
check(sample.modelMemory!)
precondition(sample.modelMemory!.contains("3.8 GB"))
precondition(Reply(event: "ready").modelMemory == nil)
precondition(Reply(event: "editor", modelBytes: 0).modelMemory == nil)
