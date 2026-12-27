import Foundation

// MARK: - Scan

extension AppState {
    static let notesKey = "scan.notes"

    /// Names that stay on the iPad.
    var privateNames: [String] {
        var names = projectList.map(\.name) + userRecipes.map(\.name) + [document.name]
        for item in document.media.values {
            names += [item.title, item.fileName, (item.fileName as NSString).deletingPathExtension]
            if let sound = item.externalAudio { names += [sound.fileName, (sound.fileName as NSString).deletingPathExtension] }
        }
        return names.filter { $0 != L.Project.untitled }
    }

    func note(problem text: String) { DiagnosticLog.shared.add("MESSAGE", ScanReport.redacted(text, names: privateNames)) }

    /// One text file with the journal, for the share sheet.
    func writeScan(_ results: [SelfCheck.Result]) -> URL? {
        let report = ScanReport(
            device: DiagnosticMonitor.device, project: document,
            results: results.map { "\($0.state == .passed ? "OK" : $0.state == .failed ? "FAILED" : "SKIPPED") \($0.title): \($0.detail)" },
            notes: UserDefaults.standard.string(forKey: Self.notesKey) ?? "", finished: Guide.finished,
            journal: DiagnosticLog.shared.text(), crashes: DiagnosticMonitor.shared.crashReports, privateNames: privateNames)
        let stamp = Date().formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)-\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)", locale: Locale(identifier: "en_US_POSIX"), timeZone: .current, calendar: Calendar(identifier: .gregorian)))
        let url = AppFolders.shared.appendingPathComponent("kadr-skan-\(stamp).txt")
        do {
            try Data(report.text().utf8).write(to: url, options: .atomic)
            return url
        } catch {
            message = error.localizedDescription
            return nil
        }
    }
}

// MARK: - Crop

extension AppState {
    struct CropTarget {
        var item: MediaItem
        var area: CropArea?
        /// Source seconds of the picture to show
        var time: Double
    }

    /// Without a selected picture the one under the playhead is meant.
    func beginCrop() {
        switch selection {
        case .clip, .overlay: break
        default:
            guard let piece = edl.segments.last(where: { $0.start <= preview.currentTime + 0.001 }) ?? edl.segments.first else { return }
            selection = .clip(piece.clipID)
        }
        preview.pause()
        sheet = .crop
    }

    var cropTarget: CropTarget? {
        switch selection {
        case .clip(let id):
            guard let clip = document.clips.first(where: { $0.id == id }), let item = document.media[clip.mediaID] else { return nil }
            return CropTarget(item: item, area: clip.crop, time: transformTime)
        case .overlay(let id):
            guard let clip = document.overlays.first(where: { $0.id == id }), let item = document.media[clip.mediaID] else { return nil }
            return CropTarget(item: item, area: clip.crop, time: clip.sourceStart + transformTime * clip.speed.rate)
        default: return nil
        }
    }

    func applyCrop(_ area: CropArea) {
        guard let target = cropTarget else { return }
        let crop = area.isFull ? nil : area
        let source = target.item.width / max(target.item.height, 1)
        edit { document in
            switch self.selection {
            case .clip(let id):
                let ratio = document.aspect.ratio
                document.clips.update(id) { clip in
                    clip.crop = crop
                    // The chosen part stays whole: another shape than the film's gets a backdrop.
                    if let crop { clip.fitsWholeFrame = abs(log(crop.ratio(source: source) / ratio)) > 0.02 }
                }
            case .overlay(let id): document.overlays.update(id) { $0.crop = crop }
            default: break
            }
        }
    }

    func setFormat(_ aspect: AspectPreset) {
        let old = document.aspect
        edit { document in
            document.aspect = aspect
            document.aspectIsAutomatic = nil
            // A small drawing does not stay below the buttons of a phone app.
            for index in document.overlays.indices where document.overlays[index].isGraphic == true {
                document.overlays[index].returnHome()
                refit(&document, index, from: old, to: aspect)
                guard let item = document.media[document.overlays[index].mediaID] else { continue }
                document.overlays[index].keepClear(of: aspect, item)
                document.overlays[index].keepWhole(in: aspect, item, above: document.captionsTop)
            }
            for index in document.titles.indices { document.titles[index].style.leader?.fit(aspect) }
        }
    }
}
