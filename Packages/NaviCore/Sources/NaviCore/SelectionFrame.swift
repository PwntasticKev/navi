import AppKit

@MainActor
public enum SelectionFrame {
    public static let gap: CGFloat = 4
    public static let grab: CGFloat = 10
    public static let grabInside: CGFloat = 4
    public static let revealDistance: CGFloat = 24
    public static let tabHeight: CGFloat = 20
    public static let tabGap: CGFloat = grab + 4
    public static let tabZoneWidth: CGFloat = 130
    public static let paintMargin: CGFloat = tabGap + tabHeight + 4
    private static let tickHalf: CGFloat = 7
    private static let tickMinEdge: CGFloat = 60
    private static let bracketRadius: CGFloat = 4
    private static let moveSymbol = "arrow.up.and.down.and.arrow.left.and.right"

    public static func resizeHandle(of frame: CGRect, at point: CGPoint) -> FrameHandle? {
        let outer = frame.insetBy(dx: -grab, dy: -grab)
        let inner = frame.insetBy(dx: grabInside, dy: grabInside)
        guard outer.contains(point), !inner.contains(point) else { return nil }
        return SelectionGeometry.frameHandle(of: frame, near: point, tolerance: grab)
    }

    public static func tabZone(of frame: CGRect, in bounds: CGRect) -> CGRect {
        let above = frame.maxY + tabGap
        let y = above + tabHeight <= bounds.maxY ? above : frame.maxY - grabInside - 6 - tabHeight
        return CGRect(x: frame.midX - tabZoneWidth / 2, y: y, width: tabZoneWidth, height: tabHeight)
    }

    public static func isNear(_ point: CGPoint, frame: CGRect, in bounds: CGRect) -> Bool {
        let nearLine = frame.insetBy(dx: -revealDistance, dy: -revealDistance).contains(point)
            && !frame.insetBy(dx: revealDistance, dy: revealDistance).contains(point)
        return nearLine || tabZone(of: frame, in: bounds).insetBy(dx: -4, dy: -4).contains(point)
    }

    public static func cursor(for handle: FrameHandle) -> NSCursor {
        let position: NSCursor.FrameResizePosition = switch handle {
        case .top: .bottom
        case .bottom: .top
        case .left: .left
        case .right: .right
        case .topLeft: .bottomLeft
        case .topRight: .bottomRight
        case .bottomLeft: .topLeft
        case .bottomRight: .topRight
        }
        return NSCursor.frameResize(position: position, directions: .all)
    }

    public static func draw(_ frame: CGRect, label: String, reveal: CGFloat, in bounds: CGRect, context: CGContext) {
        drawBorder(frame, in: context)
        context.saveGState()
        context.setShadow(offset: .zero, blur: 2, color: NSColor.black.withAlphaComponent(0.45).cgColor)
        context.setLineWidth(2)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let outer = frame.insetBy(dx: -gap, dy: -gap)
        context.setStrokeColor(NSColor.white.withAlphaComponent(0.7 + 0.3 * reveal).cgColor)
        addBrackets(outer, length: 10 + 5 * reveal, to: context)
        context.strokePath()
        if reveal > 0 {
            context.setStrokeColor(NSColor.white.withAlphaComponent(0.9 * reveal).cgColor)
            addTicks(outer, inner: frame, to: context)
            context.strokePath()
        }
        context.restoreGState()
        if reveal > 0 { drawTab(label, zone: tabZone(of: frame, in: bounds), alpha: reveal, context: context) }
    }

    public static func drawBorder(_ frame: CGRect, in context: CGContext) {
        context.saveGState()
        context.setStrokeColor(NSColor.white.withAlphaComponent(0.5).cgColor)
        context.setLineWidth(1)
        context.stroke(frame.insetBy(dx: -0.5, dy: -0.5))
        context.restoreGState()
    }

    private static func addBrackets(_ rect: CGRect, length: CGFloat, to context: CGContext) {
        let corners: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: rect.minX, y: rect.minY), 1, 1),
            (CGPoint(x: rect.maxX, y: rect.minY), -1, 1),
            (CGPoint(x: rect.minX, y: rect.maxY), 1, -1),
            (CGPoint(x: rect.maxX, y: rect.maxY), -1, -1),
        ]
        for (corner, sx, sy) in corners {
            context.move(to: CGPoint(x: corner.x, y: corner.y + sy * length))
            context.addArc(tangent1End: corner, tangent2End: CGPoint(x: corner.x + sx * length, y: corner.y), radius: bracketRadius)
            context.addLine(to: CGPoint(x: corner.x + sx * length, y: corner.y))
        }
    }

    private static func addTicks(_ rect: CGRect, inner: CGRect, to context: CGContext) {
        if inner.width >= tickMinEdge {
            for y in [rect.minY, rect.maxY] {
                context.move(to: CGPoint(x: inner.midX - tickHalf, y: y))
                context.addLine(to: CGPoint(x: inner.midX + tickHalf, y: y))
            }
        }
        if inner.height >= tickMinEdge {
            for x in [rect.minX, rect.maxX] {
                context.move(to: CGPoint(x: x, y: inner.midY - tickHalf))
                context.addLine(to: CGPoint(x: x, y: inner.midY + tickHalf))
            }
        }
    }

    private static let tabAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
        .foregroundColor: NSColor.white,
    ]

    private static let tabIcon: NSImage? = {
        let config = NSImage.SymbolConfiguration(pointSize: 9, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        return NSImage(systemSymbolName: moveSymbol, accessibilityDescription: "Move")?.withSymbolConfiguration(config)
    }()

    private static func drawTab(_ label: String, zone: CGRect, alpha: CGFloat, context: CGContext) {
        let text = label as NSString
        let textSize = text.size(withAttributes: tabAttributes)
        let iconSize = tabIcon?.size ?? .zero
        let width = 7 + iconSize.width + 4 + textSize.width + 7
        let tab = CGRect(x: zone.midX - width / 2, y: zone.minY, width: width, height: tabHeight)
        context.saveGState()
        context.setAlpha(alpha)
        let capsule = NSBezierPath(roundedRect: tab, xRadius: tabHeight / 2, yRadius: tabHeight / 2)
        NSColor.black.withAlphaComponent(0.65).setFill()
        capsule.fill()
        NSColor.white.withAlphaComponent(0.35).setStroke()
        capsule.lineWidth = 0.5
        capsule.stroke()
        if let tabIcon {
            tabIcon.draw(in: CGRect(x: tab.minX + 7, y: tab.midY - iconSize.height / 2, width: iconSize.width, height: iconSize.height))
        }
        text.draw(
            at: CGPoint(x: tab.minX + 7 + iconSize.width + 4, y: tab.midY - textSize.height / 2), withAttributes: tabAttributes
        )
        context.restoreGState()
    }
}
