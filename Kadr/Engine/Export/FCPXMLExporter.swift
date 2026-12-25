import Foundation

/// Cut list for Final Cut Pro, DaVinci Resolve and other editors (FCPXML 1.9).
enum FCPXMLExporter {
    /// - Parameter mediaURL: location written into the file for a media file name
    static func export(_ document: ProjectDocument, mediaURL: (String) -> URL) -> String {
        let edl = document.edl
        let rate = max(1, document.frameRate)
        func frames(_ seconds: Double) -> Int { Int((seconds * Double(rate)).rounded()) }
        func time(_ frames: Int) -> String { frames == 0 ? "0s" : "\(frames)/\(rate)s" }

        let usedIDs = Set(edl.segments.map(\.mediaID)).union(document.overlays.map(\.mediaID))
        let media = document.media.values.filter { usedIDs.contains($0.id) }.sorted { $0.fileName < $1.fileName }
        var refs: [UUID: String] = [:]
        var resources = """
                <format id="r1" frameDuration="1/\(rate)s" width="\(document.aspect.canvasWidth)" height="\(document.aspect.canvasHeight)" colorSpace="1-1-1 (Rec. 709)"/>

        """
        for (index, item) in media.enumerated() {
            let id = "r\(index + 2)"
            refs[item.id] = id
            let isImage = item.kind == .image
            let length = isImage ? "0s" : time(frames(item.duration))
            let audio = item.hasAudio ? " hasAudio=\"1\" audioSources=\"1\" audioChannels=\"2\"" : ""
            resources += """
                    <asset id="\(id)" name="\(escape(item.title))" start="0s" duration="\(length)" hasVideo="1" format="r1"\(audio)>
                        <media-rep kind="original-media" src="\(escape(mediaURL(item.fileName).absoluteString))"/>
                    </asset>

            """
        }

        // FCPXML spine items touch each other: a dissolve is a separate element over the joint, so the
        // overlap is divided between both neighbours. All edges are rounded once, on the timeline.
        struct Piece { var segment: TimelineSegment; var start: Int; var end: Int; var source: Int }
        var pieces: [Piece] = []
        for segment in edl.segments {
            let start = frames(segment.start + segment.transition.duration / 2)
            if let last = pieces.indices.last { pieces[last].end = start }
            pieces.append(Piece(segment: segment, start: start, end: frames(segment.end),
                                source: segment.map.isRealTime ? frames(segment.map.source(at: segment.transition.duration / 2)) : 0))
        }
        pieces.removeAll { $0.end <= $0.start }

        var spine = ""
        for (index, piece) in pieces.enumerated() {
            let segment = piece.segment
            guard let item = document.media[segment.mediaID], let ref = refs[segment.mediaID] else { continue }
            if segment.transition.kind != .cut {
                let half = max(1, frames(segment.transition.duration / 2))
                spine += "                    <transition name=\"Cross Dissolve\" offset=\"\(time(piece.start - half))\" duration=\"\(time(half * 2))\"/>\n"
            }
            var children = segment.map.isRealTime ? "" : timeMap(segment, from: Double(piece.start) / Double(rate), to: Double(piece.end) / Double(rate))
            let isLastPiece = index == pieces.count - 1
            for overlay in document.overlays {
                let start = frames(overlay.start)
                guard start >= piece.start, start < piece.end || isLastPiece, start < pieces[pieces.count - 1].end,
                      let overlayItem = document.media[overlay.mediaID], let overlayRef = refs[overlay.mediaID] else { continue }
                // Offsets of connected clips are in the time of the parent's source.
                let offset = piece.source + start - piece.start
                let tag = overlayItem.kind == .image ? "video" : "asset-clip"
                let sourceStart = overlayItem.kind == .image ? 0 : frames(overlay.sourceStart)
                children += "                        <\(tag) ref=\"\(overlayRef)\" lane=\"1\" offset=\"\(time(offset))\" name=\"\(escape(overlayItem.title))\" start=\"\(time(sourceStart))\" duration=\"\(time(max(1, frames(overlay.duration))))\"/>\n"
            }
            for marker in document.markers {
                let at = frames(marker.time)
                guard at >= piece.start, at < piece.end else { continue }
                children += "                        <marker start=\"\(time(piece.source + at - piece.start))\" duration=\"1/\(rate)s\" value=\"\(escape(marker.title.isEmpty ? "Kadr" : marker.title))\"/>\n"
            }
            let head = "                    <asset-clip ref=\"\(ref)\" offset=\"\(time(piece.start))\" name=\"\(escape(item.title))\" start=\"\(time(piece.source))\" duration=\"\(time(piece.end - piece.start))\""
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

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}
