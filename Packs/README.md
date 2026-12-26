# Paczki do Kadru

Wszystkie paczki z tej listy są już w aplikacji. Linki przydadzą się, gdy usuniesz paczkę i chcesz ją odzyskać.

- [Notatki i ramki](https://github.com/Kicak09/kadr/raw/claude/zen-albattani-rw73gt/Packs/notatki.kadrpack): elementy pod tekst na co dzień: karty, karteczki, plakietki, dymki, listy, cytaty, ramki, kształty, strzałki i kinowe przyciemnienia, 10 czcionek
- [Analog](https://github.com/Kicak09/kadr/raw/claude/zen-albattani-rw73gt/Packs/analog.kadrpack) (28 MB): 12 filtrów filmowych, 3 style, 14 czcionek z polskimi znakami, 70 grafik o fotografii, 9 efektów świetlnych, 5 pętli lo-fi

| Paczka | Co w niej jest | Szablony | Napisy | Grafiki | Filtry | Style | Czcionki | Efekty |
|---|---|---|---|---|---|---|---|---|
| [Nauka i praca](https://github.com/Kicak09/kadr/raw/claude/zen-albattani-rw73gt/Packs/nauka.kadrpack) | strzałki, zakreślenia, kartki, numery | 2 | 13 | 70 | 4 | 3 | 7 | 2 |
| [Warsztat](https://github.com/Kicak09/kadr/raw/claude/zen-albattani-rw73gt/Packs/warsztat.kadrpack) | taśma ostrzegawcza, wskaźniki części, wymiary, iskry i dym | 2 | 13 | 73 | 4 | 2 | 8 | 3 |
| [Światło i cisza](https://github.com/Kicak09/kadr/raw/claude/zen-albattani-rw73gt/Packs/swiatlo.kadrpack) | ozdobne linie, łuki, świeca, księga, smugi światła | 2 | 13 | 75 | 4 | 3 | 7 | 4 |
| [Zima i święta](https://github.com/Kicak09/kadr/raw/claude/zen-albattani-rw73gt/Packs/zima.kadrpack) | girlanda, bombki, śnieżynki, prezenty, śnieg i lampki | 2 | 13 | 75 | 4 | 2 | 8 | 4 |
| [Technologia i AI](https://github.com/Kicak09/kadr/raw/claude/zen-albattani-rw73gt/Packs/technologia.kadrpack) | kafelki aplikacji, okna z kodem, kursor, neonowa siatka | 2 | 13 | 70 | 4 | 2 | 6 | 3 |
| [Rozmowa i podcast](https://github.com/Kicak09/kadr/raw/claude/zen-albattani-rw73gt/Packs/rozmowa.kadrpack) | podpisy osób, cytaty, fala dźwięku, mikrofon | 2 | 11 | 70 | 4 | 2 | 6 | 2 |
| [Retro i muzyka](https://github.com/Kicak09/kadr/raw/claude/zen-albattani-rw73gt/Packs/retro.kadrpack) | płyty, kasety, promienie z plakatu, taśma wideo | 2 | 13 | 70 | 4 | 2 | 8 | 3 |
| [Mocne otwarcia](https://github.com/Kicak09/kadr/raw/claude/zen-albattani-rw73gt/Packs/miniatury.kadrpack) | wielkie tytuły z obrysem, czerwone strzałki, VS, linia przed i po | 2 | 13 | 70 | 3 | 2 | 7 | 3 |
| [Podróże i przyroda](https://github.com/Kicak09/kadr/raw/claude/zen-albattani-rw73gt/Packs/podroze.kadrpack) | trasa na mapie, pinezki, kompas, stemple, deszcz | 2 | 13 | 70 | 4 | 2 | 7 | 3 |

Ponad połowa grafik ma własny ruch przedmiotu, który można wyłączyć, odwrócić i zapętlić. Każda paczka z tabeli ma zestaw cienkich linii (strzałki, zaznaczenie, znaki dobrze i źle, klamra, linia łącząca, zakreślacz), podpis osoby z rolą, listę pokazywaną po kolei, opis z linią do punktu w obrazie i cytat z autorem.

Wgrywanie: otwórz link na iPadzie, plik zapisze się w Pobranych. W Kadrze otwórz zakładkę **Paczki** i wybierz **Wgraj paczkę .kadrpack**. Można zaznaczyć kilka paczek naraz.

Paczkę buduje `scripts/build_pack.py`. Filtry i efekty są policzone w tym skrypcie, a grafiki i napisy opisują `scripts/pack_themes.py`, `scripts/pack_themes_more.py` i folder `scripts/graphics`. Czcionki pochodzą z [Google Fonts](https://github.com/google/fonts) i mają licencję OFL (jest w paczce obok każdej czcionki). Pętle to nagrania CC0 z Freesound, a ich autorzy i źródła są w `pack.json` w paczce.
