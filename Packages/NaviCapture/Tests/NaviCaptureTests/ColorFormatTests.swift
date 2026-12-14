import Foundation
import Testing

@testable import NaviCapture

@Suite struct ColorFormatTests {
    private let coral = PixelColor(red: 255, green: 87, blue: 51)
    private let red = PixelColor(red: 255, green: 0, blue: 0)
    private let white = PixelColor(red: 255, green: 255, blue: 255)
    private let black = PixelColor(red: 0, green: 0, blue: 0)

    @Test func standardIsHexWithHash() {
        #expect(ColorFormat.standard == .hex)
        #expect(ColorFormat.hex.string(for: coral) == "#FF5733")
    }

    @Test func plainHexDropsTheHash() {
        #expect(ColorFormat.hexPlain.string(for: coral) == "FF5733")
    }

    @Test func rgbListsTheChannels() {
        #expect(ColorFormat.rgb.string(for: coral) == "rgb(255, 87, 51)")
    }

    @Test func hslMatchesCSS() {
        #expect(ColorFormat.hsl.string(for: red) == "hsl(0, 100%, 50%)")
        #expect(ColorFormat.hsl.string(for: coral) == "hsl(11, 100%, 60%)")
        #expect(ColorFormat.hsl.string(for: PixelColor(red: 0, green: 128, blue: 255)) == "hsl(210, 100%, 50%)")
        #expect(ColorFormat.hsl.string(for: PixelColor(red: 255, green: 0, blue: 128)) == "hsl(330, 100%, 50%)")
        #expect(ColorFormat.hsl.string(for: white) == "hsl(0, 0%, 100%)")
        #expect(ColorFormat.hsl.string(for: black) == "hsl(0, 0%, 0%)")
    }

    @Test func oklchMatchesTheReference() {
        #expect(ColorFormat.oklch.string(for: red) == "oklch(62.8% 0.258 29.2)")
        #expect(ColorFormat.oklch.string(for: PixelColor(red: 0, green: 0, blue: 255)) == "oklch(45.2% 0.313 264.1)")
        #expect(ColorFormat.oklch.string(for: white) == "oklch(100% 0 0)")
        #expect(ColorFormat.oklch.string(for: black) == "oklch(0% 0 0)")
    }

    @Test func everyFormatHasATitleAndRoundTripsItsID() {
        for format in ColorFormat.allCases {
            #expect(!format.title.isEmpty)
            #expect(ColorFormat(rawValue: format.rawValue) == format)
        }
    }
}
