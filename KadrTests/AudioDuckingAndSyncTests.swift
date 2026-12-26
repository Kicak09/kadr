import XCTest
@testable import Kadr

final class AudioDuckingAndSyncTests: XCTestCase {
    private func decibels(_ gain: Double) -> Double { 20 * log10(max(gain, 1e-9)) }

    func testDuckingReachesDepthAndRecovers() {
        let curve = DuckingEnvelope.curve(speech: [TimeSpan(start: 3, end: 6)], duration: 12,
                                          reductionDB: -12, attackMs: 120, releaseMs: 650)
        XCTAssertEqual(curve.gain(at: 1), 1, accuracy: 0.02)
        XCTAssertLessThan(decibels(curve.gain(at: 3)), -8, "music is already low at the first syllable")
        XCTAssertEqual(decibels(curve.gain(at: 5)), -12, accuracy: 0.5)
        XCTAssertGreaterThan(decibels(curve.gain(at: 6.75)), -4)
        XCTAssertEqual(curve.gain(at: 10), 1, accuracy: 0.02)
        XCTAssertLessThan(curve.points.count, 60)
    }

    func testShortPausesDoNotPump() {
        let speech = (0..<20).map { TimeSpan(start: Double($0) * 0.6, end: Double($0) * 0.6 + 0.35) }
        let curve = DuckingEnvelope.curve(speech: speech, duration: 12, reductionDB: -12, attackMs: 120, releaseMs: 650)
        for time in stride(from: 1.0, to: 11, by: 0.05) { XCTAssertLessThan(decibels(curve.gain(at: time)), -11) }
    }

    func testCurveProductAndFades() {
        let fades = GainCurve.fades(start: 0, end: 10, fadeIn: 2, fadeOut: 2, volume: 0.5)
        let duck = GainCurve(points: [.init(time: 0, gain: 1), .init(time: 4, gain: 1), .init(time: 5, gain: 0.25), .init(time: 10, gain: 0.25)])
        let product = fades.multiplied(by: duck, from: 0, to: 10)
        XCTAssertEqual(product.gain(at: 1), 0.5 * 0.5.squareRoot(), accuracy: 1e-6, "equal power, no dip where two sounds cross")
        XCTAssertEqual(product.gain(at: 6), 0.125, accuracy: 1e-6)
        XCTAssertEqual(product.gain(at: 10), 0, accuracy: 1e-6)
        XCTAssertEqual(GainCurve.fades(start: 0, end: 1, fadeIn: 2, fadeOut: 2, volume: 1).gain(at: 0.5), 1, accuracy: 1e-6)
    }

    func testAmbientLoopCrossfades() {
        let passes = LoopPlanner.passes(start: 0, end: 40, sourceStart: 0, sourceDuration: 14, loops: true)
        XCTAssertEqual(passes.map(\.start), [0, 12.5, 25, 37.5])
        XCTAssertEqual(passes[1].fadeIn, 1.5)
        XCTAssertEqual(passes[2].fadeOut, 1.5)
        XCTAssertEqual(passes[3].fadeOut, 0)
        let longer = LoopPlanner.passes(start: 0, end: 38, sourceStart: 0, sourceDuration: 14, loops: true)
        XCTAssertEqual(longer.count, 3, "no extra pass for the tail")
        XCTAssertEqual(longer.last.map { $0.start + $0.duration } ?? 0, 38, accuracy: 1e-9)
        for (pass, next) in zip(longer, longer.dropFirst()) {
            XCTAssertEqual(pass.start + pass.duration - next.start, 1.5, accuracy: 1e-9)
        }
        XCTAssertEqual(LoopPlanner.passes(start: 2, end: 30, sourceStart: 0, sourceDuration: 14, loops: false).count, 1)
    }

    /// Speech-like envelope with irregular syllables.
    private func voice(_ count: Int, seed: UInt64) -> [Float] {
        var state = seed
        func random() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 33) / Double(UInt64(1) << 31)
        }
        var level = 0.0
        var target = 0.0
        return (0..<count).map { index in
            if index % 9 == 0 { target = random() > 0.35 ? random() * 0.3 : 0.002 }
            level += (target - level) * 0.35
            return Float(level + 0.001)
        }
    }

    func testSyncFindsOffsetDespiteGainAndNoise() throws {
        let recording = voice(9000, seed: 7)  // 90 s from the recorder
        let camera = recording[2345..<8000].enumerated().map { index, value in value * 0.3 + Float(index % 7) * 0.0004 + 0.004 }
        let result = try XCTUnwrap(AudioWaveformSync.align(camera: EnergyEnvelope(hop: 0.01, rms: Array(camera)),
                                                           external: EnergyEnvelope(hop: 0.01, rms: recording)))
        XCTAssertEqual(result.offset, 23.45, accuracy: 0.006)
        XCTAssertGreaterThan(result.confidence, 0.8)
    }

    func testSyncHandlesRecorderStartedLater() throws {
        let camera = voice(6000, seed: 3)
        let result = try XCTUnwrap(AudioWaveformSync.align(camera: EnergyEnvelope(hop: 0.01, rms: camera),
                                                           external: EnergyEnvelope(hop: 0.01, rms: Array(camera[1200...]))))
        XCTAssertEqual(result.offset, -12, accuracy: 0.006)
    }

    func testUnrelatedRecordingsHaveLowConfidence() {
        let result = AudioWaveformSync.align(camera: EnergyEnvelope(hop: 0.01, rms: voice(6000, seed: 1)),
                                             external: EnergyEnvelope(hop: 0.01, rms: voice(6000, seed: 99)))
        XCTAssertLessThan(result?.confidence ?? 0, 0.5)
    }

    func testBeatsAndSnapping() {
        var rms = [Float](repeating: 0.02, count: 1000)
        for beat in stride(from: 50, to: 1000, by: 50) { for i in 0..<8 { rms[beat + i] = 0.5 / Float(i + 1) } }
        let beats = BeatDetector.beats(in: EnergyEnvelope(hop: 0.01, rms: rms))
        XCTAssertEqual(beats.count, 19)
        XCTAssertEqual(beats[0].time, 0.5, accuracy: 0.03)

        let item = MediaItem(kind: .video, fileName: "a.mov", title: "A", duration: 20)
        let clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 3.2), VideoClip(mediaID: item.id, sourceStart: 5, sourceEnd: 9)]
        let snapped = BeatDetector.snap(clips: clips, media: [item.id: item], beats: beats)
        XCTAssertEqual(snapped[0].sourceEnd, 3, accuracy: 0.03)
        XCTAssertEqual(snapped[1], clips[1])

        // The drum wins over a quiet sound closer to the cut.
        XCTAssertEqual(BeatDetector.snap(clips: clips, media: [item.id: item], beats: [Beat(time: 3, strength: 2), Beat(time: 3.15, strength: 0.4)])[0].sourceEnd, 3, accuracy: 0.03)

        // The beat after the cut: the shot gets longer, but never into the next word.
        let short = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 2.85), clips[1]]
        XCTAssertEqual(BeatDetector.snap(clips: short, media: [item.id: item], beats: beats)[0].sourceEnd, 3, accuracy: 0.03)
        var spoken = item
        spoken.transcript = [TranscriptWord(text: "dalej", start: 2.9, end: 3.3)]
        XCTAssertEqual(BeatDetector.snap(clips: short, media: [item.id: spoken], beats: beats)[0].sourceEnd, 2.85, accuracy: 0.36)
        // A beat in the middle of the last word does not take it away.
        spoken.transcript.append(TranscriptWord(text: "koniec", start: 2.2, end: 2.84))
        XCTAssertEqual(BeatDetector.snap(clips: short, media: [item.id: spoken], beats: [Beat(time: 2.6)])[0].sourceEnd, short[0].sourceEnd)
        XCTAssertLessThanOrEqual(BeatDetector.snap(clips: short, media: [item.id: spoken], beats: beats)[0].sourceEnd, 2.851)
    }

    func testWordBordersMoveToSilence() {
        // Two words with a short dip at 1.05 s; the model puts the border at 1.00 s.
        var rms = [Float](repeating: 0.3, count: 220)
        for i in 104...106 { rms[i] = 0.01 }
        for i in 170..<220 { rms[i] = 0.002 }
        let words = [TranscriptWord(text: "dobry", start: 0.5, end: 1), TranscriptWord(text: "kadr", start: 1, end: 1.65)]
        let refined = WordEdges.refined(words, envelope: EnergyEnvelope(hop: 0.01, rms: rms))
        XCTAssertEqual(refined[0].end, 1.05, accuracy: 0.015)
        XCTAssertEqual(refined[1].start, refined[0].end)
        XCTAssertGreaterThanOrEqual(refined[1].end, 1.69)
        XCTAssertLessThan(refined[1].end, 1.76)
    }

    // MARK: Mastering

    func testLoudnessMeterReference() throws {
        // BS.1770: a 997 Hz sine at 0 dBFS in one channel measures -3.01 LUFS.
        var meter = LoudnessMeter(rate: 48_000)
        for i in 0..<96_000 { meter.add(sin(2 * .pi * 997 * Double(i) / 48_000)) }
        XCTAssertEqual(try XCTUnwrap(meter.integrated), -3.01, accuracy: 0.05)
    }

    func testBothChannelsAddUp() throws {
        var meter = LoudnessMeter(rate: 48_000)
        for i in 0..<96_000 { meter.add(sin(2 * .pi * 997 * Double(i) / 48_000)) }
        XCTAssertEqual(try XCTUnwrap(LoudnessMeter.integrated([meter, meter])), 0, accuracy: 0.05)
    }

    func testLimiterNeverExceedsCeiling() {
        var limiter = PeakLimiter(ceilingDB: -1, rate: 48_000)
        let ceiling = pow(10, -1.0 / 20)
        var loudest = 0.0
        for i in 0..<48_000 {
            let burst = i % 9000 < 40 ? 4.0 : 0.3
            loudest = max(loudest, abs(limiter.process(burst * sin(Double(i) * 0.21))))
        }
        XCTAssertLessThanOrEqual(loudest, ceiling + 1e-9)
        XCTAssertGreaterThan(loudest, ceiling * 0.9)
    }

    func testVoiceChainRemovesRumbleAndNoise() {
        let rate = 48_000.0
        func process(_ input: [Float], _ settings: MasteringSettings) -> [Float] {
            var processor = VoiceProcessor(settings: settings, rate: rate, noiseFloor: 0.002)
            var buffer = input
            processor.process(&buffer)
            return Array(buffer.suffix(24_000))
        }
        func level(_ x: [Float]) -> Double { 10 * log10(x.reduce(0) { $0 + Double($1 * $1) } / Double(x.count) + 1e-20) }
        let rumble = (0..<72_000).map { Float(0.05 * sin(2 * .pi * 30 * Double($0) / rate)) }
        XCTAssertLessThan(level(process(rumble, VoicePreset.iphone.settings)), level(rumble) - 25)

        var generator = SystemRandomNumberGenerator()
        let hiss = (0..<72_000).map { _ in Float.random(in: -0.0035...0.0035, using: &generator) }
        var clean = VoicePreset.iphone.settings
        clean.noiseReduction = 1
        var raw = clean
        raw.noiseReduction = 0
        XCTAssertLessThan(level(process(hiss, clean)), level(process(hiss, raw)) - 5)

        let voice = (0..<72_000).map { Float(0.12 * sin(2 * .pi * 220 * Double($0) / rate)) }
        XCTAssertEqual(level(process(voice, clean)), level(process(voice, raw)), accuracy: 0.5, "speech passes the expander untouched")
    }
}
