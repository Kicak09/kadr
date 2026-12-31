# iPad i Windows, funkcja po funkcji

Porównanie widoków iPada (`Kadr/UI`) i wywołań `AppState`, których te widoki używają, z rozkazami Windows (`core/*.swift`) i oknem (`app/ui`).
Obie wersje mają ten sam rdzeń (model filmu, cięcia, napisy, grafiki, paczki, miks), więc różnić się mogą tylko tym, co system daje programowi, i tym, co pokazuje okno.

**Działa** = jest rozkaz i jest przycisk. **Inaczej** = ten sam skutek inną drogą. **Brak** = nie ma na Windows. **Niemożliwe** = brak odpowiednika w systemie, powód obok.

## Projekt i miejsce na dysku (`SettingsSheet`, `TopBar`)

| Co | Funkcje iPada → rozkazy Windows | Stan |
| --- | --- | --- |
| Lista filmów, nowy, otwórz, kopia, nazwa, usuń | `newProject` `openProject` `duplicateProject` `deleteProject` `reloadProjects` → te same, `renameProject` | Działa |
| Plik `.kadrfilm` | `saveAsFile` `openFile` → `saveAsFile` `open` | Działa |
| Wersje z poprzednich dni | `store.versions` `openVersion` → `versions` `openVersion` | Działa |
| Miejsce: nieużywane, cofanie, gotowe filmy, przygotowane dźwięki, wersje, uszkodzone | `storageUse` `deleteUnusedFiles` `forgetUndo` `deleteExports` `deleteVoices` `deleteVersions` `deleteDamaged` → `storage` `clean` | Działa |
| Zbędne słowa, model mowy, licencje, skróty | `edit` → `fillers` `deleteModel` | Działa |
| Wybór z trzech modeli mowy | `whisperModel` | Inaczej: na Windows jest jeden model (Parakeet), nie ma z czego wybierać |
| Dziennik do zgłoszenia problemu | `writeScan` → `journal` | Działa |
| Samosprawdzenie „Skan” z listą kroków | `SelfCheck`, `Guide` → `scan` | Działa: te same kroki i lista „Co wypróbować”, a dodatkowo sprawdzenie, czy karta graficzna czyta i zapisuje HEVC, oraz próba tłumaczenia |
| Format filmu | `setFormat` → `format` | Działa |

## Oś czasu i narzędzia (`MultiTrackTimelineView`, `TransportBar`, `DeskBars`, `ElementActions`)

| Co | Funkcje iPada → rozkazy Windows | Stan |
| --- | --- | --- |
| Dodawanie nagrań, zdjęć, dźwięków, napisów | `importFiles` `importTranscript` `importNarration` → te same | Działa |
| Wybór z aplikacji Zdjęcia | `importPhotos` | Niemożliwe: Windows nie ma takiej biblioteki dla programów; pliki wybiera się z dysku albo przeciąga |
| Podziel, utnij przed, utnij po, usuń, przenieś ujęcie | `splitAtPlayhead` `trimHere` `trimToPlayhead` `deleteSelection` `moveClip` → `split` `trimHere` `trimToPlayhead` `delete` `moveClip` | Działa |
| Kopiuj, wszystko w tym miejscu, wklej, na znacznikach, wygląd, powiel, przenieś tu | `copySelection` `copyEverythingHere` `paste` `pasteAtMarkers` `pasteLook` `duplicateSelection` `moveSelectionHere` → `copy` `paste` `pasteAtMarkers` `pasteLook` `duplicate` `moveHere` | Działa |
| Kilka elementów: wszystko, od tego miejsca, przenieś, kopiuj, wygląd, usuń | `beginPicking` `pickEverything` `pickFromHere` `movePickedHere` `copyPicked` `givePickedLook` `deletePicked` → `pick` `pickEverything` `pickFromHere` `movePickedHere` `copy` `givePickedLook` `delete` | Działa |
| Dłużej, krócej, do końca ujęcia lub filmu, ten wygląd dla podobnych | `lengthenSelection` `stretchSelection` `giveLookToAlike` → `lengthen` `stretch` `giveLookToAlike` | Działa |
| Znaczniki i skok do nich, poprzednie i następne cięcie | `addMarker` `places` `jumpToCut` → `marker` `desk.places` `jump` | Działa |
| Ścieżki: ukryj, wycisz, słuchaj tylko tej, zablokuj | `toggleLane` `listenOnly` `toggleLock` → `toggleLane` `solo` `toggleLock` | Działa |
| Druga kamera | `addCamera` `showCamera` → te same | Działa |
| Stopklatka, zapis klatki | `freezeFrame` `saveFrame` → te same | Działa |
| Przywrócenie wyciętego kawałka z menu przy czerwonym nacięciu | `pause(atJoint:)` `restorePause` `cutPause` → `seam` `spokenPause` `cutWordsHere` | Działa, także na stronie Tekst |
| Klawisze | jak na iPadzie: spacja, J K L, strzałki, S, Q, W, X, M, Ctrl + C, V, Shift + V, A, Z, E, 1–5 | Działa |

## Podgląd (`CanvasLayer`, `BeforeAfterCompareView`, `CropSheet`)

| Co | Funkcje iPada → rozkazy Windows | Stan |
| --- | --- | --- |
| Zaznaczanie, przesuwanie, skala, obrót w podglądzie | `tapCanvas` `placeSelection` → `tapCanvas` `transform` | Działa |
| Porównanie przed i po, oryginał pod palcem | `setCompareSplit` `setShowsOriginal` → `compare` `original` | Działa |
| Kadrowanie, obrót o 90°, odbicie, pola aplikacji | `applyCrop` `turnSelection` `mirrorSelection` → `crop` `turn` `mirror` `safeZones` | Działa |
| Klatki kluczowe, krycie, stałe tempo | `editTransform` `seekToKey` → `toggleKey` `seekKey` `linearKeys` | Działa |
| Ruch kamery | `applyCameraMove` → `cameraMove` | Działa |
| Punkt, do którego prowadzi linia od tytułu | `style.leader` → `leader`, `change` | Działa |

## Ujęcie i nakładka (`InspectorPanelView`, `ShotSections`, `SpeedSection`, `CutoutSection`, `TrackingViews`, `EffectSections`)

| Co | Funkcje iPada → rozkazy Windows | Stan |
| --- | --- | --- |
| Zamiana ujęcia, zamiana nakładki | `replaceClip` `replaceInsert` → te same | Działa |
| Fragment nagrania, końce co klatkę | `slip` `slipInsert` `stepEdge` `stepInsertEdge` `stepSound` → `slipShot` `stepEdge` | Działa |
| Prędkość, przebieg prędkości | `setSpeed` `setOverlaySpeed` → `speedOf` `overlaySpeed` | Działa |
| Kolor ujęcia, sąsiednie, wybrane, całe nagranie, ujęcie pod nakładką, wykres jasności | `matchColor` `otherShots` → `matchColor` `matchShot` `sameRecording` `matchInsert`; wykres z `pixels` | Działa |
| Osoba bez tła, zielony ekran, tło, tekst za osobą, rozmycie za osobą | `cutout` `detectScreenColor` → `cutout` `screenColor` | Inaczej: maskę liczy MediaPipe Selfie Multiclass, na zdjęciach U²-Net p; na iPadzie Vision |
| Przyklejenie do obiektu, kadr za osobą, stabilizacja | `chooseObject` `track` `autoReframe` `stabilize` → te same, `reframe` | Inaczej: efekt może też położyć się na samym obiekcie („Zakryj wskazany obiekt”), czego iPad nie ma; własny filtr korelacyjny, BlazeFace i YOLOX nano; na iPadzie Vision |
| Układ dla wszystkich, na wierzch, pod spód, przez cały film, tylko światło, tylko ciemne | `useLayout` `reorder` `blend` → `layoutForAll` `reorder` `fillFilm` `change` | Działa |
| Animacja elementu i jej podgląd | `playElement` → `playElement` | Działa |
| Efekty na chwilę: rodzaj, miejsce, siła, powiększenie, osoba bez efektu | `addEffect` `setEffect` → `addEffect` `effectArea` `change` | Działa |
| Źródło zdjęcia lub filmu | `setSource` `signSource` `exportSourceList` → `source` `signSource` `sourceList` | Działa |

## Tytuły, napisy i tekst (`CaptionsTabView`, `TextDesk`, `TranscriptCutEditorView`, `TranslationRow`)

| Co | Funkcje iPada → rozkazy Windows | Stan |
| --- | --- | --- |
| Tytuł, dalsze wiersze mniejsze, lista, kolejne wiersze, linia, liczba od zera, rozmycie pod tytułem, usuń napisy pod nim | `addTitle` `blurBelow` `hideWords` → `addTitle` `smallerSecond` `leader` `blurBelow` `hideUnderTitle` `change` | Działa |
| Słowa na kartce lub kształcie | `writeOn` → `writeOn` | Działa |
| Rozpoznawanie mowy | `transcribe` `captionNarration` → te same | Inaczej: Parakeet przez sherpa-onnx, na iPadzie Whisper |
| Cięcie po tekście, ukrywanie, wyróżnianie, poprawianie, popraw wszędzie, przesuwanie granic słowa | `cutWords` `hideWords` `emphasize` `rewrite` `replaceEverywhere` `nudge` → te same | Działa |
| Pauzy, wypełniacze, powtórki, nakładka na zdanie, rozdział, na początek | `applyPauses` `cutFillers` `keepTakes` `cover` `addChapter` `putFirst` → `applyPauses` `cutFillers` `keepTakes` `cover` `chapterFrom` `putFirst` | Działa |
| Styl napisów, ukryte napisy, własna czcionka | `binding` `importFonts` → `change` `showHidden` `importFonts` | Działa |
| Liczba miejsc przed „popraw wszędzie” | `occurrences` → okno liczy samo | Działa: po poprawieniu słowa liczba jest na przycisku |
| Tłumaczenie napisów na sześć języków | `saveTranslation`, Apple Translation → `translate` | Inaczej: na iPadzie tłumaczy system, na Windows silnik i modele Firefox Translations, na komputerze i od razu bez internetu. Na inne języki niż angielski idzie przez angielski |

## Dźwięk (`AudioTabView`, `SoundBrowser`)

| Co | Funkcje iPada → rozkazy Windows | Stan |
| --- | --- | --- |
| Biblioteka, ulubione, własne dźwięki, słuchanie pod filmem | `listen` `tryUnderVoice` `toggleFavorite` `addSound` `delete` → te same, `favorite` `deleteSound` | Działa |
| Głos kamery, rejestratora i lektora osobno, wszystkie suwaki | `voice.choose` `voice.set` → `voiceKindPreset` `voiceKindValue` | Działa |
| Odseparowanie głosu od hałasu | `VoiceIsolator` → `voiceKindValue` (`isolation`) | Inaczej: na iPadzie część systemu Apple, na Windows model DPDFNet. Ten sam suwak i to samo miejsce w obróbce głosu |
| Dźwięk z zewnętrznego mikrofonu, ręczna korekta, brakujący plik | `importExternalAudio` `relinkSound` → `externalAudio` `externalOffset` `removeExternal` `relinkSound` | Działa |
| Ściszanie muzyki, ściszanie rozmówcy pod lektorem, odległość muzyki od głosu | `ducking` `distanceToVoice` → `change`, `desk.beds` | Działa |
| Głośność w wybranym miejscu | `addVolumeChange` → `volumeChange` | Działa |
| Głośność całego filmu, ostrzeżenie o przesterowaniu | `measureLoudness` `watchMix` → `loudness` `watchMix` | Działa |
| Automatyczne odgłosy, rytm muzyki | `sfx` `detectBeats` → `change` `beats` `strongBeats` | Działa |
| Lektor z tekstem do czytania | `toggleRecording` → `record` `script` | Działa |

## Ruch, kolor, style (`MotionTabView`, `ColorFilmTabView`, `ColorWheelsView`)

| Co | Funkcje iPada → rozkazy Windows | Stan |
| --- | --- | --- |
| Zbliżenia, sprężyna, krzywa prędkości, przejścia, z czerni i do czerni | `motion` `ends` → `change` `transitionAll` | Działa |
| Korekcja, koła, jeden kolor, film, tabela .cube, propozycja filtra, własny filtr | `analyzeLook` `importLUT` `saveLook` → `autoLook` `importLUT` `saveLook` | Działa |
| Okno z oceną sześciu kadrów i wyborem siły propozycji | `AutoLookSheet` | Inaczej: propozycja wchodzi od razu, a siłę zmienia suwak „Siła filtra” |
| Style: użyj, zapisz, wczytaj, wyślij, usuń | `applyRecipe` `saveRecipe` `importRecipe` `exportRecipe` `deleteRecipe` → `applyStyle` `saveStyle` `importStyle` `exportStyle` `deleteStyle` | Działa |

## Grafiki, paczki, szablony, wykresy, pisanie

| Co | Funkcje iPada → rozkazy Windows | Stan |
| --- | --- | --- |
| Dodaj, zamień, ruchome, szukaj, usuń kilka, przywróć | `addGraphic` `replaceGraphic` `removeGraphics` `undoRemoval` `restoreGraphics` → te same | Działa |
| Filtr grafik według stylu rysunku | `panels.graphicLook` | Działa: lista „Styl rysunku” |
| Użyte w filmie: jeszcze raz, na znacznikach, pokaż, zapisz | `put` `find` `saveTemplate` → `putUsed` `findUsed` `saveUsed` | Działa |
| Kolory grafik, moje kolory, dopasowanie do filmu | `colors` `toggleOwnColor` `matchSelectionToFilm` `matchEverything` → `colorPart` `originalColors` `ownColor` `matchToFilm` `matchEverything` `matchesFilm` | Działa |
| Paczki: wczytaj, usuń ze skutkami, przywróć, moja paczka do pliku, zmień nazwę, usuń własne | `importPacks` `consequences` `deletePack` `restorePacks` `exportOwnPack` `changeOwn` → te same | Działa |
| Szablony filmów | `newFilm` `applyTemplate` `saveFilmTemplate` `setWhole` `moveTemplateShot` → `newFromTemplate` `applyTemplate` `saveTemplate` `wholeShot` `moveShot` | Działa |
| Wykresy i schematy | `editChart` `typeChart` `turnChart` `shapeChart` `playChart` → `chart` `chartNumber` `turnChart` `shapeChart` `playChart` | Działa |
| Pisanie piórem, tablica | `beginInk` `editInk` `changeInk` `playInk` → te same | Działa |

## Rolki i eksport (`HighlightsView`, `ReelTemplateBuilderView`, `ExportSheet`)

| Co | Funkcje iPada → rozkazy Windows | Stan |
| --- | --- | --- |
| Rolki z długiego nagrania | `findHighlights` `createReels` `proposeReel` → `findReels` `createReels` `reelFrom` | Działa |
| Rolka krok po kroku | `importFiles(to: .slot)` `buildReel` → `slotFiles` `buildReel` | Działa |
| Eksport MP4 1080p i 4K, kilka filmów, SRT, VTT, −14 LUFS, opis, rozdziały, lista źródeł PDF | `exportVideo` `exportProjects` `exportText` → `export` `exportFilms` `exportText` | Działa |
| HEVC i ProRes 422 | `ExportSettings.Codec` → `export` (`codec`) | Działa: HEVC zapisuje karta graficzna, a gdy nie umie albo jej sterownik zawiedzie, procesor (Kvazaar). ProRes zapisuje FFmpeg, z dźwiękiem 24 bity bez kompresji |
| Poprawiony sam dźwięk bez ruszania obrazu | `exportPassthrough` → `swapSound` | Działa: obraz jest kopiowany bit po bicie do pliku MOV. Warstwa Dolby Vision nie przechodzi, zostaje HDR (HLG) pod nią |
| Projekt dla Final Cut i DaVinci (`.fcpxml`) | `exportText("fcpxml")` → `exportText` | Działa: nagrania są podane jako `file:///C:/…` |
| Zapis w Zdjęciach | `storeInPhotos` `storeAllInPhotos` | Inaczej: każdy gotowy film sam trafia do folderu Kadr w folderze Wideo, a klatka do folderu Kadr w Obrazach |
| Panele przesuwane, chowane i przywracane jednym przyciskiem | `DeskLayout`, `DeskBorders` → `app/ui/layout.jsx` | Działa tak samo; na iPadzie w pionie zmienia się też wysokość i podział obu paneli |

## Co zostaje otwarte

1. Nagrania, których okno nie odtworzy (HEVC bez dekodera w karcie, ProRes, AVI, MXF), Kadr przy dodawaniu zamienia na własną kopię w AV1 z 10 bitami i HDR. Trwa to chwilę, a kopia zajmuje miejsce. iPad Air M2 nie czyta AV1, więc film `.kadrfilm` z taką kopią trzeba tam połączyć z oryginalnym nagraniem. Kanał przezroczystości z ProRes 4444 nie przechodzi.
2. Zdjęcia HEIC i TIFF stają się przy dodawaniu plikami JPEG.
3. Jakość tłumaczenia i izolacji głosu jest inna niż na iPadzie, bo liczą ją inne modele.
