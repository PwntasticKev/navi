import AppKit
import SwiftUI

public enum BarStyle {
    public static let height: CGFloat = 52
    public static let cornerRadius: CGFloat = 14
    public static let itemSize = CGSize(width: 66, height: 42)
    public static let actionHeight: CGFloat = 30
    public static let dividerHeight: CGFloat = 26
}

public struct BarItemLabel: View {
    let title: String
    let symbol: String
    let isOn: Bool

    public init(_ title: String, symbol: String, isOn: Bool) {
        self.title = title
        self.symbol = symbol
        self.isOn = isOn
    }

    public var body: some View {
        VStack(spacing: 2) {
            Image(systemName: symbol).font(.system(size: 15))
            Text(title).font(.system(size: 10))
        }
        .frame(width: BarStyle.itemSize.width, height: BarStyle.itemSize.height)
        .foregroundStyle(isOn ? Color.white : Color.primary)
        .background(RoundedRectangle(cornerRadius: 8).fill(isOn ? Color.accentColor : .clear))
        .contentShape(Rectangle())
    }
}

public struct BarItem: View {
    let title: String
    let symbol: String
    let tip: String
    let isOn: Bool
    let action: () -> Void

    public init(_ title: String, symbol: String, tip: String, isOn: Bool, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.tip = tip
        self.isOn = isOn
        self.action = action
    }

    public var body: some View {
        Button(action: action) { BarItemLabel(title, symbol: symbol, isOn: isOn) }
            .buttonStyle(.plain)
            .hoverTip(tip)
    }
}

public struct BarActionButton: View {
    let title: String
    let symbol: String
    let color: Color
    let tip: String
    let action: () -> Void

    public init(_ title: String, symbol: String, color: Color, tip: String, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.color = color
        self.tip = tip
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: BarStyle.actionHeight)
                .background(Capsule().fill(color))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .hoverTip(tip)
    }
}

public struct BarCancelButton: View {
    let tip: String
    let action: () -> Void

    public init(tip: String = "Cancel (Esc)", action: @escaping () -> Void) {
        self.tip = tip
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill").font(.system(size: 16)).foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .hoverTip(tip)
    }
}

public struct BarDivider: View {
    public init() {}

    public var body: some View {
        Divider().frame(height: BarStyle.dividerHeight)
    }
}

public extension View {
    func barChrome() -> some View {
        padding(.horizontal, 12)
            .frame(height: BarStyle.height)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: BarStyle.cornerRadius, style: .continuous))
            .environment(\.colorScheme, .dark)
    }
}

public final class BarHostingView<Content: View>: NSHostingView<Content> {
    override public func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override public func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self && area.userInfo?["barCursor"] != nil {
            removeTrackingArea(area)
        }
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: ["barCursor": true]
        ))
    }

    override public func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        NSCursor.arrow.set()
    }

    override public func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        NSCursor.arrow.set()
    }

    override public func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        HoverTip.hide()
    }
}
