import Foundation
import Testing

@testable import NaviCapture

@Suite struct PickSoundTests {
    private static let audible = PickSound.allCases.filter { $0 != .off }

    @Test func standardIsSlurp() {
        #expect(PickSound.standard == .slurp)
    }

    @Test func offIsSilent() {
        #expect(PickSound.off.samples.isEmpty)
        #expect(PickSound.off.wavData == nil)
    }

    @Test(arguments: audible)
    func eachSoundIsShortAndUnderThePeak(_ sound: PickSound) {
        let samples = sound.samples
        let seconds = Double(samples.count) / PickSound.sampleRate
        #expect(seconds > 0.1 && seconds < 0.5)
        let loudest = samples.map { abs(Double($0)) }.max() ?? 0
        #expect(loudest <= PickSound.peak + 0.0001)
        #expect(loudest > PickSound.peak * 0.8)
    }

    @Test(arguments: audible)
    func eachSoundFadesInAndOut(_ sound: PickSound) {
        let samples = sound.samples
        #expect(abs(samples.first ?? 1) < 0.001)
        #expect(abs(samples.last ?? 1) < 0.001)
    }

    @Test func soundsAreRepeatableAndDistinct() {
        #expect(PickSound.slurp.samples == PickSound.slurp.samples)
        let all = Self.audible.map(\.samples)
        for (index, samples) in all.enumerated() {
            for other in all[(index + 1)...] { #expect(samples != other) }
        }
    }

    @Test func wavHeaderDescribesMono16BitPCM() throws {
        let data = try #require(PickSound.drip.wavData)
        #expect(String(decoding: data.prefix(4), as: UTF8.self) == "RIFF")
        #expect(String(decoding: data[8..<16], as: UTF8.self) == "WAVEfmt ")
        #expect(data.count == 44 + PickSound.drip.samples.count * 2)
    }
}
