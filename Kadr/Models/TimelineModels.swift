import Foundation

/// Half-open range in seconds.
struct TimeSpan: Codable, Sendable, Equatable, Hashable {
    var start: Double
    var end: Double

    var duration: Double { max(0, end - start) }
    func contains(_ time: Double) -> Bool { time >= start && time < end }

    /// Sorted, merged copy without empty spans.
    static func union(_ spans: [TimeSpan], joiningGap: Double = 0) -> [TimeSpan] {
        var result: [TimeSpan] = []
        for span in spans.sorted(by: { $0.start < $1.start }) where span.end > span.start {
            if let last = result.last, span.start <= last.end + joiningGap {
                result[result.count - 1].end = max(last.end, span.end)
            } else {
                result.append(span)
            }
        }
        return result
    }

    /// The parts of `self` that no cut covers.
    func subtracting(_ cuts: [TimeSpan]) -> [TimeSpan] { subtracting(joined: TimeSpan.union(cuts)) }

    /// - Parameter cuts: in order and joined already, as `union` makes them. Hundreds of shots of one recording then only look at their own.
    func subtracting(joined cuts: [TimeSpan]) -> [TimeSpan] {
        var result: [TimeSpan] = []
        var cursor = start
        var (low, high) = (0, cuts.count)
        while low < high {
            let middle = (low + high) / 2
            if cuts[middle].end > start { high = middle } else { low = middle + 1 }
        }
        for cut in cuts[low...] {
            guard cut.start < end else { break }
            if cut.start > cursor { result.append(TimeSpan(start: cursor, end: cut.start)) }
            cursor = max(cursor, cut.end)
        }
        if cursor < end { result.append(TimeSpan(start: cursor, end: end)) }
        return result
    }
}

enum SourceColorFormat: String, Codable, Sendable {
    /// 8-bit Rec.709 / P3 iPhone video, photos
    case sdr
    /// Dolby Vision 8.4 base layer
    case hlg
    case pq
}

/// One recognised or pasted word, in the time of its source file.
struct TranscriptWord: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var text: String
    var start: Double
    var end: Double
    var isCut = false
    var isEmphasized = false
    /// Spoken, but not shown in the captions
    var isHidden: Bool?
    /// How sure the recogniser was, 0...1; `nil` = typed, imported or checked by somebody
    var confidence: Double?

    /// Worth a look: probably misheard, and seen in the captions
    var isDoubtful: Bool { (confidence ?? 1) < 0.5 && !isCut && isHidden != true && text.contains(where: \.isLetter) }
}

/// A separately recorded voice track (e.g. PreSonus Studio 24c) that replaces the camera sound.
struct ExternalAudioLink: Codable, Sendable, Equatable {
    var fileName: String
    /// external time = camera time + offset
    var offset: Double
    var confidence: Double
    /// Seconds by which the clock of the recorder gains on the camera, per second
    var drift: Double?
    /// Seconds of the recording; unknown in older films
    var duration: Double?

    /// Camera time in which the recorder was running
    var covered: TimeSpan { TimeSpan(start: cameraTime(of: 0), end: duration.map(cameraTime) ?? .greatestFiniteMagnitude) }

    func offset(at cameraTime: Double) -> Double { offset + (drift ?? 0) * cameraTime }
    func cameraTime(of time: Double) -> Double { (time - offset) / (1 + (drift ?? 0)) }
}

struct ReframeKey: Codable, Sendable, Equatable {
    var time: Double
    /// Subject centre in the displayed frame, 0...1, y down.
    var x: Double
    var y: Double
}

enum FrameRate {
    static let common = [23.976, 24, 25, 29.97, 30, 47.952, 48, 50, 59.94, 60]

    /// A screen recording leaves out frames in which nothing moves. Its average says nothing about its motion.
    static func of(average: Double, shortestFrame: Double) -> Double {
        if common.contains(where: { abs($0 - average) < 0.35 }) || average > 60.5 { return average }
        guard shortestFrame > 0.001 else { return average }
        return 1 / shortestFrame > 45 ? 60 : 30
    }
}

struct MediaItem: Codable, Sendable, Equatable, Identifiable {
    enum Kind: String, Codable, Sendable { case video, image }

    var id = UUID()
    var kind: Kind
    /// File inside Documents/Media.
    var fileName: String
    var title: String
    var duration: Double = 0
    /// Displayed size, after the preferred transform.
    var width: Double = 0
    var height: Double = 0
    var frameRate: Double = 30
    var colorFormat: SourceColorFormat = .sdr
    /// Cinematic mode of iPhone 13 (1080p 30, with a disparity track)
    var isCinematic = false
    /// Apple Log, which Kadr shows without its conversion
    var isLog: Bool?
    var hasAudio = false
    /// Listened to, and nobody speaks
    var hasNoSpeech: Bool?
    /// Chosen by hand: the sound of the place instead of a voice
    var isAmbience: Bool?
    /// Its sound is treated and mixed as a voice
    var isVoice: Bool { !(isAmbience ?? ((hasNoSpeech == true || soundsLikePlace == true && externalAudio == nil) && transcript.isEmpty)) }
    /// The sound classifier heard nobody speak; `nil` = not listened to yet
    var soundsLikePlace: Bool?
    var transcript: [TranscriptWord] = []
    var pauseCuts: [TimeSpan] = []
    /// Breaths around cut words that would add up to a hole
    var joinCuts: [TimeSpan]?
    /// Long silences between two removed words that were not chosen themselves: work in front of the camera stays
    var keptSilences: [TimeSpan]?
    /// Pauses that were brought back one by one: cutting the pauses again leaves them alone
    var keptPauses: [TimeSpan]?
    var externalAudio: ExternalAudioLink?
    /// It filmed the same moment as another recording
    var camera: CameraLink?
    var reframePath: [ReframeKey] = []
    /// Whose it is, when it was not filmed by the user
    var source: SourceCredit?

    /// A span of the sound that belongs to this recording, in the time of the picture.
    func cameraSpan(of span: TimeSpan) -> TimeSpan {
        guard let link = externalAudio else { return span }
        return TimeSpan(start: link.cameraTime(of: span.start), end: link.cameraTime(of: span.end))
    }

    /// The rate for a film that begins with this recording. 48 and 50 are halved, so every frame stays equally long.
    var filmRate: Int {
        let rate = frameRate > 45 && frameRate < 55 ? frameRate / 2 : frameRate
        return [24, 25, 30, 60].min { abs(Double($0) - rate) < abs(Double($1) - rate) } ?? 30
    }

    /// A silence longer than this is work in front of the camera, not a breath.
    static let longSilence = 2.0

    private func isKept(_ left: TranscriptWord, _ right: TranscriptWord) -> Bool {
        (keptSilences ?? []).contains { $0.start < right.start - 0.01 && $0.end > left.end + 0.01 }
    }

    /// - Parameter keepsSilence: single words were searched for, not a whole passage
    mutating func setCut(_ isCut: Bool, words ids: Set<UUID>, keepsSilence: Bool = false) {
        let before = transcript
        for index in transcript.indices where ids.contains(transcript[index].id) { transcript[index].isCut = isCut }
        var kept = keptSilences ?? []
        for (index, right) in transcript.enumerated().dropFirst() {
            let left = transcript[index - 1]
            guard right.start - left.end > Self.longSilence, ids.contains(left.id) || ids.contains(right.id) else { continue }
            let gap = TimeSpan(start: left.end, end: right.start)
            let isPassage = !keepsSilence && ids.contains(left.id) && ids.contains(right.id)
            if !left.isCut || !right.isCut || isPassage { kept.removeAll { $0.start < gap.end - 0.01 && $0.end > gap.start + 0.01 } }
            else if !(before[index - 1].isCut && before[index].isCut) { kept.append(gap) }
        }
        keptSilences = kept.isEmpty ? nil : kept
        closeJoints()
    }

    /// Around a removed sentence two breaths would add up. One of them, half a second at most, is enough.
    mutating func closeJoints() {
        var joints: [TimeSpan] = []
        var index = 0
        while index < transcript.count {
            guard transcript[index].isCut else { index += 1; continue }
            let first = index
            while index < transcript.count, transcript[index].isCut, index == first || !isKept(transcript[index - 1], transcript[index]) { index += 1 }
            // Nothing is said before the first words or after the last ones: when they go, the silence outside them goes too.
            if first == 0 || index == transcript.count {
                guard first > 0 || index < transcript.count else { continue }
                if first == 0 {
                    let (words, after) = (transcript[index - 1].end, transcript[index].start)
                    guard transcript[0].start <= Self.longSilence, after - words <= Self.longSilence else { continue }
                    joints.append(TimeSpan(start: 0, end: after - min(max(0, after - words), 0.25)))
                } else {
                    let (before, words) = (transcript[first - 1].end, transcript[first].start)
                    guard duration - transcript[index - 1].end <= Self.longSilence, words - before <= Self.longSilence, duration > before + 0.3 else { continue }
                    joints.append(TimeSpan(start: before + min(max(0, words - before), 0.25), end: duration))
                }
                continue
            }
            let (before, after) = (transcript[first - 1].end, transcript[index].start)
            let (left, right) = (max(0, transcript[first].start - before), max(0, after - transcript[index - 1].end))
            // A long silence is work in front of the camera, not a breath.
            guard max(left, right) <= Self.longSilence else { continue }
            let breath = min(max(left, right), 0.5)
            guard left + right > breath + 0.04 else { continue }
            var kept = (left: min(left, breath / 2), right: 0.0)
            kept.right = min(right, breath - kept.left)
            kept.left = min(left, breath - kept.right)
            joints.append(TimeSpan(start: before + kept.left, end: after - kept.right))
        }
        joinCuts = joints.isEmpty ? nil : joints
    }

    /// Everything removed from this source: cut words and shortened pauses.
    var effectiveCuts: [TimeSpan] {
        var spans = pauseCuts + (joinCuts ?? [])
        for (index, word) in transcript.enumerated() where word.isCut {
            // Two cut neighbours also remove the breath between them.
            let next = index + 1 < transcript.count ? transcript[index + 1] : nil
            let end = next.map { $0.isCut && !isKept(word, $0) ? max(word.end, $0.start) : min(word.end, max($0.start, word.start)) }
            spans.append(TimeSpan(start: word.start, end: end ?? word.end))
        }
        return TimeSpan.union(spans, joiningGap: 0.03)
    }
}

enum TransitionKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case cut, filmDissolve, lumaFade, softFilmFlash, gentleZoom, whipPan, throughBlack, throughBlur, pushLeft, pushUp, softWipe
    var id: String { rawValue }
    var shaderIndex: UInt32 { UInt32(Self.allCases.firstIndex(of: self) ?? 0) }
}

struct ClipTransition: Codable, Sendable, Equatable {
    var kind: TransitionKind = .cut
    var duration: Double = 0.5
}

/// A piece of the main track. Word cuts and pauses are stored on the media, never here.
struct VideoClip: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var mediaID: UUID
    var sourceStart: Double
    var sourceEnd: Double
    /// Transition from the previous clip into this one.
    var transition = ClipTransition()
    /// Moves the audio edge against the video edge: negative = J-cut, positive = L-cut.
    var audioOffset: Double = 0
    var volume: Double = 1
    var fitsWholeFrame = false
    /// `nil` = the whole shot
    var crop: CropArea?
    var isMirrored: Bool?
    var speed = ClipSpeed()
    var transform = TransformTrack()
    var cutout = Cutout()
    var backdrop = Backdrop()
    var stabilization = Stabilization()
    /// Correction of this shot alone, below the look of the film
    var color: ClipColor?
    /// Look of this shot instead of the look of the film
    var look: LookParameters?
    /// 0...1; `nil` = 1
    var lookIntensity: Double?
    /// Which place of the film template it fills; both halves of a split shot keep it
    var templatePlace: Int?
}

/// Brings one shot in line with its neighbours.
struct ClipColor: Codable, Sendable, Equatable {
    /// Stops
    var exposure = 0.0
    var temperature = 0.0
    var tint = 0.0
    var contrast = 1.0
    var saturation = 1.0
    /// -1...1; absent in films saved before they existed
    private var lift: Double?
    private var top: Double?

    var shadows: Double { get { lift ?? 0 } set { lift = newValue == 0 ? nil : newValue } }
    var highlights: Double { get { top ?? 0 } set { top = newValue == 0 ? nil : newValue } }

    init(exposure: Double = 0, temperature: Double = 0, tint: Double = 0, contrast: Double = 1, saturation: Double = 1) {
        (self.exposure, self.temperature, self.tint, self.contrast, self.saturation) = (exposure, temperature, tint, contrast, saturation)
    }
}

enum OverlayLayout: String, Codable, CaseIterable, Sendable, Identifiable {
    case framed, fullscreen, pipTopLeading, pipTopTrailing, pipBottomLeading, pipBottomTrailing
    case splitSide, splitStack

    var id: String { rawValue }
    var isSplit: Bool { self == .splitSide || self == .splitStack }
    var isPiP: Bool {
        switch self {
        case .pipTopLeading, .pipTopTrailing, .pipBottomLeading, .pipBottomTrailing: true
        default: false
        }
    }
}

struct OverlayFrameStyle: Codable, Sendable, Equatable {
    /// Fraction of the shorter overlay edge.
    var cornerRadius: Double = 0.05
    var shadow: Double = 0.45
    var hasBorder = false
    /// Width of a framed overlay as a fraction of the canvas.
    var scale: Double = 0.82
    var springIn = true
    /// Applies the colour look to video inserts as well.
    var appliesLook = true
}

/// Screenshot, photo or B-roll above the main track (seconds on the timeline).
/// How an insert meets the film below.
enum OverlayBlend: String, Codable, Sendable {
    /// Black disappears, light is added: light leaks, dust, sparks
    case screen
    /// White disappears, dark lines stay: marks on paper, scanned drawings
    case multiply
}

struct OverlayClip: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var mediaID: UUID
    var start: Double
    var duration: Double
    var sourceStart: Double = 0
    var layout: OverlayLayout = .framed
    var frame = OverlayFrameStyle()
    /// 0 = muted
    var volume: Double = 0
    /// `nil` = the whole picture
    var crop: CropArea?
    var isMirrored: Bool?
    /// `nil` = covers the film
    var blend: OverlayBlend?
    /// `nil` = the plain entrance of `frame.springIn`
    var animation: ElementAnimation?
    /// What the drawn object does by itself; `nil` = the file has one picture only
    var object: ObjectMotion?
    /// Written or drawn by hand, stroke after stroke. The file shows it finished.
    var writing: InkDrawing?
    /// One colour for the whole shape; light and dark parts stay. `nil` = as drawn
    var tint: RGBAColor?
    /// Every colour of the drawing by itself; `nil` = as drawn. `tint` goes before.
    var colors: ElementColors?
    /// Values that the app draws instead of the picture file
    var chart: ChartSpec?
    /// Frosted glass: the film behind it is blurred.
    var isFrosted: Bool?
    /// Not a picture but a change of the film below
    var effect: FilmEffect?
    /// Higher ones cover lower ones; the later start counts among equals.
    var level: Int?
    /// The form with dark lines, for a bright film
    var isInk: Bool?
    /// The picture of a second camera, put there by switching cameras
    var isAngle: Bool?
    /// A drawing from a pack, not a photo or film of the user
    var isGraphic: Bool? = false
    /// Placed by a film template; the next one replaces it.
    var isFromTemplate: Bool?
    /// Number of its place in that template
    var templatePlace: Int?
    /// Reserves the place of a film that has to be chosen; not in the picture until then
    var needsFilm: Bool?
    /// Stands at the edge of a title and keeps that distance in every format
    var isBesideTitle: Bool?
    /// Where it stood before a phone format pushed it aside, and where it was put
    var home: [Double]?
    /// Stands until the end of the film
    var fillsFilm: Bool?
    /// Correction of this insert alone
    var color: ClipColor?
    var speed = ClipSpeed()
    var transform = TransformTrack()
    var cutout = Cutout()
    var end: Double { start + duration }

    /// A photo or film of the user above the shots
    var isInsert: Bool { blend == nil && !(isGraphic ?? (animation != nil)) }

    /// What is played, with older films included.
    /// Picture of the drawing at a moment, `nil` = at rest
    func objectPicture(at time: Double) -> Int? {
        object?.picture(local: time - start, duration: duration, delay: motion.entrance == .none ? 0 : motion.length * 0.7)
    }

    /// How far its handwriting is, in seconds of the whole writing
    func written(at local: Double, _ timing: InkTiming) -> Double {
        timing.written(at: local, of: duration, lead: writingLead, exit: writingExit)
    }

    /// A page is there before the first word stands on it. What was written to the running film keeps its moment.
    var writingLead: Double { motion.entrance == .none || writing?.pace == .live ? 0 : min(motion.length * 0.7, duration * 0.2) }
    var writingExit: Double { motion.exit == .none ? 0 : min(motion.length, duration * 0.45) }

    var motion: ElementAnimation {
        animation ?? ElementAnimation(entrance: frame.springIn && layout != .fullscreen ? .soft : .fade, length: 0.35)
    }
}

struct TimelineMarker: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var time: Double
    var title: String = ""
    /// Belongs to the music, not to the picture
    var isBeat: Bool?
}
