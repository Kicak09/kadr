import XCTest
@testable import Kadr

final class SoundLibraryTests: XCTestCase {
    /// The sounds in the repository, next to the tests.
    private func library() throws -> [LibrarySound] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let place = "Kadr/Resources/AudioLibrary/catalog.json"
        let candidates = [root.appendingPathComponent(place), URL(fileURLWithPath: "/home/user/kadr/" + place)]
        guard let url = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else { throw XCTSkip("no catalog") }
        return try LibrarySound.bundled(Data(contentsOf: url))
    }

    func testEverySoundIsFreeAndMeasured() throws {
        let sounds = try library()
        XCTAssertGreaterThan(sounds.count, 250)
        XCTAssertEqual(Set(sounds.map(\.id)).count, sounds.count)
        for sound in sounds {
            XCTAssertTrue(sound.license.contains("CC0"), sound.id)
            XCTAssertNotNil(sound.loudness, sound.id)
            XCTAssertNotNil(sound.length, sound.id)
        }
        XCTAssertEqual(sounds.filter(\.isHidden).map(\.asset.id).sorted(), ["slow_funk", "smooth_steps", "wet_road"])
    }

    /// The voice is at −14 LUFS. Whatever is added lies far enough below it, and is still heard.
    func testNewBedsLieBelowTheVoice() throws {
        let ducking = DuckingSettings()
        for sound in try library() where sound.lane.isBed {
            let loudness = try XCTUnwrap(sound.loudness)
            let volume = BedLevel.volume(sound.lane, loudness: loudness)
            let isMusic = sound.lane == .music
            let level = BedLevel.level(volume: volume, loudness: loudness, reductionDB: isMusic ? ducking.musicReductionDB : ducking.ambientReductionDB)
            XCTAssertTrue((isMusic ? -36.0 ... -32 : -40.0 ... -36).contains(level), "\(sound.id) \(level)")
        }
        // Nobody has measured it, and it is as loud as songs are made today.
        let loudest = BedLevel.level(volume: BedLevel.volume(.music, loudness: nil), loudness: -8, reductionDB: ducking.musicReductionDB)
        XCTAssertLessThan(loudest, -14 - 12)
    }

    func testBedsOfStylesLieBelowTheVoice() throws {
        let sounds = Dictionary(uniqueKeysWithValues: try library().map { ($0.asset.id, $0) })
        for recipe in EditingRecipePreset.builtIn {
            if let id = recipe.ambientSound {
                let level = BedLevel.level(volume: recipe.ambientVolume, loudness: try XCTUnwrap(sounds[id]?.loudness), reductionDB: recipe.ducking.ambientReductionDB)
                XCTAssertTrue((-40.0 ... -35.9).contains(level), "\(recipe.id) \(id) \(level)")
            }
            if let id = recipe.musicSound {
                let level = BedLevel.level(volume: recipe.musicVolume, loudness: try XCTUnwrap(sounds[id]?.loudness), reductionDB: recipe.ducking.musicReductionDB)
                XCTAssertTrue((-36.0 ... -31.9).contains(level), "\(recipe.id) \(id) \(level)")
            }
        }
    }

    func testSearchKnowsWhatPeopleCallThings() throws {
        let sounds = try library().filter { !$0.isHidden }
        func count(_ query: String) -> Int { let search = LibrarySearch(query); return sounds.filter { $0.matches(search) }.count }
        for word in ["lofi", "smutek", "radość", "relaks", "medytacja", "podcast", "wywiad", "ocean", "śnieg", "grzmot", "kartka", "świst", "pstryk", "wzruszające", "inspirujące"] {
            XCTAssertGreaterThan(count(word), 0, word)
        }
        XCTAssertEqual(count("lofi"), count("lo-fi"))
        XCTAssertGreaterThanOrEqual(count("fortepian"), 25)
        XCTAssertGreaterThanOrEqual(count("spokojny"), 40)
    }

    /// Sounds that take turns must not jump in loudness.
    func testRelativesAreEquallyLoud() throws {
        let sounds = Dictionary(uniqueKeysWithValues: try library().map { ($0.asset.id, $0) })
        XCTAssertFalse(AutoSFXSettings.relatives.isEmpty)
        for (id, others) in AutoSFXSettings.relatives {
            for other in others {
                let (one, two) = (try XCTUnwrap(sounds[id]?.loudness, id), try XCTUnwrap(sounds[other]?.loudness, other))
                XCTAssertLessThanOrEqual(abs(one - two), 3, "\(id) \(other)")
            }
        }
    }

    /// Clicks at 90 beats a minute, every fourth one louder
    private func clicks(seconds: Double) -> EnergyEnvelope {
        var rms = [Float](repeating: 0.02, count: Int(seconds * 100))
        var beat = 0
        while Double(beat) * 60 / 90 + 0.3 < seconds {
            let first = Int(((Double(beat) * 60 / 90 + 0.3) * 100).rounded())
            for step in 0..<12 where first + step < rms.count { rms[first + step] += (beat % 4 == 0 ? 0.6 : 0.35) * Float(pow(0.7, Double(step))) }
            beat += 1
        }
        return EnergyEnvelope(hop: 0.01, rms: rms)
    }

    func testLoopKeepsTheBeat() throws {
        let envelope = clicks(seconds: 62.1)
        let seam = try XCTUnwrap(LoopSeamFinder.seam(in: envelope))
        let period = 60.0 / 90
        let passes = LoopPlanner.passes(start: 2, end: 200, sourceStart: 0, sourceDuration: envelope.duration, loops: true, seam: seam)
        XCTAssertGreaterThan(passes.count, 3)
        for (one, two) in zip(passes, passes.dropFirst()) {
            let overlap = one.start + one.duration - two.start
            XCTAssertTrue((0.0 ... 0.12).contains(overlap), "\(overlap)")
            // The same moment of the film in both passes: they are whole beats apart in the song.
            let beats = ((one.sourceStart + two.start - one.start) - two.sourceStart) / period
            XCTAssertEqual(beats, beats.rounded(), accuracy: 0.02 / period)
        }
        XCTAssertEqual(try XCTUnwrap(passes.last).start + XCTUnwrap(passes.last).duration, 200, accuracy: 0.01)
    }

    /// The loop goes on in the second half of a sound that was divided.
    func testDividedLoopGoesOn() throws {
        let seam = LoopSeam(start: 0.3, end: 0.3 + 20 * 8.0 / 3, bar: 8.0 / 3)
        let whole = LoopPlanner.passes(start: 0, end: 170, sourceStart: 0, sourceDuration: 60, loops: true, seam: seam)
        let rest = LoopPlanner.passes(start: 40, end: 170, sourceStart: 40, sourceDuration: 60, loops: true, loopStart: 0, seam: seam)
        func place(_ passes: [LoopPass], _ time: Double) -> Double? { passes.last { $0.start <= time && time < $0.start + $0.duration }.map { $0.sourceStart + time - $0.start } }
        for time in [45.0, 70, 130, 165] { XCTAssertEqual(try XCTUnwrap(place(whole, time)), try XCTUnwrap(place(rest, time)), accuracy: 0.01) }
    }

    func testRoomNoiseHasNoSeam() {
        var seed: UInt64 = 7
        let noise = (0..<6000).map { _ -> Float in
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            return 0.1 + Float(seed >> 40) / Float(1 << 24) * 0.05
        }
        XCTAssertNil(LoopSeamFinder.seam(in: EnergyEnvelope(hop: 0.01, rms: noise)))
    }

    func testTriedSoundTakesThePlaceOfTheOldBed() {
        var film = ProjectDocument(name: "Próba")
        let old = AudioClip(lane: .music, asset: AudioAssetRef(origin: .bundled, path: "Music/a.m4a", title: "a"))
        let new = AudioClip(lane: .music, asset: AudioAssetRef(origin: .bundled, path: "Music/b.m4a", title: "b"))
        film.audioClips = [old]
        film.put(SoundPlace(clip: new, replaced: old.id))
        XCTAssertEqual(film.audioClips.map(\.id), [new.id])
    }

    /// A film saved before the interviewee had a level of their own sounds as it did.
    func testOldDuckingKeepsItsLevels() throws {
        let old = try JSONDecoder().decode(DuckingSettings.self, from: Data(#"{"isEnabled":true,"attackMs":120,"releaseMs":650,"musicReductionDB":-12,"ambientReductionDB":-8,"thresholdDB":-32}"#.utf8))
        XCTAssertNil(old.voiceReductionDB)
        XCTAssertEqual(old.musicReductionDB, -12)
    }

    private func effect(_ path: String, origin: AudioAssetRef.Origin = .bundled, seconds: Double, loudness: Double? = -15, peak: Double? = nil) -> LibrarySound {
        LibrarySound(asset: AudioAssetRef(origin: origin, path: path, title: path), lane: .sfx, category: "", license: "", seconds: seconds, loudness: loudness, peak: peak)
    }

    /// The whole swell is heard, and the seconds around it.
    func testTriedEffectIsHeardWhole() throws {
        let riser = effect("SFX/riser.m4a", seconds: 2.01, peak: 1.55)
        for moment in [0.5, 10, 29.9] {
            let clip = AudioClip.effect(riser.asset, at: moment, peak: 1.55, volume: 0.4)
            XCTAssertEqual(clip.start + 1.55 - clip.sourceStart, moment, accuracy: 0.001, "its peak lies at the red line")
            let trial = SoundTrial(film: UUID(), sound: riser, place: SoundPlace(clip: clip), moment: moment)
            let span = try XCTUnwrap(trial.span(film: 30))
            XCTAssertLessThanOrEqual(span.start, max(0, clip.start - 1.4))
            XCTAssertGreaterThanOrEqual(span.end, min(30, clip.start + 2.01 - clip.sourceStart + 1.4))
            XCTAssertTrue(span.contains(moment))
        }
        let song = LibrarySound(asset: riser.asset, lane: .music, category: "", license: "")
        XCTAssertNil(SoundTrial(film: UUID(), sound: song, place: SoundPlace(clip: AudioClip(lane: .music, asset: song.asset)), moment: 3).span(film: 30))
    }

    func testOwnEffectsAreLevelled() {
        XCTAssertEqual(effect("sfx/a.wav", origin: .user, seconds: 1, loudness: -5).volume, 0.13, accuracy: 0.01)
        XCTAssertEqual(effect("sfx/a.wav", origin: .user, seconds: 1, loudness: -40).volume, 1)
        XCTAssertEqual(effect("sfx/a.wav", origin: .user, seconds: 1, loudness: nil).volume, 0.4)
        XCTAssertEqual(effect("SFX/click.m4a", seconds: 1, loudness: -21).volume, 0.4, "a quiet click of the library stays quiet")
    }

    func testLoudestTenthOfASecond() throws {
        var meter = LoudnessMeter(rate: 48_000)
        for index in 0..<48_000 { meter.add(index < 9_600 ? 0.5 * sin(Double(index) * 2 * .pi * 997 / 48_000) : 0) }
        // A sine at half of full scale, on one channel
        XCTAssertEqual(try XCTUnwrap(LoudnessMeter.loudest([meter])), -9.03, accuracy: 0.3)
        XCTAssertNil(LoudnessMeter.loudest([LoudnessMeter(rate: 48_000)]))
    }

    func testAutomaticWhooshHasItsPeakAtTheEvent() throws {
        var film = ProjectDocument(name: "Próba")
        let item = MediaItem(kind: .video, fileName: "a.mov", title: "a", duration: 20)
        film.media = [item.id: item]
        film.clips = [VideoClip(mediaID: item.id, sourceStart: 0, sourceEnd: 20)]
        film.titles = [TitleClip(text: "a", start: 0.5, style: film.titleStyle), TitleClip(text: "b", start: 8, style: film.titleStyle)]
        film.sfx = AutoSFXSettings(isEnabled: true, titleSound: "whoosh_title", volume: 0.2)
        let whoosh = effect("SFX/whoosh_title.m4a", seconds: 2.22, peak: 1.19)
        film.refreshAutoSFX(catalog: ["whoosh_title": whoosh.asset], known: ["whoosh_title": whoosh])
        XCTAssertEqual(film.audioClips.count, 2)
        for (clip, event) in zip(film.audioClips, [0.5, 8]) {
            XCTAssertEqual(clip.start + 1.19 - clip.sourceStart, event, accuracy: 0.001)
            XCTAssertTrue(clip.isAutomatic)
        }
    }

    func testDistanceToTheVoiceIsKnownWhenItIsTooSmall() throws {
        var film = ProjectDocument(name: "Próba")
        let song = AudioAssetRef(origin: .bundled, path: "Music/a.m4a", title: "a")
        let bed = AudioClip(lane: .music, asset: song, volume: 1)
        film.audioClips = [bed]
        XCTAssertNil(film.distanceToVoice(of: bed, loudness: -8), "nobody speaks")
        film.audioClips.append(AudioClip(lane: .narration, asset: song))
        XCTAssertLessThan(try XCTUnwrap(film.distanceToVoice(of: bed, loudness: -2)), 0)
        film.ducking.isEnabled = false
        XCTAssertEqual(try XCTUnwrap(film.distanceToVoice(of: bed, loudness: -14)), 0, accuracy: 0.01)
    }
}
