import AppKit
import NaviCore
import SwiftUI

final class ModeBarPanel: NSPanel {
    private let model: ModeBarModel

    @MainActor
    init(session: SelectionSession, screen: NSScreen) {
        model = ModeBarModel(session: session)
        let size = CGSize(width: 760, height: 52)
        let frame = CGRect(x: screen.frame.midX - size.width / 2, y: screen.frame.minY + 90, width: size.width, height: size.height)
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        contentView = BarHostingView(rootView: ModeBarView(model: model))
    }

    override var canBecomeKey: Bool { false }

    @MainActor
    func refresh() { model.version += 1 }
}

@MainActor
@Observable
final class ModeBarModel {
    weak var session: SelectionSession?
    var version = 0

    init(session: SelectionSession) { self.session = session }
}

private struct ModeBarView: View {
    let model: ModeBarModel

    var body: some View {
        let _ = model.version
        let session = model.session
        HStack(spacing: 4) {
            item("Area", "rectangle.dashed", tip: "Capture an area (⇧⌘4)", on: session?.purpose == .screenshot && session?.mode == .area) {
                session?.purpose = .screenshot
                session?.setMode(.area)
            }
            item("Window", "macwindow", tip: "Capture a window (Space)", on: session?.purpose == .screenshot && session?.mode == .window) {
                session?.purpose = .screenshot
                session?.setMode(.window)
            }
            item("Fullscreen", "rectangle.inset.filled", tip: "Capture the whole screen (⇧⌘3)", on: false) {
                if let screen = NSScreen.underMouse { session?.finish(.fullscreen(screen)) }
            }
            BarDivider()
            item("Scrolling", "arrow.up.and.down.text.horizontal", tip: "Capture a long page as it scrolls (⌥⇧⌘4)", on: session?.purpose == .scroll) { session?.purpose = .scroll }
            item("Text", "text.viewfinder", tip: "Copy the text in an area (⌥⇧⌘T)", on: session?.purpose == .text) { session?.purpose = .text }
            item("Color", "eyedropper", tip: "Copy the color under the pointer (⌥⇧⌘C)", on: session?.purpose == .color) {
                session?.purpose = .color
                session?.setMode(.area)
            }
            if session?.canRecord == true {
                item("Record", "record.circle", tip: "Record the screen (⌥⇧⌘5)", on: session?.purpose == .record) { session?.purpose = .record }
            }
            BarDivider()
            if session?.hasHeldSelection == true, let purpose = session?.purpose, purpose != .record {
                confirmButton(purpose) { session?.confirmHeldSelection() }
            }
            Menu {
                ForEach([0, 3, 5, 10], id: \.self) { seconds in
                    Button(seconds == 0 ? "No Timer" : "\(seconds) Seconds") {
                        session?.timer = seconds
                        model.version += 1
                    }
                }
            } label: {
                Label(session?.timer ?? 0 == 0 ? "Timer" : "\(session?.timer ?? 0)s", systemImage: "timer")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .hoverTip("Self-timer")
            BarCancelButton { session?.finish(.cancelled) }
        }
        .barChrome()
    }

    private func confirmButton(_ purpose: SelectionSession.Purpose, action: @escaping () -> Void) -> some View {
        let (title, symbol, color): (String, String, Color) = switch purpose {
        case .screenshot: ("Capture", "camera.fill", .accentColor)
        case .record: ("Record", "record.circle.fill", .red)
        case .text: ("Copy Text", "doc.on.doc.fill", .accentColor)
        case .scroll: ("Start Scrolling", "arrow.up.and.down", .accentColor)
        case .color: ("Copy Color", "eyedropper", .accentColor)
        }
        return BarActionButton(title, symbol: symbol, color: color, tip: "\(title) (Return)", action: action)
    }

    private func item(_ title: String, _ symbol: String, tip: String, on: Bool, action: @escaping () -> Void) -> some View {
        BarItem(title, symbol: symbol, tip: tip, isOn: on, action: action)
    }
}
