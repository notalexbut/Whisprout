import Foundation

let cases: [(Int, Int, Int)] = [
    (8,0,0), (16,1,1), (18,1,1), (24,1,2),
    (32,2,2), (36,2,2), (48,2,3), (64,2,3), (128,2,3)
]
for (memory, voice, editor) in cases {
    precondition(Plan.recommended(memory) == Plan(voice: Plan.voices[voice], editor: Plan.editors[editor]))
}
let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let inventory = try JSONDecoder().decode([String: Plan.Entry].self, from: data)
precondition(Set(inventory.keys) == Set(Plan.voices + Plan.editors))
precondition(inventory.values.allSatisfy { $0.bytes > 0 && $0.files["config.json"] != nil })
print("Passed \(cases.count) hardware recommendations and \(inventory.count) model manifests.")
