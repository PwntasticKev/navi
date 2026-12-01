import CoreGraphics
import Testing
@testable import NaviCore

@Suite("SelectionGeometry")
struct SelectionGeometryTests {
    @Test func rectIsPositive() {
        #expect(SelectionGeometry.rect(from: CGPoint(x: 30, y: 5), to: CGPoint(x: 10, y: 25)) == CGRect(x: 10, y: 5, width: 20, height: 20))
    }

    @Test func moveStaysInside() {
        let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
        let rect = CGRect(x: 10, y: 10, width: 30, height: 20)
        #expect(SelectionGeometry.moved(rect, by: CGVector(dx: 500, dy: -50), within: bounds) == CGRect(x: 70, y: 0, width: 30, height: 20))
    }

    @Test func handleNearThePoint() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        #expect(SelectionGeometry.frameHandle(of: rect, near: CGPoint(x: 96, y: 150), tolerance: 10) == .left)
        #expect(SelectionGeometry.frameHandle(of: rect, near: CGPoint(x: 305, y: 205), tolerance: 10) == .bottomRight)
        #expect(SelectionGeometry.frameHandle(of: rect, near: CGPoint(x: 200, y: 150), tolerance: 10) == nil)
    }

    @Test func resizeMovesOnlyTheGrabbedEdgesAndKeepsAMinimum() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        let bounds = CGRect(x: 0, y: 0, width: 500, height: 500)
        let wider = SelectionGeometry.resized(rect, handle: .right, to: CGPoint(x: 600, y: 0), within: bounds, minSize: 8)
        #expect(wider == CGRect(x: 100, y: 100, width: 400, height: 100))
        let squashed = SelectionGeometry.resized(rect, handle: .topLeft, to: CGPoint(x: 400, y: 400), within: bounds, minSize: 8)
        #expect(squashed == CGRect(x: 292, y: 192, width: 8, height: 8))
    }

    @Test func revealEasesAndSettles() {
        var reveal = FrameReveal()
        let started = reveal.aim(at: 1, time: 10, animated: true)
        let repeated = reveal.aim(at: 1, time: 10.05, animated: true)
        #expect(started)
        #expect(!repeated)
        #expect(reveal.value(at: 10) == 0)
        #expect(reveal.value(at: 10.09) > 0.5)
        #expect(reveal.value(at: 11) == 1)
        #expect(reveal.isMoving(at: 10.1))
        #expect(!reveal.isMoving(at: 10.2))
    }

    @Test func revealWithoutMotionJumps() {
        var reveal = FrameReveal()
        _ = reveal.aim(at: 1, time: 5, animated: false)
        #expect(reveal.value(at: 5) == 1)
    }
}
