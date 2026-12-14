import Foundation

public enum ColorFormat: String, CaseIterable, Sendable {
    case hex
    case hexPlain
    case rgb
    case hsl
    case oklch

    public static let standard = ColorFormat.hex

    public var title: String {
        switch self {
        case .hex: "Hex (#FF5733)"
        case .hexPlain: "Hex (FF5733)"
        case .rgb: "RGB"
        case .hsl: "HSL"
        case .oklch: "OKLCH"
        }
    }

    func string(for color: PixelColor) -> String {
        switch self {
        case .hex: color.hex
        case .hexPlain: String(color.hex.dropFirst())
        case .rgb: "rgb(\(color.red), \(color.green), \(color.blue))"
        case .hsl: Self.hsl(color)
        case .oklch: Self.oklch(color)
        }
    }

    private static func hsl(_ color: PixelColor) -> String {
        let r = Double(color.red) / 255
        let g = Double(color.green) / 255
        let b = Double(color.blue) / 255
        let high = max(r, g, b)
        let low = min(r, g, b)
        let delta = high - low
        let lightness = (high + low) / 2
        guard delta > 0 else { return "hsl(0, 0%, \(percent(lightness)))" }
        let saturation = delta / (1 - abs(2 * lightness - 1))
        let sector: Double = switch high {
        case r: (g - b) / delta + (g < b ? 6 : 0)
        case g: (b - r) / delta + 2
        default: (r - g) / delta + 4
        }
        let hue = Int((sector * 60).rounded()) % 360
        return "hsl(\(hue), \(percent(saturation)), \(percent(lightness)))"
    }

    private static func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    private static func oklch(_ color: PixelColor) -> String {
        let r = linear(color.red)
        let g = linear(color.green)
        let b = linear(color.blue)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let bAxis = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        let chroma = (a * a + bAxis * bAxis).squareRoot()
        let achromatic = chroma < 0.0005
        let degrees = atan2(bAxis, a) * 180 / .pi
        let hue = achromatic ? 0 : (degrees < 0 ? degrees + 360 : degrees)
        let lightnessText = trimmed(lightness * 100, places: 1)
        let chromaText = achromatic ? "0" : trimmed(chroma, places: 3)
        return "oklch(\(lightnessText)% \(chromaText) \(trimmed(hue, places: 1)))"
    }

    private static func linear(_ channel: UInt8) -> Double {
        let value = Double(channel) / 255
        return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    private static func trimmed(_ value: Double, places: Int) -> String {
        let text = String(format: "%.\(places)f", value)
        guard text.contains(".") else { return text }
        let stripped = text.replacingOccurrences(of: "0+$", with: "", options: .regularExpression)
        return stripped.hasSuffix(".") ? String(stripped.dropLast()) : stripped
    }
}
