import CoreGraphics
import Foundation

public struct FrameReveal: Equatable, Sendable {
    public static let duration: TimeInterval = 0.18

    public private(set) var from: CGFloat
    public private(set) var target: CGFloat
    public private(set) var start: TimeInterval

    public init(value: CGFloat = 0) {
        from = value
        target = value
        start = 0
    }

    public func value(at time: TimeInterval) -> CGFloat {
        let progress = min(max((time - start) / Self.duration, 0), 1)
        let eased = 1 - pow(1 - progress, 3)
        return from + (target - from) * eased
    }

    public func isMoving(at time: TimeInterval) -> Bool {
        time - start < Self.duration && from != target
    }

    public mutating func aim(at newTarget: CGFloat, time: TimeInterval, animated: Bool) -> Bool {
        guard newTarget != target else { return false }
        from = animated ? value(at: time) : newTarget
        target = newTarget
        start = time
        return true
    }
}
