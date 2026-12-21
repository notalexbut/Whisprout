import SwiftUI

precondition(Permission.required(mic: false, access: false) == .mic)
precondition(Permission.required(mic: false, access: true) == .mic)
precondition(Permission.required(mic: true, access: false) == .access)
precondition(Permission.required(mic: true, access: true) == nil)

let words = "  MLX \nCodex\nmlx\n\nWhisprout\n<|token|>\n" + String(repeating: "b", count: 65)
precondition(Vocabulary.terms(words, app: "Codex") == ["Codex", "MLX", "Whisprout"])
precondition(Vocabulary.terms(words) == ["MLX", "Codex", "Whisprout"])
precondition(Vocabulary.terms((0..<100).map(String.init).joined(separator:"\n")).count == 32)
precondition(Set(Vocabulary.languages).count == 30)
let clip = VoiceInput(session: UUID(), pcm: Data(), rate: 16000, smart: false, image: nil,
                      language: "zh", terms: Vocabulary.terms(words))
let packet = try JSONSerialization.jsonObject(with: JSONEncoder().encode(clip)) as! [String:Any]
precondition(packet["language"] as? String == "zh" && packet["image"] == nil)
precondition(packet["terms"] as? [String] == ["MLX", "Codex", "Whisprout"])
let original = Plan.pending
defer { Plan.pending = original }
Plan.pending = Plan.recommended(32)
precondition(Plan.pending == Plan.recommended(32))
Plan.pending = nil
precondition(Plan.pending == nil)
let item = BundleIcon.dragItem()
let file = item.item as! NSURL
precondition(file.isFileURL && file as URL == Bundle.main.bundleURL)
precondition(file.writableTypes(for: NSPasteboard.withUniqueName()).contains(.fileURL))
print("Passed permission routing, resume state, file drag, language and vocabulary checks.")

precondition(RecordingStyle.allCases == [.hold,.toggle])
let keys = KeyGesture()
var log = [String]()
keys.start = { log.append("start"); return true }
keys.stop = { log.append("finish") }
keys.onLatch = { log.append("latched") }
keys.cancel = { log.append("cancel") }
func expect(_ wanted: [String]) {
    precondition(log == wanted, "Expected \(wanted), got \(log)")
    log.removeAll()
}
keys.down()
keys.down()
keys.beginPending()
expect(["start"])
keys.up()
keys.up()
expect(["finish"])
keys.down()
keys.chord()
keys.up()
expect([])
keys.down()
keys.beginPending()
keys.chord()
keys.up()
expect(["start","cancel"])
keys.style = .toggle
keys.down()
keys.beginPending()
expect([])
keys.up()
expect(["start","latched"])
precondition(keys.latched)
keys.down()
keys.chord()
keys.up()
expect([])
precondition(keys.latched)
keys.down()
keys.down()
keys.up()
keys.up()
expect(["finish"])
precondition(!keys.latched)
keys.down()
keys.up()
keys.clear()
keys.up()
expect(["start","latched"])
keys.down()
keys.up()
expect(["start","latched"])
keys.clear()
keys.start = { false }
keys.down()
keys.up()
expect([])
precondition(!keys.latched)
precondition(Trigger.singles.count == 8 && Set(Trigger.singles.map(\.title)).count == 8)
precondition(Trigger.custom(53, [], "") == nil)
precondition(Trigger.custom(8, [.control,.option], "c") == nil)
precondition(Trigger.custom(8, [.command], "c") == nil)
precondition(Trigger.custom(49, [], " ") == nil)
precondition(Trigger.custom(122, [], "")?.title == "F1")
precondition(Trigger.custom(40, [], "k")?.isTypingKey == true)
let combo = Trigger.custom(40, [.control,.option], "k")!
precondition(combo.title == "⌃⌥K" && !combo.isTypingKey)
let suite = "Whisprout.Test.\(UUID().uuidString)"
let prefs = UserDefaults(suiteName: suite)!
defer { prefs.removePersistentDomain(forName: suite) }
precondition(Trigger.saved(prefs) == .command && RecordingStyle.saved(prefs) == .hold)
prefs.set(try JSONEncoder().encode(combo), forKey:"shortcut")
prefs.set("toggle", forKey:"recordStyle")
precondition(Trigger.saved(prefs) == combo && RecordingStyle.saved(prefs) == .toggle)
print("Passed Hold, Toggle, cancellation, repeated keys, chords, conflicts, single keys and shortcut preferences.")
