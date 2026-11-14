import AVFoundation

/// A soft synthesized quack, so the app needs no sound files.
enum Quack {
    private static var player: AVAudioPlayer?

    static func play() {
        if player == nil { player = try? AVAudioPlayer(data: wav()) }
        player?.volume = 0.35
        player?.currentTime = 0
        player?.play()
    }

    /// Two short nasal bursts with a falling pitch: "qua-ack".
    private static func wav() -> Data {
        let rate = 44_100.0
        var samples: [Int16] = []

        func burst(duration: Double, from f0: Double, to f1: Double) {
            let n = Int(duration * rate)
            var phase = 0.0
            for i in 0..<n {
                let p = Double(i) / Double(n)
                let freq = f0 + (f1 - f0) * p
                phase += freq / rate
                let saw = 2 * (phase - floor(phase + 0.5))
                // Mix saw harmonics with a nasal buzz, then shape with a quick attack and decay.
                let buzz = sin(2 * .pi * phase * 3) * 0.35
                let rasp = 0.75 + 0.25 * sin(2 * .pi * 48 * Double(i) / rate)
                let envelope = min(1, p / 0.08) * pow(1 - p, 1.4)
                let value = (saw * 0.6 + buzz) * rasp * envelope
                samples.append(Int16(max(-1, min(1, value)) * 20_000))
            }
        }
        func silence(_ duration: Double) {
            samples.append(contentsOf: [Int16](repeating: 0, count: Int(duration * rate)))
        }

        burst(duration: 0.11, from: 640, to: 470)
        silence(0.05)
        burst(duration: 0.17, from: 600, to: 380)

        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        let byteCount = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); append(36 + byteCount)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate) * 2)
        append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(byteCount)
        for s in samples { append(s) }
        return data
    }
}
