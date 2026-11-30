import AVFoundation

/// A tiny xylophone-ish synth. Each note is pre-rendered into a buffer and played
/// on its own player node, so notes can overlap and replaying one restarts it.
final class Synth {
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private let noteBuffers: [AVAudioPCMBuffer]     // 0..7 xylophone, 8..15 piano
    private let errorBuffer: AVAudioPCMBuffer
    private let format: AVAudioFormat

    /// C5 ... C6
    static let frequencies: [Double] = [523.25, 587.33, 659.25, 698.46, 783.99, 880.00, 987.77, 1046.50]
    private static let sampleRate = 44100.0

    init() {
        let format = AVAudioFormat(standardFormatWithSampleRate: Synth.sampleRate, channels: 1)!
        self.format = format
        let xylophone = Synth.frequencies.map { f in
            Synth.render(seconds: 1.6, format: format) { t in Synth.mallet(f, t) }
        }
        // The bottom row: a warm electric-piano sound, an octave lower.
        let piano = Synth.frequencies.map { f in
            Synth.render(seconds: 2.2, format: format) { t in Synth.epiano(f / 2, t) }
        }
        noteBuffers = xylophone + piano
        errorBuffer = Synth.render(seconds: 0.75, format: format) { t in
            // A soft, low "uh-oh": two falling tones.
            func tone(_ f: Double, _ t: Double) -> Double {
                let env = min(1, t / 0.01) * exp(-t / 0.22)
                return env * (sin(2 * .pi * f * t) + 0.3 * sin(4 * .pi * f * t))
            }
            return 0.35 * (t < 0.3 ? tone(233, t) : tone(175, t - 0.3))
        }

        for _ in 0..<(Synth.frequencies.count * 2 + 1) {   // 16 pads + 1 for effects
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        engine.prepare()
        try? engine.start()
        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in try? self?.engine.start() }
    }

    private static func epiano(_ f: Double, _ t: Double) -> Double {
        let attack = min(1, t / 0.006)
        let v = sin(2 * .pi * f * t) * exp(-t / 1.0)
            + 0.50 * sin(2 * .pi * 2 * f * t) * exp(-t / 0.6)
            + 0.25 * sin(2 * .pi * 3 * f * t) * exp(-t / 0.35)
            + 0.10 * sin(2 * .pi * 4 * f * t) * exp(-t / 0.2)
        return 0.38 * attack * v
    }

    private static func mallet(_ f: Double, _ t: Double) -> Double {
        let attack = min(1, t / 0.002)
        let v = sin(2 * .pi * f * t) * exp(-t / 0.45)
            + 0.45 * sin(2 * .pi * 3.0 * f * t) * exp(-t / 0.10)
            + 0.20 * sin(2 * .pi * 6.0 * f * t) * exp(-t / 0.04)
        return 0.4 * attack * v
    }

    private static func render(seconds: Double, format: AVAudioFormat, _ gen: (Double) -> Double) -> AVAudioPCMBuffer {
        let n = AVAudioFrameCount(seconds * sampleRate)
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: n)!
        buf.frameLength = n
        let p = buf.floatChannelData![0]
        for i in 0..<Int(n) { p[i] = Float(gen(Double(i) / sampleRate)) }
        return buf
    }

    private func play(_ buffer: AVAudioPCMBuffer, on player: AVAudioPlayerNode) {
        if !engine.isRunning { try? engine.start() }
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
    }

    func playNote(_ degree: Int, row: Int) {
        guard (1...8).contains(degree), (0...1).contains(row) else { return }
        let i = row * 8 + degree - 1
        play(noteBuffers[i], on: players[i])
    }
    func playError() { play(errorBuffer, on: players[16]) }
}
