#!/usr/bin/env python3
"""Copies the shared Swift sources of the iPad app into one folder for the WebAssembly build.

Nothing is changed but the imports of Apple frameworks, which Shims/ replaces. A few files hold a type that is
shared next to a view that is not: from those only the named declarations are taken.
"""
import pathlib, re, sys

root = pathlib.Path(__file__).resolve().parents[2]
target = pathlib.Path(sys.argv[1])

WHOLE = """
Kadr/Models/*.swift
Kadr/Engine/Animation/*.swift
Kadr/Engine/ColorAnalysis/*.swift
Kadr/Engine/Timeline/*.swift
Kadr/Engine/Transcript/*.swift
Kadr/Engine/Audio/*.swift
Kadr/Engine/Packs/*.swift
Kadr/Engine/Typography/*.swift
Kadr/Engine/Metal/*.swift
Kadr/Engine/Export/*.swift
Kadr/Engine/Vision/*.swift
Kadr/Engine/Diagnostics/*.swift
Kadr/App/AppState*.swift
Kadr/App/InkSession.swift
Kadr/UI/Localization/L10n.swift
Kadr/UI/Timeline/TimelineLayout.swift
""".split()

# Replaced by files in this folder, or not there yet.
LEFT_OUT = """
DiagnosticLog AppUpdate MediaImporter WhisperKitService AudioFileReader NarrationRecorder PassthroughRemuxer SpeechPresence VoiceIsolator
AutoReframer ObjectTracker DrawingPlayer EdgePicture FrameProcessor LookThumbnailer MetalContext WaveformScope SelfCheck SourcesPDF VideoExporter
""".split()

# file: only these declarations are taken
PARTS = {
    "Kadr/Engine/Audio/AudioFileReader.swift": ["actor AudioAnalyzer"],
    "Kadr/Engine/Metal/MetalContext.swift": ["struct Unchecked", "final class TexturePool"],
    "Kadr/Engine/Export/VideoExporter.swift": ["struct ExportSettings", "final class MasterLimiter"],
    "Kadr/Engine/Diagnostics/DiagnosticLog.swift": ["final class DiagnosticLog", "final class RenderMeter"],
    "Kadr/App/DiagnosticMonitor.swift": ["enum Guide"],
    "Kadr/UI/Timeline/DeskBars.swift": ["extension TimelineLane"],
    # A view around them stays behind: its name becomes an empty shell.
    "Kadr/UI/Timeline/HighlightsView.swift": ["ReelPageView:enum Mode", "HighlightsView:enum Length"],
    "Kadr/UI/Timeline/TranscriptCutEditorView.swift": ["TranscriptCutEditorView:enum Tool"],
    "Kadr/Engine/Export/SelfCheck.swift": ["SelfCheck:struct Result"],
}

# file: everything but these declarations
WITHOUT = {
    "FontLibraryManager.swift": ["final class FontLibraryManager"],
    "CompositionBuilder.swift": ["actor MediaAssetCache", "enum FilmSampler", "extension FilmSampler", "static func videoComposition"],
    "PersonSegmenter.swift": ["final class PersonSegmenter"],
    "AppState+Templates.swift": ["private static func placeholder"],
}

APPLE = ("AVFoundation AudioToolbox CoreGraphics CoreImage CoreText CoreTransferable CoreVideo ImageIO Metal MetalKit PhotosUI Photos "
         "QuartzCore SwiftUI UIKit UniformTypeIdentifiers VideoToolbox Vision SoundAnalysis PDFKit WhisperKit simd").split()
imports = re.compile(r"^(@preconcurrency )?import (%s)\b.*$" % "|".join(APPLE), re.M)


def declaration(text, head):
    """The declaration that begins with `head`, with the comments and attributes above it."""
    start = re.search(r"^[ \t]*" + re.escape(head) + r"\b", text, re.M)
    if not start:
        sys.exit(f"{head}: not found")
    begin = start.start()
    while True:
        previous = text.rfind("\n", 0, begin - 1) + 1
        line = text[previous:begin].strip()
        if begin and (line.startswith("///") or line.startswith("@")):
            begin = previous
        else:
            break
    depth, index = 0, text.index("{", start.start())
    while True:
        depth += {"{": 1, "}": -1}.get(text[index], 0)
        index += 1
        if not depth:
            return text[begin:index] + "\n"


def part(text, head):
    shell, _, inner = head.rpartition(":")
    return f"enum {shell} {{\n{declaration(text, inner)}}}\n" if shell else declaration(text, inner)


def main():
    target.mkdir(parents=True, exist_ok=True)
    wanted = {}
    for pattern in WHOLE:
        found = sorted(root.glob(pattern))
        if not found:
            sys.exit(f"{pattern}: no file")
        for file in found:
            if file.stem not in LEFT_OUT:
                wanted[file.name] = imports.sub(lambda found: "import KadrHost" if "MetalKit" in found[0] else "import Foundation", file.read_text())
    for name, heads in WITHOUT.items():
        for head in heads:
            wanted[name] = wanted[name].replace(declaration(wanted[name], head), "")
    for name, heads in PARTS.items():
        text = (root / name).read_text()
        wanted["Part-" + pathlib.Path(name).name] = "import Foundation\n\n" + "\n".join(part(text, head) for head in heads)
    for file in sorted((root / "Windows/core").rglob("*.swift")):
        if file.name in wanted:
            sys.exit(f"{file.name}: twice")
        wanted[file.name] = file.read_text()
    # The library for WebAssembly refuses to write a file at once; Shims/System.swift does it.
    for name in wanted:
        wanted[name] = wanted[name].replace("options: .atomic)", "isWhole: true)").replace("atomically: true", "atomically: false")
    # The same words, but for a computer
    words = "L10n.swift"
    for old, new in [
        ("Trwa kilka minut, zależnie od iPada i filmu.", "Trwa kilka minut, zależnie od komputera i filmu."), ("Obraz (Metal)", "Karta graficzna"), ("Niedostępne na tym iPadzie", "Niedostępne na tym komputerze"),
        ("Najczęściej brakuje miejsca na iPadzie: zwolnij je w Projekty → Miejsce na iPadzie.", "Najczęściej brakuje miejsca na dysku: zwolnij je."), ("Na iPadzie brakuje miejsca. Zwolnij je w Projekty → Miejsce na iPadzie i", "Na dysku brakuje miejsca. Zwolnij je i"),
        (", a jego wcześniejsze wersje w: Projekty → Miejsce na iPadzie", ""), (" Wcześniejszą wersję otworzysz w: Projekty → Miejsce na iPadzie.", ""),
        ("Jeśli oryginał jest w iCloud, włącz Wi-Fi i spróbuj jeszcze raz.", "Kadr nie odczytał tego pliku. Sprawdź, czy otwiera się w innym programie."), ("włącz „Przesuwaj palcem w podglądzie”", "włącz „Przesuwaj ujęcie palcem lub myszą”"),
        ("Zdjęcie jest w aplikacji Zdjęcia.", "Klatka jest w Twoim folderze Obrazy, w folderze Kadr."), ("Włącz ją w Ustawieniach iPada → Kadr.", "Włącz ją w Ustawieniach Windows → Prywatność i zabezpieczenia → Mikrofon."), ("gdy iPad zamknął Kadr", "gdy Kadr się zamknął"), ("na tym iPadzie", "na tym komputerze"), ("na innym iPadzie", "na innym komputerze"), ("na iPadzie", "na komputerze"), ("Na iPadzie", "Na komputerze"), ("w Zdjęciach", "w folderze Kadr"), ("na iPada", "na komputer"), ("z iPada", "z komputera"),
    ]:
        wanted[words] = wanted[words].replace(old, new)
    # Here an export ends without a word to anybody: the power goes, or the graphics card does. So it is written down when it begins, and goes on with the next start, twice at most.
    for old, new in [
        ("            self.exportsLeft = WaitingExport(films: films[index...].map(\\.id), settings: settings)\n", "            self.exportsLeft = WaitingExport(films: films[index...].map(\\.id), settings: settings)\n            self.keepExportsLeft()\n"),
        ("        defer { (exportsLeft, exportFiles) = (nil, []) }\n        var isAgain", "        defer { (exportsLeft, exportFiles) = (nil, []); keepExportsLeft(); UserDefaults.standard.removeObject(forKey: \"exports.again\") }\n        var isAgain"),
        ("        isAway = false\n        UserDefaults.standard.removeObject(forKey: WaitingExport.key)", "        isAway = false\n        keepExportsLeft()"),
        ("        guard let waiting = try? JSONDecoder().decode(WaitingExport.self, from: data) else { return }\n", "        let turn = UserDefaults.standard.integer(forKey: \"exports.again\")\n        guard turn < 2, let waiting = try? JSONDecoder().decode(WaitingExport.self, from: data) else { UserDefaults.standard.removeObject(forKey: \"exports.again\"); return }\n        UserDefaults.standard.set(turn + 1, forKey: \"exports.again\")\n"),
    ]:
        assert wanted["AppState.swift"].count(old) == 1, old
        wanted["AppState.swift"] = wanted["AppState.swift"].replace(old, new)
    # Known sounds are read without a pause, and those lie on the stack one upon another, see MediaAssetCache.
    old = "        for span in voiceSpans where span.volume > 0 {\n"
    assert wanted["CompositionBuilder.swift"].count(old) == 1
    wanted["CompositionBuilder.swift"] = wanted["CompositionBuilder.swift"].replace(old, old + "            await Task.yield()\n")
    # A lost recording that comes back under its old name leaves the film as it was, so the window has to be told.
    old = "                document.media[id] = item\n            }\n            self.rebuildPreview()\n"
    assert wanted["AppState.swift"].count(old) == 1
    wanted["AppState.swift"] = wanted["AppState.swift"].replace(old, old + "            Session.shared.touchAll()\n")
    # The reasons of this computer are written for people already.
    assert wanted[words].count("if error is KadrError { return error.localizedDescription }") == 1
    wanted[words] = wanted[words].replace("if error is KadrError { return error.localizedDescription }", "if error is KadrError || error is Host.Failure { return error.localizedDescription }")
    # Files that the window has brought are moved and not copied: a film can be larger than what is free.
    folders = "AppFolders.swift"
    copying = "try FileManager.default.copyItem(at: source, to: target)"
    assert copying in wanted[folders]
    wanted[folders] = wanted[folders].replace(copying, 'if source.path.hasPrefix("/tmp/Import/") { try FileManager.default.moveItem(at: source, to: target) } else { ' + copying + " }")
    # Windows reads two more kinds of sound than the iPad.
    sounds, known = "AudioLibraryManager.swift", '"caf", "flac"]'
    assert wanted[sounds].count(known) == 1
    wanted[sounds] = wanted[sounds].replace(known, '"caf", "flac", "ogg", "opus"]')
    # A picture is read while the film goes on, so "not there" can also mean "not yet": that must not be remembered.
    for old, new in [("guard let picture = MovingPicture(data), let rest = Self.pixels(of: data) else { return (Drawing(), 1) }",
                      "guard let picture = MovingPicture(data) else { return (Drawing(), 1) }\n            guard let rest = Self.pixels(of: data) else { return nil }"),
                     ("let part = parts[number]\n", "let part = parts[number]\n        if !part.data.isEmpty, Self.pixels(of: part.data) == nil { return nil }\n")]:
        assert wanted["RenderStore.swift"].count(old) == 1, old
        wanted["RenderStore.swift"] = wanted["RenderStore.swift"].replace(old, new)
    # Whole numbers have 32 bits here, a checksum uses all of them.
    old = "(Int(checksum(file.data)), 4)"
    assert wanted["ZipArchive.swift"].count(old) == 1
    wanted["ZipArchive.swift"] = wanted["ZipArchive.swift"].replace(old, "(Int(truncatingIfNeeded: checksum(file.data)), 4)")
    # Recordings are larger than what a whole number holds here, one alone or all of a film together.
    asked = "(try? FileManager.default.attributesOfItem(atPath: %s.path))?[.size] as? Int"
    for name, changes in {
        "ProjectStore.swift": [("    var bytes = 0\n", "    var bytes: Int64 = 0\n"), ("        var size: Int\n", "        var size: Int64\n"), ("func size(of names: Set<String>) -> Int {", "func size(of names: Set<String>) -> Int64 {"),
                               ("private func stamp(_ file: URL) -> (size: Int, changed: Date)? {", "private func stamp(_ file: URL) -> (size: Int64, changed: Date)? {"),
                               ("let values = try? FileManager.default.attributesOfItem(atPath: file.path), let size = values[.size] as? Int, let date = values[.modificationDate] as? Date", "let (size, date) = FileManager.default.sizeAndDate(of: file)")],
        "AppState.swift": [("        var unused: Int?\n", "        var unused: Int64?\n"), ("        var versions = 0\n", "        var versions: Int64 = 0\n"), ("        var undo = 0\n", "        var undo: Int64 = 0\n"), ("        var exports = 0\n", "        var exports: Int64 = 0\n"),
                           ("        var voices = 0\n", "        var voices: Int64 = 0\n"),
                           ("static func size(of files: [URL]) -> Int { files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) } }", "static func size(of files: [URL]) -> Int64 { files.reduce(0) { $0 + (FileManager.default.sizeAndDate(of: $1)?.0 ?? 0) } }")],
        "AppFolders.swift": [("Int64(" + asked % "source" + " ?? 0)", "FileManager.default.sizeAndDate(of: source)?.0 ?? 0")],
        "Part-AudioFileReader.swift": [("        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])\n", "        let values = FileManager.default.sizeAndDate(of: url)\n"),
                                  ("\\(values?.fileSize ?? 0)|\\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)", "\\(values?.0 ?? 0)|\\(values?.1.timeIntervalSince1970 ?? 0)")],
        "FilmArchive.swift": [("        var size: Int\n", "        var size: Int64\n"), ("let size = " + asked % "url", "let size = FileManager.default.sizeAndDate(of: url)?.0"), ("files.reduce(0) { $0 + $1.entry.size }", "files.reduce(Int64(0)) { $0 + $1.entry.size }"),
                              ("contents.files.reduce(0) { $0 + max(0, $1.size) }", "contents.files.reduce(Int64(0)) { $0 + max(0, $1.size) }"), ("let known = " + asked % "wanted", "let known = FileManager.default.sizeAndDate(of: wanted)?.0"),
                              ("copy(_ size: Int, from", "copy(_ size: Int64, from"), ("done: (Int) -> Void", "done: (Int64) -> Void"), ("            done(data.count)\n", "            done(Int64(data.count))\n"), ("min(rest, piece)", "Int(min(rest, Int64(piece)))"), ("            rest -= data.count\n", "            rest -= Int64(data.count)\n")],
    }.items():
        for old, new in changes:
            assert wanted[name].count(old) == 1, f"{name}: {old}"
            wanted[name] = wanted[name].replace(old, new)
    wanted["FilmArchive.swift"] = wanted["FilmArchive.swift"].replace("        var done = 0\n", "        var done: Int64 = 0\n").replace("            var done = 0\n", "            var done: Int64 = 0\n")
    # A film in a file gets its name when it is complete, and a recording out of it too: Kadr may be ended in the middle.
    # What has an identifier for a name in Exports, or ".part" at its end, is taken away with the next start.
    for name, changes in {
        "AppState+Together.swift": [("try FilmArchive.write(film, fonts: fonts, to: url) { report($0, film.name) }",
                                     "_ = try? await Host.ask(\"pause\", [:])\n                let half = AppFolders.exports.appendingPathComponent(UUID().uuidString).appendingPathExtension(FilmArchive.fileExtension)\n"
                                     "                try await FilmArchive.write(film, fonts: fonts, to: half) { report($0, film.name) }\n"
                                     "                try? FileManager.default.removeItem(at: url)\n                try FileManager.default.moveItem(at: half, to: url)"),
                                    # One thread does everything here: between two pieces the window gets its turn, and "Przerwij" is heard.
                                    ("return try FilmArchive.read(url)", "_ = try? await Host.ask(\"pause\", [:])\n                return try await FilmArchive.read(url)")],
        "FilmArchive.swift": [("guard FileManager.default.createFile(atPath: place.path, contents: nil) else { throw CocoaError(.fileWriteNoPermission) }\n                made.append(place)\n                let target = try FileHandle(forWritingTo: place)\n                defer { try? target.close() }\n",
                               "let half = place.appendingPathExtension(\"part\")\n                guard FileManager.default.createFile(atPath: half.path, contents: nil) else { throw CocoaError(.fileWriteNoPermission) }\n                made += [half, place]\n                let target = try FileHandle(forWritingTo: half)\n"),
                              ("try copy(file.size, from: source, to: target) { done += $0; progress(Double(done) / total) }\n", "do { defer { try? target.close() }; try copy(file.size, from: source, to: target) { done += $0; progress(Double(done) / total) } }\n                try FileManager.default.moveItem(at: half, to: place)\n"),
                              ("progress: (Double) -> Void = { _ in }) throws {", "progress: (Double) -> Void = { _ in }) async throws {"), ("progress: (Double) -> Void = { _ in }) throws -> ProjectDocument {", "progress: (Double) -> Void = { _ in }) async throws -> ProjectDocument {"),
                              ("try copy(entry.size, from: handle, to: target)", "try await copy(entry.size, from: (source, handle), to: (url, target))"), ("try copy(file.size, from: source, to: target)", "try await copy(file.size, from: (url, source), to: (half, target))"),
                              ("from source: FileHandle, to target: FileHandle, done: (Int64) -> Void) throws {", "from source: (url: URL, handle: FileHandle), to target: (url: URL, handle: FileHandle), done: (Int64) -> Void) async throws {"),
                              # The disk copies by itself; through this memory a film of ten gigabytes would take a quarter of an hour.
                              ("            let data = try source.read(upToCount: Int(min(rest, Int64(piece)))) ?? Data()\n            guard !data.isEmpty else { throw Failure.damaged }\n            try target.write(contentsOf: data)\n            rest -= Int64(data.count)\n            done(Int64(data.count))\n",
                               "            let (at, toAt, part) = (try source.handle.offset(), try target.handle.offset(), min(rest, 64 << 20))\n"
                               "            guard let size = FileManager.default.sizeAndDate(of: source.url)?.0, Int64(at) + part <= size else { throw Failure.damaged }\n"
                               "            _ = try await Host.ask(\"splice\", [\"from\": source.url.path, \"at\": Double(at), \"size\": Double(part), \"to\": target.url.path, \"toAt\": Double(toAt)])\n"
                               "            try source.handle.seek(toOffset: at + UInt64(part))\n            try target.handle.seek(toOffset: toAt + UInt64(part))\n            rest -= part\n            done(part)\n")],
    }.items():
        for old, new in changes:
            assert wanted[name].count(old) == 1, f"{name}: {old}"
            wanted[name] = wanted[name].replace(old, new)
    # An effect can also be laid upon the thing that was outlined, instead of keeping its distance: a mosaic is there to cover something.
    for old, new in [
        ("        case attach(followsSize: Bool)\n", "        case attach(followsSize: Bool, covers: Bool = false)\n"),
        ("            case .attach(let followsSize):\n", "            case .attach(let followsSize, let covers):\n"),
        ("anchor: now, base: track.value(at: now - element.start), start:", "anchor: now, base: laid?.place ?? track.value(at: now - element.start), start:"),
        ("                let follow = ObjectPath.track(", "                let laid = covers ? self.lay(selected, on: points, box, at: now) : nil\n                let follow = ObjectPath.track("),
        ("                self.editTransform { $0 = follow }\n", "                if let laid { self.edit { $0.overlays.update(laid.clip.id) { clip in clip = laid.clip; clip.transform = follow } } } else { self.editTransform { $0 = follow } }\n"),
        ("L.Tracking.partly(covered) : L.Tracking.done, undoes: true)", "L.Tracking.partly(covered) : goal == .attach(followsSize: true, covers: true) ? \"Gotowe, efekt leży na obiekcie. Obejrzyj cały fragment, zanim wyślesz film.\" : L.Tracking.done, undoes: true)"),
    ]:
        assert wanted["AppState+Tracking.swift"].count(old) == 1, old
        wanted["AppState+Tracking.swift"] = wanted["AppState+Tracking.swift"].replace(old, new)
    # Another program has to find the recordings where they really are on this disk.
    for old, new in [("                store(FCPXMLExporter.export(film,", "                let text = FCPXMLExporter.export(film,"), ("{ URL(fileURLWithPath: \"/Kadr/Media\").appendingPathComponent($0) }, as: fileExtension)", "{ AppFolders.media.appendingPathComponent($0) }\n                do { store(String(decoding: try await Host.ask(\"realPlaces\", [\"text\": text]), as: UTF8.self), as: fileExtension) } catch { message = error.localizedDescription }")]:
        assert wanted["AppState.swift"].count(old) == 1, old
        wanted["AppState.swift"] = wanted["AppState.swift"].replace(old, new)
    # The same for the main object of a photo
    old = "let mask = PersonSegmenter.object(in: file.url)\n"
    assert wanted["RenderStore.swift"].count(old) == 1
    wanted["RenderStore.swift"] = wanted["RenderStore.swift"].replace(old, "guard let mask = PersonSegmenter.object(in: file.url) else { return nil }\n")
    for old in target.glob("*.swift"):
        if old.name not in wanted:
            old.unlink()
    for name, text in wanted.items():
        file = target / name
        if not file.exists() or file.read_text() != text:
            file.write_text(text)
    print(len(wanted), "files")


main()
