#!/usr/bin/env python3
"""Build Kadr's library of real recordings from a hand-picked list of Freesound.org sounds.

Needs ffmpeg, numpy and a free API key (https://freesound.org/apiv2/apply/), set ONLY in the local
terminal. Never write the key to a file in this repository:

       PowerShell:   $env:FREESOUND_API_KEY = "your key"
       python scripts/fetch_cc0_audio.py

Every sound must still be licensed "Creative Commons 0" at the moment of the download, or it is
skipped. For each one the script takes the steadiest part, evens out the loudness and writes an AAC
file, its catalog.json entry and a line in AUDIO_SOURCES.md. The sources are Freesound's high quality
previews (the originals need an OAuth login). A recording replaces a synthesised sound with the same id.
"""
from __future__ import annotations

import concurrent.futures
import json
import os
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Kadr" / "Resources" / "AudioLibrary"
RATE = 48000
CACHE = Path(tempfile.gettempdir()) / "kadr-freesound"
MAX_GAIN_DB = 24.0  # quieter recordings would mostly be amplified hiss
FOLDERS = {"ambient": "Ambient", "sfx": "SFX", "music": "Music"}
# Loudness target in LUFS and the longest part to keep, in seconds.
TARGETS = {"ambient": (-22.0, 75.0), "music": (-18.0, 130.0), "sfx": (None, 6.0)}
SFX_PEAK_DB = -5.0  # short sounds have no meaningful integrated loudness
# Sounds that recipes play automatically under speech must stay short.
SHORT = {"keyboard": 1.6, "paper_rustle": 1.0, "pencil": 0.9}

# Left out on purpose, although marked CC0: covers, mashups, audible voices, and music whose authors also sell
# licences for it (risk of Content ID claims).
# kind | mood | category in the app | id in the app | Freesound id | title in the app
SELECTION = """
ambient|Spokój|Natura|forest_summer|523372|Las latem
ambient|Spokój|Natura|blackbirds|341675|Kosy o świcie
ambient|Spokój|Natura|meadow|164656|Łąka w słońcu
ambient|Spokój|Natura|warm_wind|335889|Wiatr w drzewach
ambient|Spokój|Natura|stream|197023|Leśny strumień
ambient|Spokój|Natura|brook|819768|Potok wśród kamieni
ambient|Spokój|Natura|lake|614299|Fale na jeziorze
ambient|Spokój|Natura|sea_waves|578524|Spokojne morze
ambient|Spokój|Natura|sea_dawn|518637|Morze i mewy
ambient|Spokój|Miasto|city_park|563547|Park o poranku
ambient|Spokój|Drony i pady|room_drone|854842|Ciepły dron
ambient|Spokój|Drony i pady|airy_pad|808032|Eteryczny chór
ambient|Spokój|Drony i pady|soft_pad|254856|Miękki pad
ambient|Przytulnie|Deszcz i burza|soft_rain|669484|Lekki deszcz na dachu
ambient|Przytulnie|Deszcz i burza|rain_window|648529|Deszcz na szybie
ambient|Przytulnie|Deszcz i burza|rain_indoors|832060|Pokój, deszcz za oknem
ambient|Przytulnie|Deszcz i burza|rain_greenhouse|725603|Deszcz na szklarni
ambient|Przytulnie|Deszcz i burza|rain_tent|397916|Deszcz na namiocie
ambient|Przytulnie|Deszcz i burza|storm_window|158691|Burza za uchylonym oknem
ambient|Przytulnie|Wnętrza|cafe|437461|Kawiarnia
ambient|Przytulnie|Wnętrza|restaurant|512366|Restauracja
ambient|Przytulnie|Wnętrza|fireplace|484338|Kominek
ambient|Przytulnie|Wnętrza|bonfire|563012|Ognisko
ambient|Przytulnie|Wnętrza|kitchen|512511|Kuchnia
ambient|Przytulnie|Wnętrza|kettle|234310|Czajnik na kuchence
ambient|Przytulnie|Miasto|garden_cafe|741029|Kawiarnia w ogrodzie
ambient|Ciepło i nostalgia|Natura|night_crickets|522298|Nocne świerszcze
ambient|Ciepło i nostalgia|Natura|wind_wheat|240914|Wiatr w zbożu
ambient|Ciepło i nostalgia|Wnętrza|clock|380782|Zegar w pokoju
ambient|Ciepło i nostalgia|Miasto|church_bells|411489|Dzwony w oddali
ambient|Ciepło i nostalgia|Podróż|train_inside|525058|W pociągu
ambient|Ciepło i nostalgia|Szum i taśma|vinyl|471007|Trzask winylu
ambient|Ciepło i nostalgia|Szum i taśma|tape_hiss|520162|Szum kasety
ambient|Ciepło i nostalgia|Szum i taśma|vhs|719880|Szum VHS
ambient|Ciepło i nostalgia|Szum i taśma|projector|412145|Projektor filmowy
ambient|Ciepło i nostalgia|Szum i taśma|projector_8mm|241886|Projektor 8 mm
ambient|Skupienie|Wnętrza|room_tone|565534|Cichy pokój
ambient|Skupienie|Wnętrza|library|253947|Biblioteka
ambient|Skupienie|Wnętrza|fridge|338115|Kuchnia nocą, lodówka
ambient|Skupienie|Miasto|city_night|427841|Miasto nocą, cisza
ambient|Skupienie|Podróż|car_inside|237374|W samochodzie
ambient|Skupienie|Podróż|airplane|456092|W samolocie
ambient|Pogodnie|Natura|forest|463903|Wiosenne ptaki
ambient|Pogodnie|Miasto|courtyard|240578|Podwórko rano
ambient|Pogodnie|Miasto|winter_market|457618|Jarmark świąteczny
ambient|Pogodnie|Podróż|tram_inside|582252|W tramwaju
ambient|Pogodnie|Podróż|station_hall|337107|Hala dworca
ambient|Melancholia|Deszcz i burza|rain_forest|629003|Lekki deszcz i ptaki
ambient|Melancholia|Deszcz i burza|rain_street|380651|Deszcz na ulicy
ambient|Melancholia|Natura|snow_steps|378056|Kroki na śniegu
ambient|Melancholia|Miasto|city_evening|237329|Wieczorne miasto
ambient|Melancholia|Miasto|wet_road|648786|Samochody na mokrej jezdni
ambient|Napięcie i tajemnica|Deszcz i burza|storm_far|319566|Daleka burza
ambient|Napięcie i tajemnica|Drony i pady|dark_drone|421826|Ciemny dron
music|Spokój|Pianino|soft_piano|859607|Senne pianino
music|Spokój|Pianino|calm_piano|679738|Spokojne pianino
music|Spokój|Pianino|ambient_piano|832628|Pianino i przestrzeń
music|Spokój|Pianino i gitara|piano_guitar|703138|Pianino z gitarą
music|Spokój|Gitara|calm_guitar|395037|Ciepła gitara
music|Spokój|Orkiestra|fairy_melody|342650|Klarnet i harfa
music|Spokój|Elektronika|bell_texture|664151|Dzwonki i tekstura
music|Ciepło i nostalgia|Pozytywka|music_box|676721|Pozytywka
music|Ciepło i nostalgia|Gitara|quiet_telecaster|780545|Cicha gitara elektryczna
music|Ciepło i nostalgia|Pianino|summer_night|577844|Letnia noc
music|Ciepło i nostalgia|Jazz|late_jazz|570347|Późny jazz
music|Ciepło i nostalgia|Jazz|bar_piano|583527|Pianino w barze
music|Ciepło i nostalgia|Gitara|country_waltz|541895|Walc na gitarę
music|Ciepło i nostalgia|Ukulele|quiet_ukulele|643565|Ciche ukulele
music|Ciepło i nostalgia|Elektronika|reflection|421887|Wspomnienie
music|Ciepło i nostalgia|Folk|folk_pop|735089|Folkowa gitara
music|Skupienie|Lo-fi|lofi_70|659451|Lo-fi 70 BPM
music|Skupienie|Lo-fi|lofi_guitar|673525|Lo-fi z gitarą
music|Skupienie|Lo-fi|lofi_acoustic|664145|Akustyczne lo-fi
music|Skupienie|Lo-fi|lofi_scoop|653510|Miękki beat
music|Skupienie|Lo-fi|lofi_organ|629154|Jazzowe organy
music|Skupienie|Lo-fi|sweet_guitar|720408|Słodka gitara 82 BPM
music|Skupienie|Lo-fi|easy_going|691837|Bez pośpiechu
music|Skupienie|Jazz|slow_funk|512671|Powolny jazz-funk
music|Skupienie|Jazz|soft_funk|512670|Miękki jazz-funk
music|Skupienie|Jazz|brush_upright|648744|Miotełki i kontrabas
music|Spokój|Jazz|smooth_jazz|317673|Gładki jazz
music|Spokój|Jazz|night_trumpet|730752|Trąbka i gitara nocą
music|Spokój|Jazz|acoustic_jazz|548171|Akustyczna gitara jazzowa
music|Ciepło i nostalgia|Jazz|dusty_rhodes|676586|Rhodes w deszczu
music|Ciepło i nostalgia|Jazz|lazy_piano|695992|Leniwe pianino
music|Ciepło i nostalgia|Jazz|rhodes_blues|162184|Blues na Rhodesie
music|Pogodnie|Jazz|short_trio|579700|Małe trio
music|Pogodnie|Jazz|piano_bass|652935|Pianino i kontrabas
music|Pogodnie|Jazz|jazz_band|519621|Jazzowy zespół 120 BPM
music|Pogodnie|Jazz|quick_jazz|568773|Żwawy jazz 140 BPM
music|Pogodnie|Jazz|blues_guitar|721148|Bluesowa gitara
music|Melancholia|Jazz|minor_serenity|648639|Spokój w moll
music|Napięcie i tajemnica|Jazz|noir|464923|Noir z saksofonem
music|Pogodnie|Gitara|fun_guitar|686611|Wesoła gitara
music|Pogodnie|Ukulele|ukulele|173122|Ukulele
music|Pogodnie|Pop|happy_ad|674939|Radosny pop
music|Pogodnie|Pop|cute_happy|666720|Lekko i wesoło
music|Pogodnie|Pop|almost_summer|731612|Prawie lato
music|Pogodnie|Hip-hop|happy_hiphop|655615|Pogodny hip-hop
music|Pogodnie|Rock|coffee_band|608355|Kawa 124 BPM
music|Pogodnie|Latino|cuban|619557|Kubański zespół
music|Pogodnie|Funk|retro_party|639262|Retro disco
music|Pogodnie|Funk|funk_jam|415656|Funkowe intro
music|Pogodnie|Pianino|happy_piano|621130|Pianino i bas
music|Pogodnie|Elektronika|calm_town|442911|Spokojne miasteczko
music|Melancholia|Gitara|sad_guitar|684500|Gitara i bit
music|Melancholia|Pianino|sad_song|110216|Smutne pianino
music|Melancholia|Smyczki|violin_piano|759032|Skrzypce i pianino
music|Melancholia|Smyczki|cello_guitar|167809|Wiolonczela i gitara
music|Melancholia|Filmowe|sad_movie|747623|Smutna scena
music|Wzruszenie|Filmowe|calm_score|671900|Spokojne tło filmowe
music|Wzruszenie|Filmowe|slow_cinema|384202|Powolne kino
music|Wzruszenie|Filmowe|curious|503244|Ciekawość
music|Wzruszenie|Gitara|hopeful_guitar|714392|Gitara pełna nadziei
music|Wzruszenie|Pop|hopeful_song|660453|Nadzieja
music|Napięcie i tajemnica|Filmowe|suspense|387223|Orkiestrowe napięcie
music|Napięcie i tajemnica|Filmowe|hero_score|501111|Tajemniczy bohater
music|Napięcie i tajemnica|Filmowe|thriller|418210|Zagadka
music|Napięcie i tajemnica|Filmowe|dark_strings|610534|Mroczne smyczki
music|Napięcie i tajemnica|Pianino|uncertainty|774883|Niepewność
music|Napięcie i tajemnica|Pianino|dark_piano|610640|Ciemna noc
music|Napięcie i tajemnica|Smyczki|suspicion|654843|Podejrzenie
music|Napięcie i tajemnica|Elektronika|abandoned|164272|Opuszczone pola
sfx||Biurko (foley)|keyboard|344220|Klawiatura laptopa
sfx||Biurko (foley)|typewriter|204465|Maszyna do pisania
sfx||Biurko (foley)|paper_rustle|426816|Szelest papieru
sfx||Biurko (foley)|page_turn|484909|Przewrócona strona
sfx||Biurko (foley)|pencil|335513|Szkicowanie ołówkiem
sfx||Dom (foley)|coffee_pour|553148|Nalewana kawa
sfx||Dom (foley)|match|248237|Zapałka
sfx||Dom (foley)|light_switch|423512|Włącznik światła
sfx||Dom (foley)|door|426585|Zamykane drzwi
sfx||Dom (foley)|cassette_button|477684|Przycisk magnetofonu
sfx||Kamera|shutter|338220|Migawka lustrzanki
sfx||Kamera|film_advance|637341|Migawka i naciąg filmu
sfx||Przejścia|air_whoosh|701104|Whoosh stereo
"""


def describe(key: str, ids: list[int]) -> dict[int, dict]:
    found = {}
    for start in range(0, len(ids), 40):
        query = urllib.parse.urlencode({
            "query": "", "page_size": 40, "fields": "id,name,username,license,duration,previews,url",
            "filter": "id:(" + " OR ".join(map(str, ids[start:start + 40])) + ")"})
        request = urllib.request.Request("https://freesound.org/apiv2/search/text/?" + query,
                                         headers={"Authorization": f"Token {key}", "User-Agent": "cc0-audio-fetcher/2.0"})
        with urllib.request.urlopen(request, timeout=60) as response:
            found |= {sound["id"]: sound for sound in json.load(response)["results"]}
    return found


def decode(source: Path) -> np.ndarray:
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(source), "-ac", "2", "-ar", str(RATE), "-f", "f32le", "-"],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2)


def steadiest_part(audio: np.ndarray, seconds: float) -> np.ndarray:
    """The window whose level changes least: no door slams, no handling noise, no fades."""
    step = RATE // 2
    trim = min(RATE, len(audio) // 20)  # recorders are often touched at both ends
    audio = audio[trim:len(audio) - trim]
    count = int(seconds * 2)
    blocks = len(audio) // step
    if blocks <= count:
        return audio
    level = 20 * np.log10(np.sqrt(np.mean(audio[:blocks * step].reshape(blocks, -1) ** 2, axis=1)) + 1e-6)
    peak = 20 * np.log10(np.abs(audio[:blocks * step]).reshape(blocks, -1).max(axis=1) + 1e-6)
    scores = [np.std(level[i:i + count]) + 0.15 * (peak[i:i + count].max() - np.median(level[i:i + count]))
              + 0.5 * max(0.0, np.median(level) - np.median(level[i:i + count]))  # not just the emptiest part
              for i in range(blocks - count + 1)]
    start = int(np.argmin(scores)) * step
    return audio[start:start + count * step]


def one_shot(audio: np.ndarray, seconds: float) -> np.ndarray:
    """Starts right at the attack, so the sound lands on the cut it belongs to."""
    envelope = np.abs(audio).max(axis=1)
    loud = np.flatnonzero(envelope > envelope.max() * 0.03)
    first, last = max(0, loud[0] - RATE // 200), min(len(audio), loud[-1] + RATE // 10)
    return audio[first:min(last, first + int(seconds * RATE))]


def loudness(path: Path) -> float:
    report = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(path), "-af", "apad=pad_dur=1,ebur128", "-f", "null", "-"],
                            capture_output=True, text=True).stderr
    summary = report[report.rindex("Integrated loudness"):]
    return float(summary.split("I:")[1].split()[0])


def download(sound: dict) -> None:
    target = CACHE / f"{sound['id']}.mp3"
    if target.exists():
        return
    with urllib.request.urlopen(sound["previews"]["preview-hq-mp3"], timeout=60) as response:
        data = response.read()
    partial = target.with_suffix(".part")
    partial.write_bytes(data)
    partial.rename(target)


def build(kind: str, sound: dict, target: Path) -> str:
    lufs, seconds = TARGETS[kind]
    with tempfile.TemporaryDirectory() as folder:
        part = Path(folder) / "part.wav"
        audio = decode(CACHE / f"{sound['id']}.mp3")
        if kind == "ambient":
            audio = steadiest_part(audio, seconds)
        elif kind == "sfx":
            audio = one_shot(audio, SHORT.get(target.stem, seconds))
        else:
            # Silence at the ends would be a gap in the loop.
            loud = np.flatnonzero(np.abs(audio).max(axis=1) > 0.004)
            audio = audio[loud[0]:loud[-1] + 1]
            length = int(seconds * RATE)
            if len(audio) > length:
                audio = np.array(audio[:length])
                audio[-3 * RATE:] *= np.linspace(1, 0, 3 * RATE, dtype=np.float32)[:, None] ** 1.5
        audio = np.array(audio)
        # Very short edges only: the app crossfades loops itself.
        edge_in, edge_out = (RATE // 1000, RATE // 20) if kind == "sfx" else (RATE // 100, RATE // 20)
        edge_out = min(edge_out, len(audio) // 4)
        audio[:edge_in] *= np.linspace(0, 1, edge_in, dtype=np.float32)[:, None]
        audio[-edge_out:] *= np.linspace(1, 0, edge_out, dtype=np.float32)[:, None]
        cut = "highpass=f=45," if kind == "ambient" and "drone" not in target.stem else ""
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-i", "-", "-af", cut + "anull",
                        "-c:a", "pcm_f32le", str(part)], input=audio.tobytes(), check=True)
        if lufs is None:
            measured = 20 * float(np.log10(np.abs(audio).max() + 1e-6))
            gain = SFX_PEAK_DB - measured
        else:
            measured = loudness(part)
            gain = lufs - max(measured, -65)
        if gain > MAX_GAIN_DB:
            raise ValueError(f"za cicho ({measured:.0f} dB)")
        target.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(part), "-af",
                        f"volume={gain:.2f}dB,alimiter=limit=0.6:level=disabled:latency=1", "-ar", str(RATE), "-c:a", "aac", "-b:a", "112k",
                        "-map_metadata", "-1", "-movflags", "+faststart", str(target)], check=True)
    return f"{len(audio) / RATE:6.1f} s  {measured:6.1f} {'dB peak' if lufs is None else 'LUFS'}  {gain:+5.1f} dB"


def write_sources(catalog: list[dict]) -> None:
    lines = ["# Źródła dźwięków", "",
             "Wszystkie dźwięki w repozytorium mają licencję CC0 1.0: wolno ich używać i rozpowszechniać je bez podpisu, także komercyjnie. "
             "Autorom i tak należy się podziękowanie.", "", "## Prawdziwe nagrania z Freesound", "",
             "Pobrał je i przygotował `scripts/fetch_cc0_audio.py` (wybór fragmentu, wyrównanie głośności). "
             "Do ponownego pobrania potrzebny jest darmowy klucz API, podany tylko lokalnie. Nie zapisuj go w repozytorium.", "",
             "| Tytuł | Autor | Źródło |", "| --- | --- | --- |"]
    lines += [f"| {e['title']} | {e['author']} | [{e['id']}]({e['source']}) |" for e in catalog if "author" in e]
    lines += ["", "## Synteza", "", "Te dźwięki stworzył skrypt `scripts/generate_starter_audio.py`.", "", "| Tytuł | Plik |", "| --- | --- |"]
    lines += [f"| {e['title']} | `{e['file']}` |" for e in catalog if "author" not in e]
    lines += ["", "## Pixabay i Mixkit", "",
              "Ich licencje pozwalają używać dźwięków w filmach, ale nie rozpowszechniać samych plików. Dlatego nie ma ich w repozytorium. "
              "Pobierz je samodzielnie i dodaj w aplikacji: **Audio → Biblioteka dźwięków → Importuj**.", ""]
    (ROOT / "AUDIO_SOURCES.md").write_text("\n".join(lines), encoding="utf-8")


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    # "--add search.json": only the sounds that are not in the catalogue yet, described by a saved answer of a
    # search with the filter license:"Creative Commons 0".
    saved = Path(sys.argv[2]) if len(sys.argv) == 3 and sys.argv[1] == "--add" else None
    key = os.environ.get("FREESOUND_API_KEY", "").strip()
    if not key and not saved:
        print("Brak klucza. Ustaw zmienną FREESOUND_API_KEY w terminalu (opis na początku skryptu).", file=sys.stderr)
        return 2
    rows = [line.split("|") for line in SELECTION.strip().splitlines()]
    path = OUT / "catalog.json"
    previous = json.loads(path.read_text(encoding="utf-8")) if path.exists() else []
    order = [row[3] for row in rows]
    if saved:
        known = {entry["id"] for entry in previous if "author" in entry}
        rows = [row for row in rows if row[3] not in known]
        wanted = {int(row[4]) for row in rows}
        sounds = {s["id"]: {"license": "publicdomain/zero", "url": f"https://freesound.org/s/{s['id']}/", **s}
                  for s in json.loads(saved.read_text(encoding="utf-8")) if s["id"] in wanted}
    else:
        sounds = describe(key, [int(row[4]) for row in rows])

    def work(row: list[str]) -> dict | None:
        kind, mood, category, name, number, title = row
        sound = sounds.get(int(number))
        if sound is None or "publicdomain/zero" not in sound["license"]:
            print(f"! {name}: brak nagrania {number} albo inna licencja, pomijam")
            return None
        relative = f"{FOLDERS[kind]}/{name}.m4a"
        try:
            print(f"+ {name:16} {build(kind, sound, OUT / relative)}")
        except (OSError, ValueError, subprocess.CalledProcessError) as error:
            print(f"! {name}: {error}")
            return None
        return {"id": name, "file": relative, "title": title, "kind": kind, **({"mood": mood} if mood else {}), "category": category,
                "license": "CC0-1.0", "source": sound["url"], "author": sound["username"]}

    CACHE.mkdir(parents=True, exist_ok=True)
    # The server sends each file slowly, so many are fetched at once. A failed one is reported by work().
    with concurrent.futures.ThreadPoolExecutor(10) as pool:
        concurrent.futures.wait([pool.submit(download, sound) for sound in sounds.values()])
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        recorded = [entry for entry in pool.map(work, rows) if entry]
    if saved:
        recorded += [entry for entry in previous if "author" in entry]
        recorded.sort(key=lambda entry: order.index(entry["id"]) if entry["id"] in order else len(order))
    replaced = {entry["id"] for entry in recorded}
    for entry in previous:
        if entry["id"] in replaced and entry["file"].endswith(".wav"):
            (OUT / entry["file"]).unlink(missing_ok=True)  # the synthesised stand-in
    # Recordings that are no longer on the list are dropped, synthesised sounds stay.
    catalog = recorded + [entry for entry in previous if entry["id"] not in replaced and "author" not in entry]
    listed = {entry["file"] for entry in catalog}
    for file in OUT.glob("*/*.m4a"):
        if file.relative_to(OUT).as_posix() not in listed:
            file.unlink()
    path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    write_sources(catalog)
    print(f"\n{len(recorded)} z {len(order)} nagrań gotowych.")
    return 0 if len(recorded) == len(order) else 1


if __name__ == "__main__":
    sys.exit(main())
