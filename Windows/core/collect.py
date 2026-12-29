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
        ("Najczęściej brakuje miejsca na iPadzie: zwolnij je w Projekty → Miejsce na iPadzie.", "Najczęściej brakuje miejsca na dysku: zwolnij je."), ("Na iPadzie brakuje miejsca. Zwolnij je w Projekty → Miejsce na iPadzie i", "Na dysku brakuje miejsca. Zwolnij je i"),
        (", a jego wcześniejsze wersje w: Projekty → Miejsce na iPadzie", ""), (" Wcześniejszą wersję otworzysz w: Projekty → Miejsce na iPadzie.", ""),
        ("Jeśli oryginał jest w iCloud, włącz Wi-Fi i spróbuj jeszcze raz.", "Kadr nie odczytał tego pliku. Sprawdź, czy otwiera się w innym programie."), ("włącz „Przesuwaj palcem w podglądzie”", "włącz „Przesuwaj ujęcie palcem lub myszą”"),
        ("Zdjęcie jest w aplikacji Zdjęcia.", "Klatka jest w Twoim folderze Obrazy, w folderze Kadr."), ("Włącz ją w Ustawieniach iPada → Kadr.", "Włącz ją w Ustawieniach Windows → Prywatność i zabezpieczenia → Mikrofon."), ("na tym iPadzie", "na tym komputerze"), ("na innym iPadzie", "na innym komputerze"), ("na iPadzie", "na komputerze"), ("Na iPadzie", "Na komputerze"), ("w Zdjęciach", "w folderze Kadr"), ("na iPada", "na komputer"), ("z iPada", "z komputera"),
    ]:
        wanted[words] = wanted[words].replace(old, new)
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
    for old in target.glob("*.swift"):
        if old.name not in wanted:
            old.unlink()
    for name, text in wanted.items():
        file = target / name
        if not file.exists() or file.read_text() != text:
            file.write_text(text)
    print(len(wanted), "files")


main()
