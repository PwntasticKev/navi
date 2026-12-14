import AppKit
import Foundation

public enum PickSound: String, CaseIterable, Sendable {
    case off
    case slurp
    case sip
    case gulp
    case drip

    public static let standard = PickSound.slurp

    public var title: String {
        switch self {
        case .off: "Off"
        case .slurp: "Slurp"
        case .sip: "Sip"
        case .gulp: "Gulp"
        case .drip: "Drip"
        }
    }

    static let sampleRate = 44_100.0
    static let peak = 0.5

    var samples: [Float] {
        let raw: [Double] = switch self {
        case .off: []
        case .slurp: SoundSynth.slurp(duration: 0.42, from: 380, to: 1900, bubbles: 22, seed: 7)
        case .sip: SoundSynth.slurp(duration: 0.2, from: 900, to: 2300, bubbles: 30, seed: 11)
        case .gulp: SoundSynth.gulp()
        case .drip: SoundSynth.drip()
        }
        return SoundSynth.finish(raw).map(Float.init)
    }

    var wavData: Data? {
        let samples = samples
        guard !samples.isEmpty else { return nil }
        return WAV.encode(samples, sampleRate: Int(Self.sampleRate))
    }
}

@MainActor
enum PickSoundPlayer {
    private static var cache: [PickSound: NSSound] = [:]
    private static let volume: Float = 0.6

    static func play(_ sound: PickSound) {
        guard sound != .off else { return }
        if let cached = cache[sound] {
            cached.stop()
            cached.play()
            return
        }
        guard let data = sound.wavData, let player = NSSound(data: data) else { return }
        player.volume = volume
        cache[sound] = player
        player.play()
    }
}

enum SoundSynth {
    static let rate = PickSound.sampleRate
    static let fadeIn = 0.004
    static let fadeOut = 0.03

    struct Noise {
        private var state: UInt64

        init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

        mutating func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(1 << 53) * 2 - 1
        }
    }

    struct Resonator {
        private var y1 = 0.0
        private var y2 = 0.0

        mutating func process(_ input: Double, frequency: Double, q: Double) -> Double {
            let omega = 2 * .pi * frequency / rate
            let radius = exp(-omega / (2 * q))
            let output = (1 - radius) * input + 2 * radius * cos(omega) * y1 - radius * radius * y2
            y2 = y1
            y1 = output
            return output
        }
    }

    static func slurp(duration: Double, from low: Double, to high: Double, bubbles: Double, seed: UInt64) -> [Double] {
        let count = Int(duration * rate)
        var noise = Noise(seed: seed)
        var body = Resonator()
        var throat = Resonator()
        var wobble = 0.0
        return (0..<count).map { index in
            let t = Double(index) / Double(count)
            let sweep = low * pow(high / low, pow(t, 0.8))
            wobble += (noise.next() * 0.15) / rate * bubbles
            let bubble = 0.55 + 0.45 * sin(2 * .pi * bubbles * t * duration + wobble * 40)
            let envelope = sin(.pi * min(t * 1.25, 1)) * (1 - 0.35 * t)
            let source = noise.next()
            let wet = body.process(source, frequency: sweep, q: 9) + 0.6 * throat.process(source, frequency: sweep * 1.9, q: 6)
            return wet * bubble * envelope
        }
    }

    static func gulp() -> [Double] {
        let duration = 0.26
        let count = Int(duration * rate)
        var noise = Noise(seed: 23)
        var phase = 0.0
        var tail = Resonator()
        return (0..<count).map { index in
            let seconds = Double(index) / rate
            let frequency = 260 * exp(-seconds * 4.5) + 95
            phase += 2 * .pi * frequency / rate
            let tone = sin(phase) * exp(-seconds * 11)
            let air = tail.process(noise.next(), frequency: 700, q: 4) * exp(-seconds * 16) * 0.8
            return tone + air
        }
    }

    static func drip() -> [Double] {
        let duration = 0.2
        let count = Int(duration * rate)
        var phase = 0.0
        return (0..<count).map { index in
            let seconds = Double(index) / rate
            let rise = min(seconds / 0.05, 1)
            let frequency = 520 + 1250 * (1 - pow(1 - rise, 3))
            phase += 2 * .pi * frequency / rate
            return sin(phase) * exp(-seconds * 22)
        }
    }

    static func finish(_ samples: [Double]) -> [Double] {
        guard let loudest = samples.map(abs).max(), loudest > 0 else { return samples }
        let gain = PickSound.peak / loudest
        let inCount = Int(fadeIn * rate)
        let outCount = Int(fadeOut * rate)
        return samples.enumerated().map { index, value in
            let attack = min(Double(index) / Double(max(inCount, 1)), 1)
            let release = min(Double(samples.count - 1 - index) / Double(max(outCount, 1)), 1)
            return value * gain * attack * release
        }
    }
}

enum WAV {
    static func encode(_ samples: [Float], sampleRate: Int) -> Data {
        let pcm = samples.map { Int16(max(-1, min(1, $0)) * Float(Int16.max)) }
        let dataSize = pcm.count * 2
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36 + dataSize))
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(sampleRate))
        append(UInt32(sampleRate * 2))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: Array("data".utf8))
        append(UInt32(dataSize))
        for sample in pcm { append(sample) }
        return data
    }
}
