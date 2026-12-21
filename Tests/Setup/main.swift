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
