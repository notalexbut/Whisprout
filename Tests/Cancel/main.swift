import Foundation

// Run against the production worker with synthetic audio. No global keyboard
// monitors, microphone, target UI, or pasteboard access is needed.
let state = Dictation(monitor: false)
let audio = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
precondition(audio.count > 16000 * 4)
var round = 0
var old = UUID()
var current = UUID()
var acknowledgements = 0
var completed = 0
var start = Date()
var hud = ""
state.showHUD = { hud = $0 }

func startClip(_ data: Data) -> UUID {
    precondition(state.phase == .ready)
    let id = state.beginSession()
    precondition(state.active && state.starting && hud == tr("正在启动麦克风", "Starting microphone"))
    precondition(state.finishRecording() == id)
    state.submitAudio(data, rate: 16000, token: id)
    return id
}
func cycle() {
    round += 1
    // Cancel while initializing, then ignore both a delayed release and stale mic callback.
    let early = state.beginSession()
    state.cancel()
    state.finish()
    state.submitAudio(audio, rate: 16000, token: early)
    precondition(!state.active && !state.starting)
    _ = startClip(Data())
    precondition(state.phase == .ready && state.message.contains(tr("太短", "too short")))
    let previous = state.last
    old = startClip(audio + audio + audio)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) {
        precondition(state.phase == .processing)
        state.cancel()
        precondition(state.phase == .ready && hud == tr("已取消", "Cancelled"))
        start = Date()
        current = startClip(audio)
        state.event(Reply(event:"raw",session:old,text:"late raw"))
        state.event(Reply(event:"result",session:old,text:"stale"))
        state.event(Reply(event:"error",session:old,label:"stale"))
        precondition(state.phase == .processing && state.status == tr("正在识别", "Transcribing") && state.last == previous)
    }
}
state.runtime.onEvent = { response in
    switch response.event {
    case "progress": return
    case "ready":
        precondition(round == 0 && response.loaded == false)
        state.phase = .ready
        cycle()
    case "cancelled":
        precondition(response.session == old)
        acknowledgements += 1
        state.event(response)
        print("cancel ack", round, Date().timeIntervalSince(start))
    case "result":
        precondition(response.session == current && acknowledgements == round)
        state.event(response)
        precondition(state.phase == .ready && state.last.contains("三点"))
        completed += 1
        print("new result", round, Date().timeIntervalSince(start))
        if completed < 5 { cycle() } else {
            // Keep the worker alive past all cancellation watchdog deadlines.
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.25) {
                precondition(state.phase == .ready && completed == 5 && acknowledgements == 5)
                state.runtime.stop()
                print("PASS: 5 cancellations followed immediately by real transcriptions")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(0) }
            }
        }
    default:
        fatalError("Unexpected response: \(response.event) \(response.label ?? "")")
    }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 75) { exit(2) }
state.runtime.start(Plan.recommended(16),install:false,smart:false)
dispatchMain()
