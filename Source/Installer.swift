import AppKit
import Security
import SwiftUI

struct Installation {
    let source: URL
    let destination: URL
    static let current = Installation(source: Bundle.main.bundleURL,
        destination: URL(fileURLWithPath: "/Applications").appendingPathComponent(Bundle.main.bundleURL.lastPathComponent))

    static let installerName = "Install Whisprout.app"
    static let payloadPath = "Contents/Helpers/Whisprout.app"
    static func isInstaller(_ url: URL) -> Bool {
        if url.path.hasSuffix("/" + payloadPath) || url.pathComponents.contains("AppTranslocation") { return true }
        guard url.path.hasPrefix("/Volumes/") else { return false }
        return (try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) == true
    }

    enum State: Equatable { case missing, installed, update(Data), newer, conflict }

    private struct Build {
        let hash: Data
        let id: String
        let team: String?
        let number: Int
        let adHoc: Bool

        init?(_ url: URL, verify: Bool) {
            var code: SecStaticCode?
            var info: CFDictionary?
            guard url.resolvingSymlinksInPath().path == url.standardizedFileURL.path,
                  SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
                  !verify || SecStaticCodeCheckValidity(code, [], nil) == errSecSuccess,
                  SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
                  let values = info as? [String: Any],
                  let hash = values[kSecCodeInfoUnique as String] as? Data,
                  let id = values[kSecCodeInfoIdentifier as String] as? String,
                  let plist = values[kSecCodeInfoPList as String] as? [String: Any],
                  plist["CFBundleIdentifier"] as? String == id,
                  let raw = plist["CFBundleVersion"] as? String, let number = Int(raw), number > 0,
                  let cms = values[kSecCodeInfoCMS as String] as? Data else { return nil }
            self.hash = hash
            self.id = id
            self.number = number
            team = values[kSecCodeInfoTeamIdentifier as String] as? String
            adHoc = cms.isEmpty
        }
    }

    static func validInstaller(_ url: URL) -> Bool {
        Build(url, verify: true)?.id == "app.whisprout.mac.installer"
    }

    func inspect() -> State {
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: destination.path)) != nil { return .conflict }
        guard FileManager.default.fileExists(atPath: destination.path) else { return .missing }
        guard let incoming = Build(source, verify: false), let current = Build(destination, verify: true),
              incoming.id == current.id else { return .conflict }
        if incoming.hash == current.hash { return .installed }
        // Local test builds can be upgraded. Never replace a signed build with
        // an ad hoc build, another developer's build, or an older revision.
        guard current.adHoc || (current.team != nil && current.team == incoming.team && !incoming.adHoc) else { return .conflict }
        if incoming.number > current.number { return .update(current.hash) }
        return incoming.number < current.number ? .newer : .conflict
    }

    struct Staged {
        let job: Installation
        let file: URL
        let expected: State

        func discard() { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }

        // Stage on the same volume. After the atomic swap, the previous
        // bundle stays at file until the new process finishes launching.
        func commit() throws {
            guard job.inspect() == expected else { throw CocoaError(.fileWriteFileExists) }
            let flags: UInt32 = expected == .missing ? UInt32(RENAME_EXCL) : UInt32(RENAME_SWAP)
            guard renamex_np(file.path, job.destination.path, flags) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }

        func restore() throws {
            guard case .update(let oldHash) = expected,
                  Build(file, verify: true)?.hash == oldHash,
                  job.inspect() == .installed,
                  renamex_np(file.path, job.destination.path, UInt32(RENAME_SWAP)) == 0 else {
                throw CocoaError(.fileWriteUnknown)
            }
        }
    }

    func stage(expected: State) throws -> Staged {
        switch expected {
        case .missing, .update: break
        default: throw CocoaError(.fileWriteFileExists)
        }
        let fm = FileManager.default
        let temp = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask,
                              appropriateFor: destination.deletingLastPathComponent(), create: true)
        let staged = Staged(job: self, file: temp.resolvingSymlinksInPath().appendingPathComponent(destination.lastPathComponent),
                            expected: expected)
        do {
            try fm.copyItem(at: source, to: staged.file)
            guard Installation(source: source, destination: staged.file).inspect() == .installed else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return staged
        } catch {
            staged.discard()
            throw error
        }
    }
}

@MainActor
final class Installer: ObservableObject {
    enum Step: CaseIterable {
        case checking, offer, copying, opening, update, quitting, busy, newer, conflict, manual, openManually, restored, recovery
    }
    @Published private(set) var step = Step.checking
    private let installation: Installation
    private var offered: Installation.State?
    private var recovery: URL?
    static let reopen = Notification.Name("app.whisprout.mac.showInstalledCopy")

    init(installation: Installation = .current) { self.installation = installation }

    var inProgress: Bool { [.copying, .quitting, .opening].contains(step) }

    func makeWindow(delegate: NSWindowDelegate) -> NSWindow {
        let content = NSHostingView(rootView: InstallView(installer: self))
        let panel = NSWindow(contentRect: NSRect(origin: .zero, size: content.fittingSize),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.delegate = delegate
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.contentView = content
        panel.center()
        return panel
    }

    func check() {
        guard !inProgress, recovery == nil else { return }
        step = .checking
        let job = installation
        Task {
            let state = await Task.detached { job.inspect() }.value
            offered = state
            switch state {
            case .installed: await open()
            case .missing: step = .offer
            case .update: step = .update
            case .newer: step = .newer
            case .conflict: step = .conflict
            }
        }
    }

    private var running: [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: Bundle(url: installation.source)?.bundleIdentifier ?? "")
            .filter { $0 != .current && !$0.isTerminated &&
                $0.bundleURL?.standardizedFileURL.path == installation.destination.standardizedFileURL.path }
    }

    func install() {
        guard step == .offer || step == .update, let expected = offered else { return }
        step = .copying
        let job = installation
        Task {
            let staged: Installation.Staged
            do {
                staged = try await Task.detached { try job.stage(expected: expected) }.value
            } catch {
                step = .manual
                return
            }
            if case .update = expected {
                guard await Task.detached(operation: { job.inspect() }).value == expected else {
                    staged.discard()
                    checkAgain()
                    return
                }
                step = .quitting
                let apps = running
                for app in apps { _ = app.terminate() }
                for _ in 0..<80 {
                    if apps.allSatisfy({ $0.isTerminated }) { break }
                    try? await Task.sleep(for: .milliseconds(100))
                }
                guard running.isEmpty else {
                    staged.discard()
                    step = .busy
                    return
                }
            }
            step = .copying
            do {
                try await Task.detached { try staged.commit() }.value
            } catch {
                staged.discard()
                if await Task.detached(operation: { job.inspect() }).value != expected { checkAgain() }
                else { step = .manual }
                return
            }
            await open(staged: staged)
        }
    }

    private func checkAgain() {
        step = .checking
        check()
    }

    private func open(staged: Installation.Staged? = nil) async {
        step = .opening
        let target = installation.destination
        var launched = running.first
        if launched == nil {
            // The fallback installer can run from a translocated copy of the main app.
            let config = NSWorkspace.OpenConfiguration()
            config.createsNewApplicationInstance = true
            let pid: pid_t? = await withCheckedContinuation { continuation in
                NSWorkspace.shared.openApplication(at: target, configuration: config) { app, _ in
                    continuation.resume(returning: app?.processIdentifier)
                }
            }
            launched = pid.flatMap(NSRunningApplication.init(processIdentifier:))
        }
        if let app = launched, app != .current, app.bundleURL?.standardizedFileURL.path == target.standardizedFileURL.path {
            for _ in 0..<120 {
                if app.isTerminated || app.isFinishedLaunching { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            if app.isFinishedLaunching && !app.isTerminated {
                app.activate(options: [])
                DistributedNotificationCenter.default().postNotificationName(Self.reopen,
                    object: String(app.processIdentifier),
                    userInfo: ["volume": Bundle.main.bundleURL.deletingLastPathComponent().path],
                    deliverImmediately: true)
                staged?.discard()
                step = .checking
                NSApp.terminate(nil)
                return
            }
        }
        // Never swap a bundle out from underneath a live process.
        if let staged, case .update = staged.expected {
            guard running.isEmpty else { recovery = staged.file; step = .recovery; return }
            do {
                try await Task.detached { try staged.restore() }.value
                staged.discard()
                step = .restored
            } catch {
                recovery = staged.file
                step = .recovery
            }
        } else {
            staged?.discard()
            step = .openManually
        }
    }

    func reveal() {
        let installed = [Step.openManually, .newer, .conflict, .restored].contains(step)
        let url = recovery ?? (installed ? installation.destination : installation.source)
        NSWorkspace.shared.activateFileViewerSelecting([url])
        NSApp.terminate(nil)
    }
}

struct InstallView: View {
    @ObservedObject var installer: Installer
    private static let icon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        .flatMap { NSImage(contentsOf: $0) } ?? NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    static func title(_ step: Installer.Step) -> String {
        switch step {
        case .checking: return tr("正在检查安装位置…", "Checking Applications…", traditional: "正在檢查安裝位置⋯")
        case .copying: return tr("正在安装声芽…", "Installing Whisprout…")
        case .opening: return tr("正在打开声芽…", "Opening Whisprout…")
        case .offer: return tr("安装声芽", "Install Whisprout", traditional: "安裝聲芽")
        case .update: return tr("更新声芽", "Update Whisprout")
        case .quitting: return tr("正在退出旧版…", "Closing the previous version…")
        case .busy: return tr("请先退出声芽", "Quit Whisprout first")
        case .newer: return tr("已安装更新的版本", "A newer version is installed")
        case .conflict: return tr("无法确认已有应用", "Couldn’t verify the existing app")
        case .restored: return tr("已恢复旧版", "Previous version restored")
        case .recovery: return tr("已保留旧版副本", "Previous copy saved")
        case .manual: return tr("用访达完成安装", "Finish installing in Finder", traditional: "在 Finder 中完成安裝")
        case .openManually: return tr("从应用程序打开", "Open from Applications", traditional: "從「應用程式」打開")
        }
    }
    static func detail(_ step: Installer.Step) -> String {
        switch step {
        case .offer: return tr("将声芽复制到「应用程序」，完成后自动打开。", "Whisprout will open automatically after it’s installed in Applications.", traditional: "將聲芽拷貝到「應用程式」，完成後自動打開。")
        case .update: return tr("更新会关闭声芽并清空本次听写历史。模型和设置都会保留。", "Updating closes Whisprout and clears this session’s history. Your models and settings are saved.")
        case .busy: return tr("旧版仍在运行。请从菜单栏退出声芽后重试。", "Whisprout is still running. Quit it from the menu bar, then try again.")
        case .newer: return tr("请从「应用程序」打开已安装的声芽。", "Open the newer copy from Applications.", traditional: "請從「應用程式」打開已安裝的聲芽。")
        case .conflict: return tr("同名应用未被替换。请先在访达中检查。", "The existing app was left untouched. Check it in Finder before continuing.")
        case .restored: return tr("新版未能启动。你仍可以打开原来的声芽。", "The update couldn’t start. You can still open the previous version.")
        case .recovery: return tr("未能确认新版启动。请在访达中查看保留的旧版。", "Couldn’t confirm the update started. Locate the previous copy in Finder.")
        case .manual: return tr("把声芽拖到「应用程序」，复制完成后从那里打开。", "Drag Whisprout to Applications. When copying finishes, open it from there.", traditional: "將聲芽拖到「應用程式」，拷貝完成後從那裡打開。")
        case .openManually: return tr("双击访达中选中的声芽，即可打开已安装的应用。", "Double-click the selected Whisprout icon in Finder to open the installed app.", traditional: "按兩下 Finder 中選取的聲芽圖像，即可打開已安裝的應用程式。")
        default: return ""
        }
    }
    var body: some View {
        let detail = Self.detail(installer.step)
        VStack(spacing: 12) {
            Image(nsImage: Self.icon).resizable().frame(width: 88, height: 88)
            Text(Self.title(installer.step)).font(.system(size: 21, weight: .bold, design: .rounded))
            if detail.isEmpty {
                ProgressView().controlSize(.small)
            } else {
                Text(detail).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 14) {
                    Button(tr("取消", "Cancel")) { NSApp.terminate(nil) }.keyboardShortcut(.cancelAction)
                    if installer.step == .busy {
                        Button(tr("重试", "Retry")) { installer.check() }.keyboardShortcut(.defaultAction)
                    } else if installer.step == .update {
                        Button(tr("更新并打开", "Update & Open", traditional: "更新並打開")) { installer.install() }
                            .keyboardShortcut(.defaultAction)
                    } else if installer.step == .offer {
                        Button(tr("安装并打开", "Install & Open", traditional: "安裝並打開")) { installer.install() }
                            .keyboardShortcut(.defaultAction)
                    } else {
                        Button(tr("在访达中显示", "Show in Finder", traditional: "在 Finder 中顯示")) { installer.reveal() }
                            .keyboardShortcut(.defaultAction)
                    }
                }.controlSize(.large).padding(.top, 10)
            }
        }.padding(.horizontal, 32).padding(.bottom, 20)
            .frame(width: 420, height: 304)
            .tint(Color(red: 0.025, green: 0.405, blue: 0.33))
    }
}
