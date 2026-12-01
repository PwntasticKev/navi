import CoreGraphics
import Foundation

public enum FrameHandle: Sendable, CaseIterable {
    case top, bottom, left, right, topLeft, topRight, bottomLeft, bottomRight

    public var movesLeft: Bool { self == .left || self == .topLeft || self == .bottomLeft }
    public var movesRight: Bool { self == .right || self == .topRight || self == .bottomRight }
    public var movesTop: Bool { self == .top || self == .topLeft || self == .topRight }
    public var movesBottom: Bool { self == .bottom || self == .bottomLeft || self == .bottomRight }
}

public enum SelectionGeometry {
    public static func rect(from a: CGPoint, to b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    public static func moved(_ rect: CGRect, by offset: CGVector, within bounds: CGRect) -> CGRect {
        var moved = rect.offsetBy(dx: offset.dx, dy: offset.dy)
        moved.origin.x = min(max(moved.minX, bounds.minX), bounds.maxX - moved.width)
        moved.origin.y = min(max(moved.minY, bounds.minY), bounds.maxY - moved.height)
        return moved
    }

    public static func oppositeCorner(of rect: CGRect, near point: CGPoint, tolerance: CGFloat) -> CGPoint? {
        let corners = [
            (CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)),
            (CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY)),
            (CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.minY)),
            (CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.minY)),
        ]
        return corners.first { hypot($0.0.x - point.x, $0.0.y - point.y) <= tolerance }?.1
    }

    public static func frameHandle(of rect: CGRect, near point: CGPoint, tolerance: CGFloat) -> FrameHandle? {
        let grab = rect.insetBy(dx: -tolerance, dy: -tolerance)
        guard grab.contains(point) else { return nil }
        let left = abs(point.x - rect.minX) <= tolerance
        let right = !left && abs(point.x - rect.maxX) <= tolerance
        let top = abs(point.y - rect.minY) <= tolerance
        let bottom = !top && abs(point.y - rect.maxY) <= tolerance
        switch (left, right, top, bottom) {
        case (true, _, true, _): return .topLeft
        case (true, _, _, true): return .bottomLeft
        case (_, true, true, _): return .topRight
        case (_, true, _, true): return .bottomRight
        case (true, _, _, _): return .left
        case (_, true, _, _): return .right
        case (_, _, true, _): return .top
        case (_, _, _, true): return .bottom
        default: return nil
        }
    }

    public static func resized(
        _ rect: CGRect, handle: FrameHandle, to point: CGPoint, within bounds: CGRect, minSize: CGFloat
    ) -> CGRect {
        var minX = rect.minX, maxX = rect.maxX, minY = rect.minY, maxY = rect.maxY
        if handle.movesLeft { minX = min(max(point.x, bounds.minX), maxX - minSize) }
        if handle.movesRight { maxX = max(min(point.x, bounds.maxX), minX + minSize) }
        if handle.movesTop { minY = min(max(point.y, bounds.minY), maxY - minSize) }
        if handle.movesBottom { maxY = max(min(point.y, bounds.maxY), minY + minSize) }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    public static func tipFrame(size: CGSize, mouse: CGPoint, gap: CGFloat, in screen: CGRect) -> CGRect {
        let x = min(max(mouse.x - size.width / 2, screen.minX), max(screen.minX, screen.maxX - size.width))
        let above = mouse.y + gap
        let y = above + size.height <= screen.maxY ? above : max(screen.minY, mouse.y - gap - size.height)
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }
}
