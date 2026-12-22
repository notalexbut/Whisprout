// Exercise the packaged app without launching it or writing to /Applications.
import Foundation
import Security

// Reuse the previous release's privacy identity when upgrading Developer ID builds.
func checkPrivacyIdentity(previous: URL, updated: URL) {
    var old: SecStaticCode?, new: SecStaticCode?, requirement: SecRequirement?
    precondition(SecStaticCodeCreateWithPath(previous as CFURL, [], &old) == errSecSuccess)
    precondition(SecStaticCodeCreateWithPath(updated as CFURL, [], &new) == errSecSuccess)
    var info: CFDictionary?
    precondition(SecCodeCopySigningInformation(old!, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess)
    guard let values = info as? [String: Any], let cms = values[kSecCodeInfoCMS as String] as? Data,
          !cms.isEmpty else { return } // Local ad hoc builds are bound to their own binary.
    precondition(SecCodeCopyDesignatedRequirement(old!, [], &requirement) == errSecSuccess && requirement != nil)
    precondition(SecStaticCodeCheckValidity(new!, [], requirement) == errSecSuccess,
                 "New release no longer satisfies the previous app's designated requirement")
    print("Verified previous Developer ID privacy identity.")
}

let fm = FileManager.default
let wrapper = URL(fileURLWithPath: CommandLine.arguments[1])
let volume = wrapper.deletingLastPathComponent()
let source = wrapper.appendingPathComponent(Installation.payloadPath)
precondition(Installation.isInstaller(source))
precondition(Installation.validInstaller(wrapper))
let items = try fm.contentsOfDirectory(at: volume, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
precondition(items.map(\.lastPathComponent) == [Installation.installerName])
print("Verified a single native installer with a signed app payload.")
precondition(Installation.isInstaller(URL(fileURLWithPath: "/private/var/foo/AppTranslocation/UUID/d/Whisprout.app")))
precondition(!Installation.isInstaller(URL(fileURLWithPath: "/Applications/Whisprout.app")))
let folder = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
try fm.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: folder) }
let app = folder.appendingPathComponent("Whisprout.app")
let target = Installation(source: source, destination: app)
precondition(target.inspect() == .missing)
let fresh = try target.stage(expected: .missing)
try fresh.commit()
fresh.discard()
precondition(target.inspect() == .installed)
// Match only a unique, read-only, single-volume DMG of this exact build.
let part = ["mount-point": volume.path, "dev-entry": "/dev/disk92s1"]
func disk(writable: Bool = false, path: String = "download.dmg", parts: [[String: String]] = [part]) -> [String: Any] {
    ["writeable": writable, "image-path": path, "system-entities": parts]
}
let choices = InstallImage.volumes(in: [disk(), disk(writable: true), disk(path: "test.iso"),
    disk(parts: [part, part]), disk(parts: [["mount-point":"/", "dev-entry":"/dev/disk1"]])])
precondition(choices.count == 1)
precondition(InstallImage.select(choices, installed: app, preferred: nil) == choices.first)
precondition(InstallImage.select(choices + choices, installed: app, preferred: nil) == nil)
precondition(InstallImage.select(choices, installed: app, preferred: folder) == nil)
print("Verified exact build match and refusal to eject ambiguous, writable or unrelated volumes.")

// Optionally exercise a complete update from an older fixture, then roll back.
if let previous = ProcessInfo.processInfo.environment["TEST_PREVIOUS_APP"] {
    let old = URL(fileURLWithPath: previous)
    try fm.removeItem(at: app)
    try fm.copyItem(at: old, to: app)
    checkPrivacyIdentity(previous: old, updated: source)
    let before = target.inspect()
    guard case .update = before else { fatalError("Expected update, got \(before)") }
    precondition(InstallImage.select(choices, installed: app, preferred: nil) == nil)
    let change = try target.stage(expected: before)
    try change.commit()
    precondition(target.inspect() == .installed)
    // A local build cannot overwrite a Developer ID build, even if its version differs.
    // This signature check runs before the same-signer downgrade check.
    let reverse = Installation(source: old, destination: app)
    let localToDeveloperID = ProcessInfo.processInfo.environment["TEST_LOCAL_TO_DEVELOPER_ID"] == "1"
    precondition(reverse.inspect() == (localToDeveloperID ? .conflict : .newer))
    print("Verified reverse install rejection:", reverse.inspect())
    try change.restore()
    precondition(target.inspect() == before)
    change.discard()
    let retry = try target.stage(expected: before)
    try retry.commit()
    retry.discard()
    precondition(target.inspect() == .installed)
    print("Verified update, downgrade prevention, launch-failure rollback and retry.")
}

let file = app.appendingPathComponent("Contents/Resources/engine.py")
let sentinel = Data("changed".utf8)
try sentinel.write(to: file)
precondition(target.inspect() == .conflict)
let collision = try target.stage(expected: .missing)
defer { collision.discard() }
do {
    try collision.commit()
    fatalError("Unexpected overwrite")
} catch {
    let remaining = try Data(contentsOf: file)
    precondition(remaining == sentinel)
}
let link = folder.appendingPathComponent("Alias.app")
try fm.createSymbolicLink(at: link, withDestinationURL: source)
precondition(Installation(source: source, destination: link).inspect() == .conflict)
print("Verified image detection, fresh copy, same-build handoff check, modified copy, overwrite refusal and symlink rejection.")
