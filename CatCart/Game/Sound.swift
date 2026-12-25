import AVFoundation
import UIKit

// Every sound is made in code when the app starts: no audio files.
//
// - Matches play plucked-string notes (a Karplus–Strong pluck, close to a
//   guzheng) on the Chinese five-note scale. Each cascade climbs one note, so a
//   long chain sounds like a run up the strings.
// - The music is a slow, quiet melody on the same scale over a soft bass,
//   written by a seeded random walk so it is the same every time.
// - Petting the cat plays a purr: low noise pulsing about 25 times a second.
// - Praise is spoken out loud by the phone's own voice, in her language.

final class Sound {
    static let shared = Sound()

    // Each sound is turned into a small WAV in memory and played by a few
    // AVAudioPlayers, so sounds can overlap. (An AVAudioEngine graph was tried
    // first; it could throw and crash the app when the voice took the audio
    // session.) Reverb is baked into the samples instead.
    private let rate: Double = 44100
    private var notes: [Voice] = []
    private var pop: Voice?
    private var swoosh: Voice?
    private var thud: Voice?
    private var chime: Voice?
    private var purrPlayer: AVAudioPlayer?
    private var musicPlayer: AVAudioPlayer?
    private var started = false
    private var purring = false
    private let speech = AVSpeechSynthesizer()
    private let haptic = UIImpactFeedbackGenerator(style: .medium)
    private let lightHaptic = UIImpactFeedbackGenerator(style: .light)

    /// A sound with a few players, so it can play again before it has finished.
    private final class Voice {
        let players: [AVAudioPlayer]
        var next = 0
        init?(_ data: Data, copies: Int) {
            players = (0..<copies).compactMap { _ in try? AVAudioPlayer(data: data) }
            players.forEach { $0.prepareToPlay() }
            if players.isEmpty { return nil }
        }
        func play(volume: Float, delay: Double) {
            let p = players[next]
            next = (next + 1) % players.count
            p.stop()
            p.currentTime = 0
            p.volume = volume
            if delay > 0 { p.play(atTime: p.deviceCurrentTime + delay) } else { p.play() }
        }
    }

    /// C major pentatonic, from C3 up: gong, shang, jiao, zhi, yu.
    private static let scale: [Double] = {
        let steps = [0, 2, 4, 7, 9]
        var out: [Double] = []
        for octave in 0..<4 {
            for s in steps { out.append(130.81 * pow(2, Double(octave * 12 + s) / 12)) }
        }
        return out
    }()

    func start() {
        guard !started else { return }
        started = true
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        // Making the sounds takes a moment, so it happens off the main thread.
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let n = Self.scale.map { wav(reverb(pluck($0, seconds: 1.6, bright: 0.6), wet: 0.18)) }
            let p = wav(makePop())
            let s = wav(makeSwoosh())
            let t = wav(makeThud())
            let c = wav(reverb(makeChime(), wet: 0.2))
            let pu = wav(makePurr())
            DispatchQueue.main.async {
                self.notes = n.compactMap { Voice($0, copies: 3) }
                self.pop = Voice(p, copies: 4)
                self.swoosh = Voice(s, copies: 2)
                self.thud = Voice(t, copies: 2)
                self.chime = Voice(c, copies: 3)
                self.purrPlayer = try? AVAudioPlayer(data: pu)
                self.purrPlayer?.numberOfLoops = -1
                self.purrPlayer?.volume = 0.9
            }
            let m = wav(makeMusic())
            DispatchQueue.main.async {
                self.musicPlayer = try? AVAudioPlayer(data: m)
                self.musicPlayer?.numberOfLoops = -1
                self.musicPlayer?.volume = 0.3
                self.musicOn(Store.shared.music)
            }
        }
    }

    // MARK: - Playing

    private func play(_ v: Voice?, volume: Float = 1, delay: Double = 0) {
        guard Store.shared.sfx, let v else { return }
        v.play(volume: volume * 0.85, delay: delay)
    }

    /// A plucked note on the scale. 0 is the lowest.
    func note(_ i: Int, volume: Float = 0.9, delay: Double = 0) {
        guard !notes.isEmpty else { return }
        play(notes[max(0, min(notes.count - 1, i))], volume: volume, delay: delay)
    }

    /// The notes for a match: the chain climbs the scale.
    func match(chain: Int) {
        note(5 + chain, volume: 0.85)
        note(5 + chain + 2, volume: 0.4, delay: 0.06)
        play(pop, volume: 0.5)
        tap(light: chain < 2)
    }

    func swap() { play(swoosh, volume: 0.5) }
    func bump() { play(thud, volume: 0.7) }
    func special() { play(chime, volume: 0.7); tap(light: false) }
    func select() { note(7, volume: 0.35) }

    /// A rising run up the strings, for winning.
    func fanfare() {
        for (i, n) in [5, 7, 8, 10, 12, 13, 15].enumerated() { note(n, volume: 0.8, delay: Double(i) * 0.11) }
        play(chime, volume: 0.6, delay: 0.8)
    }

    func gentleChord() {
        for (i, n) in [5, 8, 10].enumerated() { note(n, volume: 0.6, delay: Double(i) * 0.15) }
    }

    func purr(_ on: Bool) {
        guard on != purring else { return }
        purring = on
        if on, Store.shared.sfx {
            purrPlayer?.currentTime = 0
            purrPlayer?.play()
        } else {
            purrPlayer?.stop()
        }
    }

    func musicOn(_ on: Bool) {
        guard let musicPlayer else { return }
        if on { if !musicPlayer.isPlaying { musicPlayer.play() } } else { musicPlayer.pause() }
    }

    func say(_ text: String) {
        guard Store.shared.voice else { return }
        if speech.isSpeaking { speech.stopSpeaking(at: .word) }
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: Store.shared.lang.voice)
        u.rate = 0.47
        u.pitchMultiplier = 1.2
        u.volume = 1
        speech.speak(u)
    }

    func tap(light: Bool = true) {
        guard Store.shared.haptics else { return }
        (light ? lightHaptic : haptic).impactOccurred()
    }

    // MARK: - Making the sounds

    /// 16-bit mono WAV bytes.
    private func wav(_ samples: [Float]) -> Data {
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        let sr = UInt32(rate)
        d.append("RIFF".data(using: .ascii)!); u32(UInt32(36 + samples.count * 2))
        d.append("WAVE".data(using: .ascii)!)
        d.append("fmt ".data(using: .ascii)!); u32(16); u16(1); u16(1); u32(sr); u32(sr * 2); u16(2); u16(16)
        d.append("data".data(using: .ascii)!); u32(UInt32(samples.count * 2))
        var pcm = [Int16](repeating: 0, count: samples.count)
        for i in 0..<samples.count { pcm[i] = Int16(max(-1, min(1, samples[i])) * 32000) }
        pcm.withUnsafeBufferPointer { d.append(Data(buffer: $0)) }
        return d
    }

    /// A small room: a few echoes that feed back and fade, mixed under the sound.
    private func reverb(_ dry: [Float], wet: Float) -> [Float] {
        let tail = Int(rate * 1.2)
        var out = dry + [Float](repeating: 0, count: tail)
        let delays = [1557, 1617, 1491, 1422].map { Int(Double($0) * rate / 44100) }
        var acc = [Float](repeating: 0, count: out.count)
        for d in delays {
            var line = [Float](repeating: 0, count: out.count)
            for i in 0..<out.count {
                let input = i < dry.count ? dry[i] : 0
                line[i] = input + (i >= d ? line[i - d] * 0.78 : 0)
            }
            for i in 0..<out.count { acc[i] += line[i] }
        }
        for i in 0..<out.count { out[i] = out[i] * (1 - wet * 0.5) + acc[i] * wet * 0.25 }
        return out
    }

    private struct Noise {
        var s: UInt32 = 22222
        mutating func next() -> Float {
            s ^= s << 13; s ^= s >> 17; s ^= s << 5
            return Float(s) / Float(UInt32.max) * 2 - 1
        }
    }

    /// Karplus–Strong: a short burst of noise fed round a delay line one string
    /// long, softened a little each pass, rings like a plucked string.
    private func pluck(_ freq: Double, seconds: Double, bright: Float, seed: UInt32 = 1) -> [Float] {
        let n = Int(seconds * rate)
        let period = max(2, Int(rate / freq))
        var line = [Float](repeating: 0, count: period)
        var noise = Noise(s: 1234 &+ seed &* 7919)
        var prev: Float = 0
        for i in 0..<period {
            // Softer pluck: low-passed noise.
            let v = noise.next()
            prev = prev + bright * (v - prev)
            line[i] = prev
        }
        var out = [Float](repeating: 0, count: n)
        var idx = 0
        // Lower strings ring longer.
        let decay: Float = Float(0.4985 + min(0.0013, 40 / freq * 0.0013))
        for i in 0..<n {
            let a = line[idx]
            let b = line[(idx + 1) % period]
            out[i] = a
            line[idx] = (a + b) * decay
            idx = (idx + 1) % period
        }
        // A tiny fade in and a fade out at the very end.
        for i in 0..<min(n, 60) { out[i] *= Float(i) / 60 }
        let tail = min(n, Int(rate * 0.2))
        for i in 0..<tail { out[n - 1 - i] *= Float(i) / Float(tail) }
        return out.map { $0 * 0.7 }
    }

    private func makePop() -> [Float] {
        let n = Int(rate * 0.09)
        var phase = 0.0
        return (0..<n).map { i in
            let t = Double(i) / rate
            let f = 700 - 4000 * t
            phase += 2 * .pi * max(200, f) / rate
            return Float(sin(phase) * exp(-t * 45) * 0.6)
        }
    }

    private func makeSwoosh() -> [Float] {
        let n = Int(rate * 0.2)
        var noise = Noise()
        var lp: Float = 0
        return (0..<n).map { i in
            let t = Float(i) / Float(n)
            let cutoff = 0.02 + 0.25 * t
            lp += cutoff * (noise.next() - lp)
            return lp * sin(t * .pi) * 0.9
        }
    }

    private func makeThud() -> [Float] {
        let n = Int(rate * 0.16)
        var phase = 0.0
        return (0..<n).map { i in
            let t = Double(i) / rate
            phase += 2 * .pi * (200 - 300 * t) / rate
            return Float(sin(phase) * exp(-t * 22) * 0.7)
        }
    }

    /// A small bell: a few out-of-tune partials that fade at different speeds.
    private func makeChime() -> [Float] {
        let n = Int(rate * 1.4)
        let base = 1046.5
        let partials: [(Double, Double, Double)] = [(1, 1, 3), (2.76, 0.5, 5), (5.4, 0.25, 8), (8.93, 0.12, 12)]
        return (0..<n).map { i in
            let t = Double(i) / rate
            var v = 0.0
            for (m, a, d) in partials { v += a * sin(2 * .pi * base * m * t) * exp(-t * d) }
            return Float(v * 0.3 * min(1, t * 400))
        }
    }

    /// Two seconds of purr that loops: low rumbling noise, pulsing ~25 times a
    /// second, swelling on the breath in and the breath out.
    private func makePurr() -> [Float] {
        let n = Int(rate * 2.0)
        var noise = Noise(s: 999)
        var lp: Float = 0, lp2: Float = 0
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Float(i) / Float(rate)
            lp += 0.04 * (noise.next() - lp)
            lp2 += 0.08 * (lp - lp2)
            let pulse = pow(0.5 + 0.5 * sin(2 * .pi * 25 * t), 3)
            let breath = 0.55 + 0.45 * sin(2 * .pi * 1.0 * t - .pi / 2) * sin(2 * .pi * 1.0 * t - .pi / 2)
            out[i] = lp2 * pulse * breath * 3.2
        }
        return out
    }

    /// About 50 seconds of music that loops cleanly.
    private func makeMusic() -> [Float] {
        let beat = 60.0 / 66.0                // 66 beats a minute
        let bars = 16
        let length = Int(Double(bars * 4) * beat * rate)
        var out = [Float](repeating: 0, count: length + Int(rate * 3))
        func add(_ s: [Float], at time: Double, gain: Float) {
            let start = Int(time * rate)
            for (i, v) in s.enumerated() where start + i < out.count { out[start + i] += v * gain }
        }
        var rng = RNG(seed: 2024)
        func r(_ n: Int) -> Int { Int(rng.next() % UInt64(n)) }
        // Bass: the root of each bar (C, A, F-ish as D, G), on beats 1 and 3.
        let roots = [0, 4, 1, 3]   // indexes into the scale: C, A, D, G
        for bar in 0..<bars {
            let root = roots[bar % 4]
            let t0 = Double(bar * 4) * beat
            add(pluck(Self.scale[root] / 2, seconds: 3, bright: 0.25, seed: UInt32(bar)), at: t0, gain: 0.5)
            add(pluck(Self.scale[root + 3] / 2, seconds: 2.5, bright: 0.25, seed: UInt32(bar + 50)), at: t0 + 2 * beat, gain: 0.3)
        }
        // Melody: a gentle random walk on the scale, phrases of two bars that end
        // on a held note from the bar's chord.
        var pos = 7
        for bar in 0..<bars {
            let t0 = Double(bar * 4) * beat
            let phraseEnd = bar % 2 == 1
            var eighth = 0
            while eighth < 8 {
                let t = t0 + Double(eighth) * beat / 2
                if phraseEnd && eighth >= 4 {
                    // Land on the bar's root, an octave up, and hold.
                    let target = roots[bar % 4] + 5 + (pos > 9 ? 5 : 0)
                    add(pluck(Self.scale[min(target, Self.scale.count - 1)], seconds: 2.6, bright: 0.45, seed: UInt32(bar * 9)), at: t, gain: 0.32)
                    break
                }
                if r(5) == 0 { eighth += 1; continue }        // a rest now and then
                pos = max(5, min(13, pos + [-2, -1, -1, 1, 1, 2, 0][r(7)]))
                add(pluck(Self.scale[pos], seconds: 1.8, bright: 0.5, seed: UInt32(bar * 8 + eighth)), at: t, gain: 0.28)
                eighth += r(3) == 0 ? 2 : 1
            }
            // A high sparkle every four bars.
            if bar % 4 == 2 {
                add(pluck(Self.scale[17], seconds: 1.5, bright: 0.7, seed: 77), at: t0 + 3.5 * beat, gain: 0.12)
            }
        }
        out = reverb(out, wet: 0.25)
        // Fold the tail back onto the start, so the loop has no seam.
        for i in length..<out.count { out[(i - length) % length] += out[i] }
        return Array(out[0..<length])
    }
}
