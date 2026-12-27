#if canImport(AVFoundation)
import AVFoundation
#endif
import XCTest
@testable import Kadr

/// Every field of a film, and how the preview gets to know that it has changed.
/// A new field that is not in these tables fails the test, so nobody can forget it.
final class PreviewFollowsTests: XCTestCase {
    private enum Way {
        /// The preview makes its tracks and its sound anew.
        case tracks
        /// The same tracks are described anew.
        case picture
        /// Neither picture nor sound depends on it.
        case nothing
    }

    private typealias Change = @Sendable (inout ProjectDocument) -> Void
    private typealias Table = [String: (way: Way, change: Change)]

    private static let red = RGBAColor(red: 1, green: 0, blue: 0)
    private static let (video, picture, insert) = (UUID(), UUID(), UUID())

    /// A film in which everything has something to act on
    private static let film: ProjectDocument = {
        var film = ProjectDocument(name: "Film")
        film.sfx.isEnabled = false
        var item = MediaItem(id: video, kind: .video, fileName: "a.mov", title: "a", duration: 20, width: 1920, height: 1080)
        item.hasAudio = true
        item.transcript = (0..<12).map { TranscriptWord(text: "słowo\($0)", start: Double($0), end: Double($0) + 0.6) }
        var other = MediaItem(id: insert, kind: .video, fileName: "b.mov", title: "b", duration: 20, width: 1920, height: 1080)
        other.hasAudio = true
        film.media = [video: item, insert: other, picture: MediaItem(id: picture, kind: .image, fileName: "c.png", title: "c", width: 800, height: 600)]
        film.clips = [VideoClip(mediaID: video, sourceStart: 0, sourceEnd: 6), VideoClip(mediaID: video, sourceStart: 7, sourceEnd: 12)]
        film.clips[0].look = LookPreset.noir.parameters
        film.clips[0].lookIntensity = 1
        film.overlays = [OverlayClip(mediaID: insert, start: 1, duration: 2, volume: 0.5)]
        film.titles = [TitleClip(text: "Tytuł", start: 0, duration: 2, style: film.titleStyle)]
        film.audioClips = [AudioClip(lane: .narration, asset: AudioAssetRef(origin: .user, path: "narration/x.m4a", title: "x"), start: 7, duration: 3)]
        film.captionStyle.backing = CaptionStyle.automaticBacking
        film.look = LookPreset.nostalgia35.parameters
        film.motion.zoomMode = .none
        return film
    }()

    private static let document: Table = [
        "id": (.nothing, { $0.id = UUID() }),
        "name": (.nothing, { $0.name = "Inny" }),
        "createdAt": (.nothing, { $0.createdAt += 9 }),
        "modifiedAt": (.nothing, { $0.modifiedAt += 9 }),
        "aspect": (.picture, { $0.aspect = .square }),
        "aspectIsAutomatic": (.nothing, { $0.aspectIsAutomatic = true }),
        "frameRate": (.picture, { $0.frameRate = 25 }),
        "recipeID": (.nothing, { $0.recipeID = "x" }),
        "media": (.tracks, { $0.media[video]?.fileName = "z.mov" }),
        "clips": (.tracks, { $0.clips.removeLast() }),
        "overlays": (.tracks, { $0.overlays = [] }),
        "titles": (.picture, { $0.titles[0].text = "Inny" }),
        "audioClips": (.tracks, { $0.audioClips = [] }),
        "markers": (.nothing, { $0.markers = [TimelineMarker(time: 1)] }),
        "parked": (.nothing, { $0.parked = [] }),
        "displaced": (.nothing, { $0.displaced = [] }),
        "slots": (.nothing, { $0.slots = $0.slots.isEmpty ? [ReelSlot(role: .main, title: "", hint: "", automation: "", suggestedDuration: 1)] : [] }),
        "usesHandles": (.tracks, { $0.usesHandles = nil }),
        "cutsFollowBeat": (.nothing, { $0.cutsFollowBeat = true }),
        "look": (.picture, { $0.look = LookPreset.noir.parameters }),
        "lookIntensity": (.picture, { $0.lookIntensity = 0.3 }),
        "captionStyle": (.picture, { $0.captionStyle.size *= 2 }),
        "titleStyle": (.nothing, { $0.titleStyle.size *= 2 }),
        "captionsVisible": (.picture, { $0.captionsVisible = false }),
        "lanes": (.tracks, { $0.lanes = LaneStates(off: ["A1"]) }),
        "script": (.nothing, { $0.script = "x" }),
        "ends": (.tracks, { $0.ends = FilmEnds(opening: 1, closing: 1) }),
        "textsChecked": (.nothing, { $0.textsChecked = $0.textsChecked == true ? nil : true }),
        "shadeTries": (.picture, { film in film.shadeTries = [video, film.clips[0].id, film.clips[1].id].map { CaptionTry(surface: $0, time: 1, isClear: true) } }),
        "shadeColor": (.picture, { $0.shadeColor = red }),
        "templateID": (.nothing, { $0.templateID = "x" }),
        "templateCopy": (.nothing, { $0.templateCopy = FilmTemplate(from: $0, name: "", about: "") { _ in nil } }),
        "intro": (.nothing, { $0.intro = "Wstęp" }),
        "captionTransform": (.picture, { $0.captionTransform = FrameTransform(y: 0.2) }),
        "motion": (.picture, { $0.motion.zoomAmount = 1.4; $0.motion.zoomMode = .breathing }),
        "pauses": (.nothing, { $0.pauses.threshold += 1 }),
        "voice": (.tracks, { $0.voice.volume = 0.2 }),
        "ducking": (.tracks, { $0.ducking.musicReductionDB -= 5 }),
        "sfx": (.nothing, { $0.sfx.volume = 0.9 }),
        "overlayFrame": (.nothing, { $0.overlayFrame.shadow = 0 }),
        "overlayLayout": (.nothing, { $0.overlayLayout = .fullscreen }),
        "fillerWords": (.nothing, { $0.fillerWords = [] }),
    ]

    private static let clip: Table = [
        "id": (.tracks, { $0.clips[0].id = UUID() }),
        "mediaID": (.tracks, { $0.clips[0].mediaID = insert }),
        "sourceStart": (.tracks, { $0.clips[0].sourceStart = 1 }),
        "sourceEnd": (.tracks, { $0.clips[0].sourceEnd = 4 }),
        "transition": (.tracks, { $0.clips[1].transition = ClipTransition(kind: .filmDissolve, duration: 0.5) }),
        "audioOffset": (.tracks, { $0.clips[1].audioOffset = 0.3 }),
        "volume": (.tracks, { $0.clips[0].volume = 0.2 }),
        "fitsWholeFrame": (.picture, { $0.clips[0].fitsWholeFrame = true }),
        "crop": (.picture, { $0.clips[0].crop = CropArea(x: 0.1, y: 0.1, width: 0.5, height: 0.5) }),
        "isMirrored": (.picture, { $0.clips[0].isMirrored = true }),
        "speed": (.tracks, { $0.clips[0].speed.rate = 2 }),
        "transform": (.picture, { $0.clips[0].transform.base.x = 0.3 }),
        "cutout": (.picture, { $0.clips[0].cutout.mode = .person }),
        "backdrop": (.picture, { $0.clips[0].backdrop = Backdrop(style: .picture, pictureID: picture) }),
        "stabilization": (.picture, { film in
            var motion = CameraMotion(aspect: 1.78)
            for frame in 0..<90 { motion.append(Double(frame) / 30, Similarity(x: frame.isMultiple(of: 2) ? 0.01 : -0.01)) }
            film.clips[0].stabilization = Stabilization(isOn: true, strength: 1, motion: motion)
        }),
        "color": (.picture, { $0.clips[0].color = ClipColor(exposure: 1) }),
        "look": (.picture, { $0.clips[0].look = LookPreset.nostalgia35.parameters }),
        "lookIntensity": (.picture, { $0.clips[0].lookIntensity = 0.2 }),
        "templatePlace": (.nothing, { $0.clips[0].templatePlace = 3 }),
    ]

    private static let overlay: Table = [
        "id": (.tracks, { $0.overlays[0].id = UUID() }),
        "mediaID": (.tracks, { $0.overlays[0].mediaID = picture }),
        "start": (.tracks, { $0.overlays[0].start = 2 }),
        "duration": (.tracks, { $0.overlays[0].duration = 1 }),
        "sourceStart": (.tracks, { $0.overlays[0].sourceStart = 1 }),
        "layout": (.picture, { $0.overlays[0].layout = .fullscreen }),
        "frame": (.picture, { $0.overlays[0].frame.appliesLook = false }),
        "volume": (.tracks, { $0.overlays[0].volume = 1 }),
        "crop": (.picture, { $0.overlays[0].crop = CropArea(x: 0.1, y: 0.1, width: 0.5, height: 0.5) }),
        "isMirrored": (.picture, { $0.overlays[0].isMirrored = true }),
        "blend": (.tracks, { $0.overlays[0].blend = .screen }),
        "animation": (.tracks, { $0.overlays[0].animation = ElementAnimation() }),
        "object": (.tracks, { $0.overlays[0].object = ObjectMotion(count: 4, rate: 12) }),
        "tint": (.picture, { $0.overlays[0].tint = red }),
        "colors": (.picture, { $0.overlays[0].colors = ElementColors([red]) }),
        "writing": (.picture, { $0.overlays[0].writing = InkDrawing(ratio: 1) }),
        "chart": (.picture, { $0.overlays[0].chart = ChartSpec(.bars, [.init(1), .init(2)]) }),
        "isFrosted": (.tracks, { $0.overlays[0].isFrosted = true }),
        "effect": (.tracks, { $0.overlays[0].effect = FilmEffect(.blur) }),
        "level": (.tracks, { $0.overlays[0].level = 2 }),
        "isInk": (.tracks, { $0.overlays[0].isInk = true }),
        "isAngle": (.tracks, { $0.overlays[0].isAngle = true }),
        "isGraphic": (.tracks, { $0.overlays[0].isGraphic = true }),
        "isFromTemplate": (.tracks, { $0.overlays[0].isFromTemplate = true }),
        "templatePlace": (.tracks, { $0.overlays[0].templatePlace = 2 }),
        "needsFilm": (.tracks, { $0.overlays[0].needsFilm = true }),
        "isBesideTitle": (.tracks, { $0.overlays[0].isBesideTitle = true }),
        "home": (.tracks, { $0.overlays[0].home = [0.5, 0.5] }),
        "fillsFilm": (.tracks, { $0.overlays[0].fillsFilm = true }),
        "color": (.picture, { $0.overlays[0].color = ClipColor(exposure: 1) }),
        "speed": (.tracks, { $0.overlays[0].speed.rate = 2 }),
        "transform": (.picture, { $0.overlays[0].transform.base.x = 0.3 }),
        "cutout": (.picture, { $0.overlays[0].cutout.mode = .person }),
    ]

    private static let media: Table = [
        "id": (.tracks, { $0.media[video]?.id = UUID() }),
        "kind": (.tracks, { $0.media[insert]?.kind = .image }),
        "fileName": (.tracks, { $0.media[video]?.fileName = "z.mov" }),
        "title": (.nothing, { $0.media[video]?.title = "z" }),
        "duration": (.tracks, { $0.media[video]?.duration = 15 }),
        "width": (.tracks, { $0.media[video]?.width = 800 }),
        "height": (.tracks, { $0.media[video]?.height = 800 }),
        "frameRate": (.tracks, { $0.media[video]?.frameRate = 60 }),
        "colorFormat": (.tracks, { $0.media[video]?.colorFormat = .hlg }),
        "isCinematic": (.tracks, { $0.media[video]?.isCinematic = true }),
        "isLog": (.tracks, { $0.media[video]?.isLog = true }),
        "hasAudio": (.tracks, { $0.media[video]?.hasAudio = false }),
        "hasNoSpeech": (.tracks, { $0.media[insert]?.hasNoSpeech = true }),
        "isAmbience": (.tracks, { $0.media[video]?.isAmbience = true }),
        "soundsLikePlace": (.tracks, { $0.media[insert]?.soundsLikePlace = true }),
        "transcript": (.picture, { $0.media[video]?.transcript[1].text = "inne" }),
        "pauseCuts": (.tracks, { $0.media[video]?.pauseCuts = [TimeSpan(start: 2, end: 3)] }),
        "joinCuts": (.tracks, { $0.media[video]?.joinCuts = [TimeSpan(start: 2, end: 3)] }),
        "keptSilences": (.nothing, { $0.media[video]?.keptSilences = [TimeSpan(start: 2, end: 3)] }),
        "source": (.nothing, { $0.media[video]?.source = SourceCredit(title: "z") }),
        "keptPauses": (.nothing, { $0.media[video]?.keptPauses = [TimeSpan(start: 2, end: 3)] }),
        "externalAudio": (.tracks, { $0.media[video]?.externalAudio = ExternalAudioLink(fileName: "r.wav", offset: 0, confidence: 1) }),
        "camera": (.tracks, { $0.media[video]?.camera = CameraLink(main: insert, offset: 1) }),
        "reframePath": (.tracks, { $0.media[video]?.reframePath = [ReframeKey(time: 0, x: 0.2, y: 0.5)] }),
    ]

    private static let sound: Table = [
        "id": (.nothing, { $0.audioClips[0].id = UUID() }),
        "lane": (.tracks, { $0.audioClips[0].lane = .music }),
        "asset": (.tracks, { $0.audioClips[0].asset.path = "narration/y.m4a" }),
        "start": (.tracks, { $0.audioClips[0].start = 5 }),
        "duration": (.tracks, { $0.audioClips[0].duration = 1 }),
        "sourceStart": (.tracks, { $0.audioClips[0].sourceStart = 1 }),
        "loopStart": (.tracks, { $0.audioClips[0].loopStart = 1 }),
        "volume": (.tracks, { $0.audioClips[0].volume = 1 }),
        "fadeIn": (.tracks, { $0.audioClips[0].fadeIn = 1 }),
        "fadeOut": (.tracks, { $0.audioClips[0].fadeOut = 1 }),
        "loops": (.tracks, { $0.audioClips[0].loops = true }),
        "isAutomatic": (.tracks, { $0.audioClips[0].isAutomatic = true }),
        "isFromTemplate": (.tracks, { $0.audioClips[0].isFromTemplate = true }),
        "templatePlace": (.tracks, { $0.audioClips[0].templatePlace = 2 }),
        "transcript": (.picture, { $0.audioClips[0].transcript = [TranscriptWord(text: "komentarz", start: 0.2, end: 1)] }),
        "source": (.nothing, { $0.audioClips[0].source = SourceCredit(title: "z") }),
        "changes": (.tracks, { $0.audioClips[0].changes = [VolumeChange(start: 0, duration: 1, gain: -9)] }),
    ]

    private static var tables: [(name: String, value: Any, table: Table)] { [
        ("ProjectDocument", film, document), ("VideoClip", film.clips[0], clip), ("OverlayClip", film.overlays[0], overlay),
        ("MediaItem", film.media[video]!, media), ("AudioClip", film.audioClips[0], sound),
    ] }

    func testEveryFieldHasItsPlaceInTheTables() {
        for (name, value, table) in Self.tables {
            XCTAssertEqual(Set(Mirror(reflecting: value).children.compactMap(\.label)), Set(table.keys), "\(name): decide how the preview follows a new field")
        }
    }

    func testTracksAreMadeAnewExactlyWhenTheyMustBe() {
        let before = CutFilm(Self.film)
        XCTAssertFalse(before.cues.isEmpty)
        for (name, _, table) in Self.tables {
            for (field, row) in table {
                var film = Self.film
                row.change(&film)
                XCTAssertNotEqual(film, Self.film, "\(name).\(field): the change has to change something")
                XCTAssertEqual(PreviewStructure(film) != PreviewStructure(Self.film), row.way == .tracks, "\(name).\(field)")
                guard row.way != .tracks else { continue }
                // The old tracks stay, so the old cut must still be true.
                XCTAssertEqual(film.edl.segments, Self.film.edl.segments, "\(name).\(field)")
                if row.way == .nothing { XCTAssertEqual(CutFilm(film).cues.map(\.words), before.cues.map(\.words), "\(name).\(field)") }
            }
        }
    }

    /// The words decide about more than the captions.
    func testWordsThatChangeTheSoundMakeNewTracks() {
        func isNew(_ film: ProjectDocument, _ change: Change) -> Bool { var after = film; change(&after); return PreviewStructure(after) != PreviewStructure(film) }
        XCTAssertTrue(isNew(Self.film) { $0.media[Self.video]?.transcript[1].isCut = true })
        var film = Self.film
        film.media[Self.video]?.soundsLikePlace = true
        film.media[Self.video]?.transcript = []
        XCTAssertEqual(film.media[Self.video]?.isVoice, false)
        // A place that turns out to speak is mastered like a voice from now on, and pushes the music back.
        XCTAssertTrue(isNew(film) { $0.media[Self.video]?.transcript = [TranscriptWord(text: "a", start: 1, end: 2)] })
        XCTAssertFalse(isNew(Self.film) { $0.media[Self.video]?.transcript.removeLast() }, "Still a voice, and nothing is cut")
    }

    #if canImport(AVFoundation)
    /// What is left out of the structure has to arrive in the description of the picture, and in nothing else.
    func testThePictureFollowsWithoutNewTracks() {
        let segments = Self.film.edl.segments.map { RenderSnapshot.Segment(timeline: $0, trackID: 1, geometry: SourceGeometry(naturalWidth: 1920, naturalHeight: 1080), fitsWholeFrame: false, reframePath: []) }
        let overlays = Self.film.overlays.map { TimelineBuild.Overlay(clip: $0, trackID: 2, imageURL: nil, geometry: SourceGeometry(naturalWidth: 1920, naturalHeight: 1080)) }
        let build = TimelineBuild(composition: AVMutableComposition(), audioMix: AVMutableAudioMix(), segments: segments, overlays: overlays, duration: Self.film.edl.duration)
        func description(_ film: ProjectDocument) -> String {
            let snapshot = CompositionBuilder.snapshot(film, build: build, lut: nil, options: RenderOptions())
            let video = CompositionBuilder.videoComposition(build: build, snapshot: snapshot, frameRate: film.frameRate, scale: 1)
            var text = "\(video.frameDuration) \(video.renderSize)"
            dump(snapshot, to: &text)
            return text
        }
        let before = description(Self.film)
        XCTAssertEqual(before, description(Self.film), "The same film is described in the same way")
        for (name, _, table) in Self.tables {
            for (field, row) in table where row.way != .tracks {
                var film = Self.film
                row.change(&film)
                XCTAssertEqual(description(film) != before, row.way == .picture, "\(name).\(field)")
            }
        }
    }
    #endif
}
