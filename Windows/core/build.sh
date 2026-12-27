#!/bin/bash
# Builds the shared Swift code of Kadr as WebAssembly: Windows/core/build.sh <root with Swift 6.1> <folder of the SDK swift-wasm-6.1-RELEASE (wasm32-unknown-wasi)> <kadr.wasm>
# Both versions have to be the same, otherwise the compiler refuses the library. SWIFTC may hold another way to start it.
set -euo pipefail
swift=$1; sdk=$2; out=$3; here=$(cd "$(dirname "$0")" && pwd); app=$here/../../Kadr
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cp "$app"/Models/*.swift "$app"/Engine/Animation/*.swift "$app"/UI/Localization/L10n.swift "$app"/UI/Timeline/TimelineLayout.swift "$app"/Engine/ColorAnalysis/*.swift \
   "$app"/Engine/Timeline/EditDecisionList.swift "$app"/Engine/Metal/CubeLUTParser.swift "$app"/Engine/Packs/{ZipArchive,AssetPack}.swift \
   "$app"/Engine/Export/{SubtitleExporter,FCPXMLExporter,FilmArchive}.swift "$app"/Engine/Transcript/{SubtitleParser,TranscriptAligner,SilenceDetector,HighlightFinder}.swift \
   "$app"/Engine/Audio/{VoiceDSP,GainCurve,AudioWaveformSync,TimeStretcher}.swift "$here"/*.swift "$work"/
sed '/^extension MediaItem/,$d' "$app"/Engine/Timeline/AppFolders.swift > "$work"/AppFolders.swift
sed -n '/enum GuideStep/,/^}/p' "$app"/Engine/Diagnostics/ScanReport.swift > "$work"/GuideStep.swift
rm "$work"/AppUpdate.swift
${SWIFTC:-$swift/usr/bin/swiftc} -target wasm32-unknown-wasi -sdk "$sdk"/WASI.sdk -resource-dir "$sdk"/swift.xctoolchain/usr/lib/swift_static -static-stdlib \
  -swift-version 5 -parse-as-library -module-name Kadr -wmo -O -Xclang-linker -mexec-model=reactor \
  -Xlinker --export=kadr_alloc -Xlinker --export=kadr_free -Xlinker --export=kadr_answer -Xlinker --export=kadr_call -Xlinker -z -Xlinker stack-size=8388608 \
  -o "$out" "$work"/*.swift
