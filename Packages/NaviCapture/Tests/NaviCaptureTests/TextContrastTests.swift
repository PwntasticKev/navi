import AppKit
import Testing

@testable import NaviCapture

struct TextContrastTests {
    @Test func whiteOnBlackIsTwentyOne() {
        #expect(abs(TextContrast.ratio(1, 0) - 21) < 0.001)
    }

    @Test func redOnDarkNeedsNoHalo() {
        #expect(TextContrast.tint(text: .red, background: 0.02).opacity == TextContrast.calmOpacity)
    }

    @Test func redOnAMidToneGetsALightHalo() {
        let tint = TextContrast.tint(text: .red, background: 0.1)
        #expect(tint.isLight)
        #expect(tint.opacity > 0.5)
    }

    @Test func redOnWhiteGetsADarkHalo() {
        #expect(!TextContrast.tint(text: .red, background: 1).isLight)
    }

    @Test func whiteTextOnWhiteGetsTheStrongestDarkHalo() {
        let tint = TextContrast.tint(text: RGBA(red: 1, green: 1, blue: 1), background: 1)
        #expect(!tint.isLight)
        #expect(abs(tint.opacity - TextContrast.poorOpacity) < 0.001)
    }

    @Test func readableTextKeepsAFaintHalo() {
        let tint = TextContrast.tint(text: RGBA(red: 0, green: 0, blue: 0), background: 1)
        #expect(tint.isLight)
        #expect(tint.opacity == TextContrast.calmOpacity)
    }

    @Test func tintFollowsTheBackdropAcrossTheText() throws {
        let columns = 16
        let samples = (0..<columns).map { $0 < columns / 2 ? 0.6 : 0.1 }
        let image = try #require(TextContrast.tintImage(text: .red, samples: samples, columns: columns, rows: 1))
        let data = try #require(image.dataProvider?.data as Data?)
        let last = image.bytesPerRow - 4
        let leftShade = Double(data[0]) / Double(data[3])
        let rightShade = Double(data[last]) / Double(data[last + 3])
        #expect(leftShade < 0.3)
        #expect(rightShade > 0.7)
    }

    @Test func thinDetailUnderTheTextCountsInItsCell() {
        var fine = Array(repeating: 0.02, count: 4 * 4)
        fine[5] = 0.25
        fine[6] = 0.25
        let cells = TextContrast.worstPerCell(fine, text: .red, columns: 2, rows: 2, detail: 2)
        #expect(cells.count == 4)
        #expect(cells[0] == 0.25)
        #expect(cells[1] == 0.25)
        #expect(cells[2] == 0.02)
        #expect(cells[3] == 0.02)
        #expect(TextContrast.tint(text: .red, background: cells[0]).opacity > 0.5)
    }

    @Test func worstPerCellNeedsAFullGrid() {
        #expect(TextContrast.worstPerCell([0.1], text: .red, columns: 2, rows: 2, detail: 2).isEmpty)
    }

    @Test func smoothingSpreadsASingleSpot() {
        var values = Array(repeating: 0.0, count: 10)
        values[5] = 1
        let smoothed = TextContrast.smooth(values, columns: 10, rows: 1, passes: 1)
        #expect(smoothed[5] < 1)
        #expect(smoothed[4] > 0)
        #expect(smoothed[0] == 0)
        #expect(abs(smoothed.reduce(0, +) - 1) < 0.25)
    }

    @Test func tintNeedsAFullGrid() {
        #expect(TextContrast.tintImage(text: .red, samples: []) == nil)
        #expect(TextContrast.tintImage(text: .red, samples: [1, 0], columns: 4, rows: 1) == nil)
    }

    @Test func samplesReadTheImageUnderTheRect() throws {
        let context = try #require(CGContext(
            data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 100, y: 0, width: 100, height: 100))
        let image = try #require(context.makeImage())
        let left = TextContrast.samples(of: image, in: CGRect(x: 10, y: 10, width: 60, height: 60))
        let right = TextContrast.samples(of: image, in: CGRect(x: 130, y: 10, width: 60, height: 60))
        #expect(left.count == TextContrast.gridColumns * TextContrast.gridRows)
        #expect(left.allSatisfy { $0 < 0.05 })
        #expect(right.allSatisfy { $0 > 0.9 })
        #expect(TextContrast.samples(of: image, in: CGRect(x: 500, y: 500, width: 10, height: 10)).isEmpty)
    }

}

@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["NAVI_SNAPSHOTS"] != nil))
struct TextHaloDemoTests {
    static let size = CGSize(width: 1600, height: 520)
    static let words = "Ship the feedback button here,\nso we can paste bugs straight in."

    var folder: URL {
        URL(filePath: ProcessInfo.processInfo.environment["NAVI_SNAPSHOTS"]!)
    }

    @Test(arguments: ["light", "dark"])
    func beforeAndAfter(scheme: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let base = try #require(Self.backdrop(dark: scheme == "dark"))
        let colors: [(String, RGBA)] = [("red", .red), ("white", RGBA(red: 1, green: 1, blue: 1))]
        for (name, color) in colors {
            let mark = Self.mark(color: color, at: CGPoint(x: 300, y: 190))
            let after = try #require(AnnotationRenderer().render(base: base, marks: [mark]))
            let before = try #require(Self.plain(base: base, mark: mark))
            try Self.write(before, to: folder.appending(path: "before-\(scheme)-\(name).png"))
            try Self.write(after, to: folder.appending(path: "after-\(scheme)-\(name).png"))
        }
    }

    @Test func movingFrames() throws {
        let frames = folder.appending(path: "frames")
        try FileManager.default.createDirectory(at: frames, withIntermediateDirectories: true)
        let base = try #require(Self.backdrop(dark: false))
        let renderer = AnnotationRenderer()
        let count = 90
        for index in 0..<count {
            let phase = Double(index) / Double(count - 1)
            let ease = 0.5 - cos(phase * .pi * 2) / 2
            let mark = Self.mark(color: .red, at: CGPoint(x: 60 + ease * 640, y: 120 + ease * 170))
            let image = try #require(renderer.render(base: base, marks: [mark]))
            try Self.write(image, to: frames.appending(path: String(format: "frame-%03d.png", index)))
        }
    }

    static func mark(color: RGBA, at point: CGPoint) -> Annotation {
        Annotation(
            kind: .text, start: point, end: point, color: color, lineWidth: 4, text: words, fontSize: 44
        )
    }

    static func plain(base: CGImage, mark: Annotation) -> CGImage? {
        guard let context = canvas() else { return nil }
        AnnotationRenderer.draw(base, in: CGRect(origin: .zero, size: size), context: context)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        TextLayout.draw(mark.text ?? "", at: mark.start, fontSize: mark.fontSize, color: mark.color, wrap: mark.textWidth)
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }

    static func canvas() -> CGContext? {
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        return context
    }

    static func backdrop(dark: Bool) -> CGImage? {
        guard let context = canvas() else { return nil }
        func fill(_ rect: CGRect, _ gray: Double, radius: CGFloat = 0) {
            context.setFillColor(CGColor(gray: gray, alpha: 1))
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.fillPath()
        }
        func color(_ red: Double, _ green: Double, _ blue: Double) -> CGColor {
            CGColor(srgbRed: red, green: green, blue: blue, alpha: 1)
        }
        context.setFillColor(dark ? color(0.09, 0.2, 0.17) : color(0.42, 0.66, 0.58))
        context.fill(CGRect(x: 0, y: 0, width: 620, height: size.height))
        fill(CGRect(x: 620, y: 0, width: size.width - 620, height: size.height), dark ? 0.08 : 0.97)
        fill(CGRect(x: 40, y: 300, width: 520, height: 90), dark ? 0.28 : 0.98, radius: 18)
        fill(CGRect(x: 700, y: 250, width: 840, height: 200), dark ? 0.14 : 0.9, radius: 22)
        context.setFillColor(color(0.27, 0.52, 0.95))
        context.fillEllipse(in: CGRect(x: 62, y: 318, width: 54, height: 54))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        let label: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 30, weight: .medium),
            .foregroundColor: NSColor(white: dark ? 0.95 : 0.1, alpha: 1),
        ]
        let hint: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 28),
            .foregroundColor: NSColor(white: dark ? 0.6 : 0.45, alpha: 1),
        ]
        ("Alex Rivera" as NSString).draw(at: CGPoint(x: 136, y: 326), withAttributes: label)
        ("Message the team" as NSString).draw(at: CGPoint(x: 740, y: 280), withAttributes: hint)
        ("Enter to send, Shift+Enter for a new line" as NSString).draw(at: CGPoint(x: 900, y: 390), withAttributes: hint)
        ("Server online, saved locally" as NSString).draw(at: CGPoint(x: 60, y: 430), withAttributes: hint)
        NSGraphicsContext.restoreGraphicsState()
        for index in 0..<3 {
            fill(CGRect(x: 740 + CGFloat(index) * 52, y: 386, width: 34, height: 34), 0.55, radius: 8)
        }
        return context.makeImage()
    }

    static func write(_ image: CGImage, to url: URL) throws {
        let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try png.write(to: url)
    }
}
