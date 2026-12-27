import Foundation

/// Cut list for Final Cut Pro, DaVinci Resolve and other editors (FCPXML 1.9).
enum FCPXMLExporter {
    /// - Parameter mediaURL: location written into the file for a media file name
    /// - Parameter soundLength: seconds of a sound file; `nil` = long enough
    /// - Parameter seam: where a song is repeated
    static func export(_ document: ProjectDocument, soundLength: (String) -> Double? = { _ in nil }, seam: (String) -> LoopSeam? = { _ in nil }, mediaURL: (String) -> URL) -> String {
        let edl = document.edl
        let rate = max(1, document.frameRate)
        func frames(_ seconds: Double) -> Int { Int((seconds * Double(rate)).rounded()) }
        func time(_ frames: Int) -> String { frames == 0 ? "0s" : "\(frames)/\(rate)s" }

        /// NTSC rates have their own frame length.
        func frameDuration(_ rate: Double) -> String {
            let whole = max(1, rate.rounded())
            return abs(rate - whole * 1000 / 1001) < 0.004 ? "1001/\(Int(whole) * 1000)s" : "1/\(Int(whole))s"
        }

        func decibels(_ gain: Double) -> String { String(format: "%.1fdB", 20 * log10(max(gain, 0.001))) }

        let usedIDs = Set(edl.segments.map(\.mediaID)).union(document.overlays.map(\.mediaID))
        let media = document.media.values.filter { usedIDs.contains($0.id) }.sorted { $0.fileName < $1.fileName }
        var refs: [UUID: String] = [:]
        var resources = """
                <format id="r1" frameDuration="1/\(rate)s" width="\(document.aspect.canvasWidth)" height="\(document.aspect.canvasHeight)" colorSpace="1-1-1 (Rec. 709)"/>

        """
        for (index, item) in media.enumerated() {
            let id = "r\(index + 2)"
            refs[item.id] = id
            let format = "f\(index + 2)"
            resources += "        <format id=\"\(format)\" frameDuration=\"\(frameDuration(item.kind == .image ? Double(rate) : item.frameRate))\" width=\"\(Int(item.width))\" height=\"\(Int(item.height))\"/>\n"
            let isImage = item.kind == .image
            let length = isImage ? "0s" : time(frames(item.duration))
            let audio = item.hasAudio ? " hasAudio=\"1\" audioSources=\"1\" audioChannels=\"2\"" : ""
            resources += """
                    <asset id="\(id)" name="\(escape(item.title))" start="0s" duration="\(length)" hasVideo="1" format="\(format)"\(audio)>
                        <media-rep kind="original-media" src="\(escape(mediaURL(item.fileName).absoluteString))"/>
                    </asset>

            """
        }

        // Sounds: separate recordings of the voice, music, ambience, effects and commentary
        var soundRefs: [String: String] = [:]
        for name in (edl.segments.compactMap { document.media[$0.mediaID]?.externalAudio?.fileName } + document.audioClips.map(\.asset.exportName)) where soundRefs[name] == nil {
            let id = "a\(soundRefs.count + 1)"
            soundRefs[name] = id
            resources += """
                    <asset id="\(id)" name="\(escape(name))" start="0s" duration="\(time(frames(soundLength(name) ?? 86_400)))" hasAudio="1" audioSources="1" audioChannels="2" audioRate="48000">
                        <media-rep kind="original-media" src="\(escape(mediaURL(name).absoluteString))"/>
                    </asset>

            """
        }

        // FCPXML spine items touch each other: a dissolve is a separate element over the joint, so the
        // overlap is divided between both neighbours. All edges are rounded once, on the timeline.
        struct Piece { var segment: TimelineSegment; var start: Int; var end: Int; var source: Int; var usesRecorder = false; var isFirst = true }
        var pieces: [Piece] = []
        for segment in edl.segments {
            let start = frames(segment.start + segment.transition.duration / 2)
            if let last = pieces.indices.last { pieces[last].end = start }
            pieces.append(Piece(segment: segment, start: start, end: frames(segment.end),
                                source: segment.map.isRealTime ? frames(segment.map.source(at: segment.transition.duration / 2)) : 0))
        }
        pieces.removeAll { $0.end <= $0.start }
        // Where the recorder started late or stopped early the camera sound has to go on: a cut divides both parts.
        pieces = pieces.flatMap { piece -> [Piece] in
            guard piece.segment.map.isRealTime, let link = document.media[piece.segment.mediaID]?.externalAudio else { return [piece] }
            func place(_ time: Double) -> Int { min(max(piece.start, piece.start + frames(link.cameraTime(of: time)) - piece.source), piece.end) }
            let from = place(0)
            let to = soundLength(link.fileName).map(place) ?? piece.end
            let edges = [piece.start, from, max(from, to), piece.end]
            var parts: [Piece] = []
            for (a, b) in zip(edges, edges.dropFirst()) where b > a {
                parts.append(Piece(segment: piece.segment, start: a, end: b, source: piece.source + a - piece.start, usesRecorder: a >= from && b <= to, isFirst: parts.isEmpty))
            }
            return parts
        }

        var spine = ""
        for (index, piece) in pieces.enumerated() {
            let segment = piece.segment
            guard let item = document.media[segment.mediaID], let ref = refs[segment.mediaID] else { continue }
            if segment.transition.kind != .cut, piece.isFirst {
                let half = max(1, frames(segment.transition.duration / 2))
                spine += "                    <transition name=\"Cross Dissolve\" offset=\"\(time(piece.start - half))\" duration=\"\(time(half * 2))\"/>\n"
            }
            var children = segment.map.isRealTime ? "" : timeMap(segment, from: Double(piece.start) / Double(rate), to: Double(piece.end) / Double(rate))
            // The volume belongs behind the time map and in front of everything connected.
            if let volume = document.clips.first(where: { $0.id == segment.clipID })?.volume, abs(volume - 1) > 0.01, item.hasAudio, !piece.usesRecorder {
                children += "                        <adjust-volume amount=\"\(decibels(volume))\"/>\n"
            }
            let isLastPiece = index == pieces.count - 1
            for overlay in document.overlays {
                let start = frames(overlay.start)
                guard start >= piece.start, start < piece.end || isLastPiece, start < pieces[pieces.count - 1].end,
                      let overlayItem = document.media[overlay.mediaID], let overlayRef = refs[overlay.mediaID] else { continue }
                // Offsets of connected clips are in the time of the parent's source.
                let offset = piece.source + start - piece.start
                let tag = overlayItem.kind == .image ? "video" : "asset-clip"
                // Inserts are silent here, so they have to be silent there.
                let sound = !overlayItem.hasAudio ? "/>" : overlay.volume <= 0 ? " srcEnable=\"video\"/>" : "><adjust-volume amount=\"\(decibels(overlay.volume))\"/></asset-clip>"
                let sourceStart = overlayItem.kind == .image ? 0 : frames(overlay.sourceStart)
                children += "                        <\(tag) ref=\"\(overlayRef)\" lane=\"1\" offset=\"\(time(offset))\" name=\"\(escape(overlayItem.title))\" start=\"\(time(sourceStart))\" duration=\"\(time(max(1, frames(overlay.duration))))\"\(sound)\n"
            }
            // Voice from the separate recorder, in place of the camera sound
            let recorder = item.externalAudio.flatMap { link in soundRefs[link.fileName].map { (ref: $0, link: link) } }
            if let recorder, piece.usesRecorder {
                let camera = Double(piece.source) / Double(rate)
                let from = max(0, camera + recorder.link.offset(at: camera))
                let volume = document.clips.first { $0.id == segment.clipID }?.volume ?? 1
                do {
                    children += "                        <asset-clip ref=\"\(recorder.ref)\" lane=\"-1\" offset=\"\(time(piece.source))\" name=\"\(escape(recorder.link.fileName))\" start=\"\(time(frames(from)))\" duration=\"\(time(piece.end - piece.start))\" audioRole=\"dialogue\"" + (abs(volume - 1) > 0.01 ? "><adjust-volume amount=\"\(decibels(volume))\"/></asset-clip>\n" : "/>\n")
                }
            }
            for clip in document.audioClips {
                guard let sound = soundRefs[clip.asset.exportName] else { continue }
                let end = min(clip.duration.map { clip.start + $0 } ?? edl.duration, edl.duration)
                let (lane, role) = clip.lane.exportRole
                // A loop is written out as its passes.
                for pass in LoopPlanner.passes(start: clip.start, end: end, sourceStart: clip.sourceStart, sourceDuration: soundLength(clip.asset.exportName) ?? 86_400, loops: clip.loops, loopStart: clip.loopStart, seam: clip.lane == .music ? seam(clip.asset.exportName) : nil) {
                    let start = frames(pass.start)
                    guard start >= piece.start, start < piece.end else { continue }
                    children += "                        <asset-clip ref=\"\(sound)\" lane=\"\(lane)\" offset=\"\(time(piece.source + start - piece.start))\" name=\"\(escape(clip.asset.title))\" start=\"\(time(frames(pass.sourceStart)))\" duration=\"\(time(max(1, frames(pass.duration))))\" audioRole=\"\(role)\">\n"
                        + "                            <adjust-volume amount=\"\(decibels(clip.volume))\"/>\n                        </asset-clip>\n"
                }
            }
            for marker in document.markers {
                let at = frames(marker.time)
                guard at >= piece.start, at < piece.end else { continue }
                children += "                        <marker start=\"\(time(piece.source + at - piece.start))\" duration=\"1/\(rate)s\" value=\"\(escape(marker.title.isEmpty ? "Kadr" : marker.title))\"/>\n"
            }
            let head = "                    <asset-clip ref=\"\(ref)\" offset=\"\(time(piece.start))\" name=\"\(escape(item.title))\" start=\"\(time(piece.source))\" duration=\"\(time(piece.end - piece.start))\"" + (piece.usesRecorder ? " srcEnable=\"video\"" : "")
            spine += children.isEmpty ? head + "/>\n" : head + ">\n" + children + "                    </asset-clip>\n"
        }

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE fcpxml>
        <fcpxml version="1.9">
            <resources>
        \(resources)    </resources>
            <library>
                <event name="Kadr">
                    <project name="\(escape(document.name))">
                        <sequence format="r1" duration="\(time(pieces.last?.end ?? 0))" tcStart="0s" tcFormat="NDF" audioLayout="stereo" audioRate="48k">
                        <spine>
        \(spine)                </spine>
                        </sequence>
                    </project>
                </event>
            </library>
        </fcpxml>

        """
    }

    /// Speed changes. A clip with a time map counts its own time from 0.
    private static func timeMap(_ segment: TimelineSegment, from: Double, to: Double) -> String {
        let part = segment.map.window(from - segment.start, to - segment.start)
        let points = part.knots.map { knot in
            "                            <timept time=\"\(Int((knot.time * 90_000).rounded()))/90000s\" value=\"\(Int((knot.source * 90_000).rounded()))/90000s\" interp=\"linear\"/>\n"
        }
        return "                        <timeMap>\n" + points.joined() + "                        </timeMap>\n"
    }

    /// Names of the files that a written project points to
    static func files(in xml: String) -> Set<String> {
        Set(xml.components(separatedBy: " src=\"").dropFirst().compactMap { part in
            let address = part.prefix { $0 != "\"" }.replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&lt;", with: "<")
                .replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&amp;", with: "&")
            return URL(string: address)?.lastPathComponent
        })
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}

extension AudioAssetRef {
    /// Name of the copy next to the recordings
    var exportName: String { "dzwiek-" + (path.split(separator: "/").last.map(String.init) ?? path) }
}

extension AudioLane {
    fileprivate var exportRole: (lane: Int, role: String) {
        switch self {
        case .narration: (-2, "dialogue")
        case .music: (-3, "music")
        case .ambient: (-4, "effects.ambience")
        case .sfx: (-5, "effects")
        }
    }
}
