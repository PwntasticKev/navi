import CoreGraphics
import Foundation

struct HaloTint: Equatable, Sendable {
    var isLight: Bool
    var opacity: Double

    var gray: Double { isLight ? 1 : 0.08 }
}

enum TextContrast {
    static let readableRatio = 3.0
    static let poorRatio = 1.4
    static let haloWidth = 0.04
    static let featherWidth = 0.14
    static let smoothingPasses = 3
    static let calmOpacity = 0.0
    static let poorOpacity = 0.75
    static let gridColumns = 24
    static let gridRows = 4
    static let detail = 6
    static let worstShare = 0.15

    static func luminance(red: Double, green: Double, blue: Double) -> Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    static func luminance(of color: RGBA) -> Double {
        luminance(red: color.red, green: color.green, blue: color.blue)
    }

    static func ratio(_ first: Double, _ second: Double) -> Double {
        (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    static func tint(text: RGBA, background: Double) -> HaloTint {
        let textLuminance = luminance(of: text)
        let lightScore = min(ratio(textLuminance, 1), ratio(1, background))
        let darkScore = min(ratio(textLuminance, 0), ratio(0, background))
        let need = (readableRatio - ratio(textLuminance, background)) / (readableRatio - poorRatio)
        let strength = min(max(need, 0), 1)
        return HaloTint(isLight: lightScore >= darkScore, opacity: calmOpacity + (poorOpacity - calmOpacity) * strength)
    }

    static func tintImage(text: RGBA, samples: [Double], columns: Int = gridColumns, rows: Int = gridRows) -> CGImage? {
        guard !samples.isEmpty, samples.count == columns * rows else { return nil }
        let tints = samples.map { tint(text: text, background: $0) }
        var shade = smooth(tints.map { $0.gray * $0.opacity }, columns: columns, rows: rows)
        var alpha = smooth(tints.map(\.opacity), columns: columns, rows: rows)
        shade = zip(shade, alpha).map { min($0, $1) }
        alpha = alpha.map { min(max($0, 0), 1) }
        var pixels = [UInt8](repeating: 0, count: samples.count * 4)
        for index in samples.indices {
            let value = UInt8((shade[index] * 255).rounded())
            pixels[index * 4] = value
            pixels[index * 4 + 1] = value
            pixels[index * 4 + 2] = value
            pixels[index * 4 + 3] = UInt8((alpha[index] * 255).rounded())
        }
        return pixels.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: columns * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )?.makeImage()
        }
    }

    static func smooth(_ values: [Double], columns: Int, rows: Int, passes: Int = smoothingPasses) -> [Double] {
        guard values.count == columns * rows else { return values }
        return (0..<passes).reduce(values) { current, _ in
            (0..<rows).flatMap { row in
                (0..<columns).map { column in
                    let neighbors = (-1...1).flatMap { dy in
                        (-2...2).compactMap { dx -> Double? in
                            let x = column + dx, y = row + dy
                            guard x >= 0, x < columns, y >= 0, y < rows else { return nil }
                            return current[y * columns + x]
                        }
                    }
                    return neighbors.reduce(0, +) / Double(neighbors.count)
                }
            }
        }
    }

    static func backdrop(of image: CGImage, in rect: CGRect, text: RGBA) -> [Double] {
        let fine = samples(of: image, in: rect, columns: gridColumns * detail, rows: gridRows * detail)
        return worstPerCell(fine, text: text, columns: gridColumns, rows: gridRows, detail: detail)
    }

    static func worstPerCell(_ fine: [Double], text: RGBA, columns: Int, rows: Int, detail: Int) -> [Double] {
        let fineColumns = columns * detail
        guard fine.count == fineColumns * rows * detail else { return [] }
        let textLuminance = luminance(of: text)
        return (0..<rows).flatMap { row in
            (0..<columns).map { column in
                let cell = (0..<detail).flatMap { y in
                    (0..<detail).map { x in fine[(row * detail + y) * fineColumns + column * detail + x] }
                }
                let ranked = cell.sorted { ratio(textLuminance, $0) < ratio(textLuminance, $1) }
                return ranked[Int(Double(ranked.count - 1) * worstShare)]
            }
        }
    }

    static func samples(of image: CGImage, in rect: CGRect, columns: Int = gridColumns, rows: Int = gridRows) -> [Double] {
        let area = rect.integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard !area.isNull, area.width >= 1, area.height >= 1, let crop = image.cropping(to: area) else { return [] }
        var pixels = [UInt8](repeating: 0, count: columns * rows * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: columns * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(crop, in: CGRect(x: 0, y: 0, width: columns, height: rows))
            return true
        }
        guard drawn else { return [] }
        return stride(from: 0, to: pixels.count, by: 4).map { index in
            luminance(
                red: Double(pixels[index]) / 255,
                green: Double(pixels[index + 1]) / 255,
                blue: Double(pixels[index + 2]) / 255
            )
        }
    }
}
