import SwiftUI
import AppKit

enum Permission: String {
    case mic = "Microphone", access = "Accessibility", screen = "ScreenCapture"

    var title: String {
        switch self {
        case .mic: return tr("麦克风", "Microphone", traditional: "麥克風")
        case .access: return tr("辅助功能", "Accessibility", traditional: "輔助使用")
        case .screen: return tr("屏幕录制", "Screen Recording", traditional: "螢幕錄製")
        }
    }

    var detail: String {
        switch self {
        case .mic: return tr("听写时录音，在本机识别语音。", "Record speech for on-device dictation.")
        case .access: return tr("监听快捷键，把文字填入光标所在位置。", "Listen for the shortcut and type at your cursor.")
        case .screen:
            return tr("仅智能改写需要此权限。本地小型语言模型会润色听写内容，每次听写会截取当前窗口一次，核对术语拼写。",
                      "Only Smart Rewrite needs this permission. A small local language model edits your text and checks spelling using one screenshot of the active window per dictation.")
        }
    }

    static func required(mic: Bool, access: Bool) -> Permission? {
        !mic ? .mic : (!access ? .access : nil)
    }

    func granted(mic: Bool, access: Bool, screen: Bool) -> Bool {
        switch self {
        case .mic: return mic
        case .access: return access
        case .screen: return screen
        }
    }

    var listInstruction: String {
        switch self {
        case .mic: return tr("在列表中打开声芽。", "Turn on Whisprout in the list.")
        case .access, .screen:
            return tr("列表里有声芽？直接打开开关，无需再拖动。", "If Whisprout is listed, just turn it on. No need to drag it again.")
        }
    }

    var repairInstruction: String {
        switch self {
        case .mic: return tr("如果找不到声芽，请重新打开应用并允许麦克风。", "If Whisprout is missing, reopen it and allow microphone access.")
        case .access, .screen:
            return tr("先关闭声芽的开关，再打开。\n\n仍未生效？选中列表里的声芽，点「−」移除旧条目，再拖入下方图标并打开开关。",
                      "Turn Whisprout off and back on.\n\nStill stuck? Select Whisprout in the list and click − to remove the old entry. Drag in the icon below and turn it on.")
        }
    }
}

// Offer the actual bundle as an NSURL file drag, exactly as Finder does.
final class BundleIcon: NSView, NSDraggingSource {
    static let icon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        .flatMap { NSImage(contentsOf: $0) } ?? NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    static func dragItem() -> NSDraggingItem {
        NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
    }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {
        let item = Self.dragItem()
        item.setDraggingFrame(bounds, contents: Self.icon)
        beginDraggingSession(with: [item], event: event, source: self)
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        [.copy, .generic, .link]
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}

private struct DraggableIcon: NSViewRepresentable {
    func makeNSView(context: Context) -> BundleIcon {
        let view = BundleIcon(frame: .zero)
        view.setAccessibilityElement(true)
        view.setAccessibilityLabel(tr("将声芽拖到权限列表", "Drag Whisprout to the permissions list"))
        return view
    }
    func updateNSView(_ nsView: BundleIcon, context: Context) {}
}

struct GuideContent: View {
    let permission: Permission
    let state: Dictation
    var resize: (CGSize) -> Void = { _ in }
    @State private var help = false
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text(appDisplayName).font(.headline).foregroundStyle(pine)
                Spacer()
                Button(action: state.dismissGuide) { Image(systemName: "xmark.circle.fill").font(.title3) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help(tr("返回", "Back"))
            }
            Text(permission.title).font(.title2.bold())
            if permission == .screen { Text(permission.detail).font(.callout).foregroundStyle(.secondary) }
            Text(help ? permission.repairInstruction : permission.listInstruction)
                .fixedSize(horizontal: false, vertical: true)
            if permission != .mic {
                HStack(spacing: 12) {
                    Image(nsImage: BundleIcon.icon).resizable().frame(width: 68, height: 68)
                        .overlay { DraggableIcon() }
                    Image(systemName: "arrow.right").font(.title2.bold()).foregroundStyle(pine)
                    Text(help ? tr("拖入新版图标", "Drag to add again") :
                           tr("列表里没有？\n拖入此图标", "Not listed?\nDrag this icon in.")).font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity).padding(.vertical, 5)
                    .background(pine.opacity(0.08), in: RoundedRectangle(cornerRadius: 13))
            }
            Text(tr("若系统询问，请选「退出并重新打开」。进度会自动恢复。",
                    "If prompted, choose Quit & Reopen. Setup will resume."))
                .foregroundStyle(.secondary).font(.callout)
            if help && permission != .mic {
                Button(tr("在访达中显示", "Show in Finder", traditional: "在 Finder 中顯示")) {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
            }
            HStack {
                Button(help ? tr("返回", "Back") : (permission == .mic ? tr("找不到声芽？", "Not listed?") :
                    tr("开了仍没反应？", "Already on?"))) { help.toggle() }
                    .buttonStyle(.plain).foregroundStyle(pine)
                Spacer()
                Button(tr("打开设置", "Open Settings")) {
                    switch permission {
                    case .mic: state.requestMic()
                    case .access: state.requestAccess()
                    case .screen: state.requestScreen()
                    }
                }
            }
        }.fixedSize(horizontal: false, vertical: true)
            .padding(18).frame(width: 262).background(Color.white, in: RoundedRectangle(cornerRadius: 20))
            .background(GeometryReader { proxy in
                Color.clear.onChange(of: proxy.size) { _, size in resize(size) }
            }).preferredColorScheme(.light)
    }
}

final class PermissionGuide {
    private var panel: NSPanel?
    func hide() { panel?.orderOut(nil); panel = nil }
    func show(_ permission: Permission, state: Dictation) {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.backgroundColor = .clear
        p.isOpaque = false
        p.isMovableByWindowBackground = true
        p.hidesOnDeactivate = false
        p.hasShadow = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let view = NSHostingView(rootView: GuideContent(permission: permission, state: state) { [weak p] size in
            guard let p else { return }
            var rect = p.frame
            rect.origin.y += rect.height - size.height
            rect.size = size
            p.setFrame(p.constrainFrameRect(rect, to: p.screen), display: true)
        })
        p.contentView = view
        p.setContentSize(view.fittingSize)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            let frame = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: frame.minX + 16, y: frame.midY - p.frame.height / 2))
        }
        p.orderFrontRegardless()
        panel = p
    }
}
