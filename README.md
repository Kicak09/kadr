# Kadr

Prywatne studio montażu i napisów na iPada. Reels, Shorts, TikTok i YouTube. Działa offline: bez kont, kluczy API i telemetrii. Sieć jest potrzebna raz, do pobrania modelu mowy WhisperKit.

Swift 6, SwiftUI, Metal, Vision, AVFoundation. Wymaga iPadOS 17 lub nowszego. Projektowane pod iPad Air M2 (8 GB) i materiał z iPhone'a 13.

## Pobierz

**[Kadr.ipa](https://github.com/Kicak09/kadr/releases/latest/download/Kadr.ipa)**: zawsze najnowsza sprawdzona wersja. Instalacja: punkty 3 i 4 poniżej.

## Jak zbudować .ipa bez Maca

1. Na GitHubie otwórz **Actions → Build Unsigned IPA → Run workflow**.
2. Po zakończeniu pobierz artefakt **Kadr-ipa** i rozpakuj go. W środku jest `Kadr.ipa`.
3. Zainstaluj [Sideloadly](https://sideloadly.io) na Windowsie, podłącz iPada kablem, przeciągnij `Kadr.ipa` i zaloguj się swoim Apple ID.
4. Na iPadzie: **Ustawienia → Ogólne → VPN i zarządzanie urządzeniem** → zaufaj swojemu Apple ID. Włącz też **Prywatność i ochrona → Tryb dewelopera**.

Z darmowym Apple ID aplikacja działa 7 dni, potem trzeba ją wgrać ponownie. Projekty zostają, jeśli wgrywasz ją na poprzednią wersję.

> Workflow uruchamia się tylko ręcznie albo po dodaniu taga `v*`. W prywatnym repozytorium minuty macOS liczą się 10-krotnie.

## Własne zmiany z Windowsa

```bash
git clone https://github.com/Kicak09/kadr.git
```

```bash
git add -A && git commit -m "Opis zmiany" && git push
```

Na Macu: `brew install xcodegen && xcodegen generate && open Kadr.xcodeproj`.

## Pierwsza rolka

1. **Rolka → Szablon rolki**: wybierz przepis, wrzuć ujęcia na miejsca, naciśnij „Zbuduj podgląd”.
2. **Tekst**: „Generuj napisy” albo „Wgraj lub wklej”. Domyślnie dotknięcie poprawia słowo. „Usuń napis” zabiera słowo tylko z napisów, „Wytnij film” wycina je razem z obrazem i głosem, a „Zakres” robi jedno albo drugie od pierwszego do ostatniego wskazanego słowa. Paskiem nad słowami przewijasz film.
3. **Kolor**: wybierz filtr albo „Dobierz filtr sam”. Ujęcie, które odstaje, zaznacz i naciśnij „Dopasuj do sąsiedniego ujęcia”.
4. **Eksport**: HEVC, H.264 lub ProRes, 1080p lub 4K, kilka filmów naraz, napisy `.srt` / `.vtt`, lista cięć `.fcpxml`, rozdziały do opisu na YouTube. **Do publikacji** składa gotowy opis z rozdziałami, źródłami i muzyką oraz listę użytych materiałów z czasami (tekst albo PDF z linkami).
5. **Źródła**: przy wstawce, ujęciu i własnym dźwięku wpisujesz tytuł, autora, link i licencję. Kadr pamięta je przy tym samym pliku, a „Podpis źródła” dodaje napis na czas wstawki.

## Co jeszcze potrafi

- **Rolka → Z długiego nagrania**: wybiera z transkrypcji fragmenty na osobne pionowe rolki.
- **Tekst → Powtórki**: znajduje zdania powiedziane kilka razy i zostawia najlepsze ujęcie.
- **Ruch** (po zaznaczeniu klipu): tempo z krzywą, klatki kluczowe, stabilizacja, wycinanie osoby, zielony ekran, tło pod spodem.
- **Przyklej do obiektu**: tytuł lub nakładka podąża za tym, co obrysujesz palcem w podglądzie.
- **Dźwięk → Lektor**: nagrywa komentarz mikrofonem, gdy film gra bez dźwięku, albo dodaje gotowy plik.
- **Tekst → Nakładka**: wskaż pierwsze i ostatnie słowo, a wybrane zdjęcie lub film pokaże się dokładnie nad nimi.
- **Zaznaczone ujęcie lub nakładka**: inny fragment tego samego nagrania, zamiana, krawędzie co do klatki, osobna korekta koloru.
- **Kilka elementów naraz**: przytrzymaj element albo puste miejsce na osi czasu i wybierz zaznaczanie. Przesuwasz, kopiujesz i usuwasz wszystko razem.
- **Ścieżki**: dotknij nazwy ścieżki, żeby ją wyciszyć, ukryć, zablokować albo słyszeć tylko ją.
- **Druga kamera**: Kadr zrównuje nagrania po dźwięku, a kamerę przełączasz nad osią czasu, także podczas odtwarzania.
- **Efekty na chwilę**: rozmycie filmu pod napisem, zakrycie twarzy, lupa, przyciemnienie, stopklatka, początek i koniec z czerni.
- **Pojedyncze kolory**: zmiana samego drewna, skóry, zieleni albo nieba.
- **Tekst do czytania** podczas nagrywania lektora.
- **Napisy `.srt` w innym języku** (iPadOS 18, tłumaczenie na urządzeniu).
- **Kopia projektu**: cały film w jednym pliku `.kadrfilm`, na przykład do iCloud.
- **Pasek całego filmu** pod osią czasu: przeskakuje w dowolne miejsce długiego nagrania.
- **Apple Log**: Kadr sam zamienia go na zwykłe kolory.
- **Wersje z poprzednich dni**: przytrzymaj projekt na liście. Kadr trzyma siedem ostatnich dni pracy.
- **Dźwięk → Izolacja głosu**: oddziela mowę od ulicy, wentylatora i pogłosu.

W aplikacji jest 60 krótkich efektów dźwiękowych: przejścia, uderzenia, narastania i dźwięki interfejsu.

Skróty: Spacja odtwarza, `S` dzieli, `X` lub Backspace usuwa, `M` stawia znacznik, `⌘Z` / `⇧⌘Z` cofa i ponawia.
Na osi czasu palec przewija 1:1, a Apple Pencil cztery razy wolniej, klatka po klatce.

## Paczki

Paczka (`.kadrpack`) dodaje naraz szablony filmów, napisy, animowane grafiki, filtry, style, czcionki, efekty i dźwięki. Jedenaście gotowych ([lista](Packs/README.md)) jest już w aplikacji. Nową paczkę wgrasz w Kadrze: **Paczki → Wgraj paczkę** (można kilka naraz).

- **Szablon filmu** ma miejsca na ujęcia, napisy, grafiki, przejścia, styl i proporcje. Tworzy nowy film z wybranych nagrań albo nakłada się na otwarty.
- **Własne szablony:** cały film, napis, grafikę i wygląd obrazu można zapisać. Trafiają do paczki „Moje”, którą można wysłać jako plik.
- **Grafiki na co dzień**: karty, karteczki, plakietki, dymki, kształty, ramki, strzałki, zaznaczenia i kinowe przyciemnienia. Filtr „Styl” pokazuje te, które do siebie pasują: czysta biel, papier, szkło, rysunek ręczny, pastele, granat i złoto i inne.
- **Tekst na karcie**: po dodaniu karty od razu piszesz. Litery same dopasowują się do miejsca i ruszają się razem z kartą. „Zamień zaznaczoną grafikę” zmienia wygląd, a tekst zostaje.
- **Obrazki** (przedmioty, ludzie, przyroda, podróże, święta) mają osobną półkę. Przytrzymanie pokazuje podgląd w ruchu. Razem z półką codzienną jest ich ponad 800.
- **Raz zrobione, używane wiele razy**: „W tym filmie” pokazuje użyte grafiki, nakładki i tytuły z ich kolorem, ramką i animacją; dotknięcie wkleja kopię dokładnie w miejscu kursora. „Kopiuj” i „Wklej” działają też między projektami, a „Ten wygląd dla pozostałych” zmienia wszystkie podobne naraz.
- **Dłużej jednym ruchem**: „Koniec tutaj”, „Do końca ujęcia”, „Do końca filmu” albo przeciągnięcie do brzegu ekranu, gdzie oś czasu przewija się sama. Przytrzymaj element, żeby go przenieść.
- **Animacja przedmiotu:** bateria się rozładowuje albo ładuje, przełącznik przełącza, kłódka zamyka. Można ją wyłączyć, odwrócić, zapętlić, zwolnić i zatrzymać w wybranym miejscu.
- **Wejście, ruch i wyjście** całej grafiki ustawia się osobno i też można je wyłączyć.
- **Kolory z filmu:** „Dopasuj do filmu” przenosi rysunek w kolory obrazu, a cienie, biel i kolor skóry zostają. Każdy kolor grafiki można też zmienić osobno. „Dopasuj wszystkie grafiki do filmu” robi to jednym dotknięciem.
- **Okna** ustawiasz po swojemu: przeciągasz krawędzie paneli, chowasz je, stawiasz bibliotekę na całą wysokość i jednym przyciskiem wracasz do układu podstawowego.
- **Szukanie** nad lewym panelem obejmuje szablony, napisy, grafiki, filtry, efekty i dźwięki.

## Budowa kodu

| Folder | Co tam jest |
| --- | --- |
| `Kadr/Models` | Dokument projektu i przepisy. Typy wartościowe, cofanie to stos kopii. |
| `Kadr/Engine/Timeline` | Lista cięć (EDL) i kompozycja. Cięcia nie zmieniają oryginałów. |
| `Kadr/Engine/Metal` | Jeden potok obrazu dla podglądu i eksportu, więc oba wyglądają tak samo. |
| `Kadr/Engine/Audio` | Mastering głosu, ducking, pętle, synchronizacja z mikrofonem zewnętrznym. |
| `Kadr/Engine/Transcript` | WhisperKit, import napisów, dopasowanie wklejonego tekstu, pauzy. |
| `Kadr/UI` | Interfejs. Wszystkie teksty są w `UI/Localization/L10n.swift`. |

Eksport jest w SDR Rec.709. Materiał Dolby Vision / HLG jest mapowany tonalnie. Żeby zachować oryginalny Dolby Vision, użyj „Podmień tylko dźwięk w nagraniu”.

**Projekty → Sprawdź aktualizacje** pyta o nową wersję tylko po dotknięciu. „Co nowego” pochodzi z pierwszej części pliku [CHANGES.md](CHANGES.md); trzeba ją dopisać przed każdym wydaniem.

Rozpoznawanie mowy: WhisperKit i Whisper (MIT), części Hugging Face (Apache 2.0), teksty w `Kadr/Resources/Licenses` i w aplikacji: **Projekty → Licencje**.

Czcionki: SIL Open Font License, licencje w `Kadr/Resources/Fonts/Licenses`. Dźwięki: [AUDIO_SOURCES.md](AUDIO_SOURCES.md).
