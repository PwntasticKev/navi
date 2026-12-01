import AppKit
import SwiftUI
import Testing

@testable import NaviRecording

@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["NAVI_SNAPSHOTS"] != nil))
struct RecordOverlaySnapshotTests {
    private let size = CGSize(width: 1440, height: 900)

    @Test func atRest() throws {
        let (container, overlay, _) = try scene(area: CGRect(x: 360, y: 180, width: 720, height: 420))
        _ = overlay
        try save(container, "record-rest")
    }

    @Test func hovering() throws {
        let (container, overlay, _) = try scene(area: CGRect(x: 360, y: 180, width: 720, height: 420))
        overlay.showRevealed()
        try save(container, "record-hover")
    }

    @Test func resizingAnEdge() throws {
        let (container, overlay, bar) = try scene(area: CGRect(x: 360, y: 180, width: 720, height: 420))
        bar.isHidden = true
        overlay.mouseDown(with: try event(.leftMouseDown, at: CGPoint(x: 1082, y: 500)))
        overlay.mouseDragged(with: try event(.leftMouseDragged, at: CGPoint(x: 1240, y: 500)))
        overlay.showRevealed()
        try save(container, "record-resize-edge")
    }

    @Test func resizing() throws {
        let (container, overlay, bar) = try scene(area: CGRect(x: 360, y: 180, width: 720, height: 420))
        bar.isHidden = true
        overlay.mouseDown(with: try event(.leftMouseDown, at: CGPoint(x: 1080, y: 300)))
        overlay.mouseDragged(with: try event(.leftMouseDragged, at: CGPoint(x: 1180, y: 240)))
        overlay.showRevealed()
        try save(container, "record-resizing")
    }

    @Test func newDrag() throws {
        let (container, overlay, bar) = try scene(area: CGRect(x: 360, y: 180, width: 720, height: 420))
        bar.isHidden = true
        overlay.mouseDown(with: try event(.leftMouseDown, at: CGPoint(x: 120, y: 820)))
        overlay.mouseDragged(with: try event(.leftMouseDragged, at: CGPoint(x: 520, y: 560)))
        overlay.showRevealed()
        try save(container, "record-new-drag")
    }

    private func scene(area: CGRect) throws -> (NSView, RegionOverlayView, NSView) {
        let screen = try #require(NSScreen.screens.first)
        let id = try #require(screen.recordingDisplayID)
        let local = CGRect(
            x: area.minX * screen.frame.width / size.width, y: area.minY * screen.frame.height / size.height,
            width: area.width * screen.frame.width / size.width, height: area.height * screen.frame.height / size.height
        )
        let model = try #require(RecordBarModel(region: .area(id, local), options: RecordingOptions()))
        let container = NSView(frame: CGRect(origin: .zero, size: size))
        container.wantsLayer = true
        let backdrop = NSImageView(frame: container.bounds)
        backdrop.imageScaling = .scaleAxesIndependently
        if let path = ProcessInfo.processInfo.environment["NAVI_BACKDROP"] { backdrop.image = NSImage(contentsOfFile: path) }
        container.addSubview(backdrop)
        let overlay = RegionOverlayView(frame: container.bounds)
        let viewRect = CGRect(x: area.minX, y: size.height - area.maxY, width: area.width, height: area.height)
        overlay.shape = RegionOverlayView.Shape(rect: viewRect, isWindow: false)
        let stretch = CGSize(width: screen.frame.width / size.width, height: screen.frame.height / size.height)
        overlay.pixelLabel = { rect in
            let points = CGSize(width: rect.width * stretch.width, height: rect.height * stretch.height)
            return RecordingMath.pixelSizeLabel(points: points, scale: model.scale)
        }
        container.addSubview(overlay)
        let bar = NSHostingView(rootView: RecordBarView(model: model))
        let barSize = bar.fittingSize
        bar.frame = RecordingMath.barFrame(barSize: barSize, screen: container.bounds)
        container.addSubview(bar)
        return (container, overlay, bar)
    }

    private func event(_ type: NSEvent.EventType, at point: CGPoint) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }

    private func save(_ view: NSView, _ name: String) throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["NAVI_SNAPSHOTS"]!)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        view.layoutSubtreeIfNeeded()
        let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let png = try #require(rep.representation(using: .png, properties: [:]))
        try png.write(to: folder.appending(path: "\(name).png"))
    }
}
