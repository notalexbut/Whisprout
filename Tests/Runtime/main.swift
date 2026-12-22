import Foundation

// Use the installed local models without opening any window or requesting TCC.
let runtime = Runtime()
let plan = Plan.recommended(16)
var stage = 0
var speechBytes: Int64 = 0
let expected = [false,true,false,true,false]
runtime.onEvent = { reply in
    if reply.event == "progress" { return }
    print(reply.event, reply.loaded as Any, reply.label ?? "", reply.modelMemory ?? "")
    precondition(reply.event == (stage == 0 ? "ready" : "editor"))
    precondition(reply.loaded == expected[stage])
    guard let bytes = reply.modelBytes, bytes > 0 else { fatalError("Missing model memory measurement") }
    if stage == 0 { speechBytes = bytes }
    precondition(expected[stage] ? bytes > speechBytes + 500_000_000 : abs(bytes - speechBytes) < 100_000_000)
    stage += 1
    if stage == expected.count {
        runtime.stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            print("Passed 2 editor load/unload cycles over native pipes.")
            exit(0)
        }
    } else {
        runtime.configureEditor(expected[stage])
    }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 120) { exit(1) }
runtime.start(plan, install: false, smart: false)
dispatchMain()
