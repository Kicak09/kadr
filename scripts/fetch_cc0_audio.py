#!/usr/bin/env python3
"""Build Kadr's library of real recordings from a hand-picked list of Freesound.org sounds.

Needs ffmpeg, numpy and a free API key (https://freesound.org/apiv2/apply/), set ONLY in the local
terminal. Never write the key to a file in this repository:

       PowerShell:   $env:FREESOUND_API_KEY = "your key"
       python scripts/fetch_cc0_audio.py

Only what is new on the list, or cut in another way, is fetched and built; "--all" builds everything, ids of
sounds build these once more, always from the recording and never from the finished file. The key is only
needed for what is not in the download folder yet. "--check" measures every finished file and changes nothing.
Every sound must still be licensed "Creative Commons 0" at the moment of the download, or it is
skipped. For each one the script takes the steadiest part, evens out the loudness and writes an AAC
file, its catalog.json entry and a line in AUDIO_SOURCES.md. The sources are Freesound's high quality
previews (the originals need an OAuth login).
"""
from __future__ import annotations

import concurrent.futures
import dataclasses
import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
from collections.abc import Iterator
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Kadr" / "Resources" / "AudioLibrary"
RATE = 48000
CACHE = Path(tempfile.gettempdir()) / "kadr-freesound"
MAX_GAIN_DB = 24.0  # quieter recordings would mostly be amplified hiss
# Films remember the path of a sound, so one that changed its shelf keeps its folder.
FOLDER_OF = {"room_drone": "Ambient", "airy_pad": "Ambient", "soft_pad": "Ambient", "dark_drone": "Ambient"}
FOLDERS = {"ambient": "Ambient", "sfx": "SFX", "music": "Music"}
# Loudness target in LUFS and the longest part to keep, in seconds.
TARGETS = {"ambient": (-22.0, 75.0), "music": (-18.0, 130.0), "sfx": (None, 6.0)}
# Short sounds have no meaningful integrated loudness: their loudest tenth of a second counts. A click may stay below.
SFX_LUFS, SFX_PEAK_DB, SFX_LIMITING_DB = -15.0, -3.0, 4.0
ENDS_DB = 25.0  # a song that is this much quieter at its ends has a hole there when it is repeated
# Not offered any more, but the films that have them still find them. The two songs are made of the same parts as soft_funk.
# The cars on the wet road come and go too much for a background.
HIDDEN = {"slow_funk", "smooth_steps", "wet_road"}

# Left out on purpose, although marked CC0: covers, mashups, audible voices, and music whose authors also sell
# licences for it (risk of Content ID claims).
# kind | mood | category in the app | id in the app | Freesound id | title in the app | start | seconds | "hp" = without the rumble below 70 Hz.
# The last three may be left out: then the script finds the best part by itself. A number instead of "hp" is another limit in Hz.
SELECTION = """
ambient|Skupienie|Dom i wnętrza|room_tone|503255|Cichy pokój|86.5|75
ambient|Skupienie|Dom i wnętrza|study_night|635732|Mieszkanie nocą|38.5|60
ambient|Skupienie|Dom i wnętrza|fridge|338115|Kuchnia nocą, lodówka
ambient|Ciepło i nostalgia|Dom i wnętrza|clock|380782|Zegar w pokoju
ambient|Skupienie|Dom i wnętrza|library|620683|Czytelnia|112|75
ambient|Skupienie|Dom i wnętrza|restaurant|398229|Księgarnia|72|75|45
ambient|Przytulnie|Dom i wnętrza|kitchen|398843|Kuchnia nocą i zegar|32.5|75
ambient|Skupienie|Dom i wnętrza|open_window|412012|Biurko przy otwartym oknie|17|55
ambient|Przytulnie|Dom i wnętrza|cabin_wind|837996|Chata, wiatr za oknem|202.5|75
ambient|Przytulnie|Dom i wnętrza|fireplace|484338|Kominek
ambient|Przytulnie|Dom i wnętrza|cafe|403064|Spokojna kawiarnia|3|75
ambient|Skupienie|Dom i wnętrza|workshop|636866|Pracownia|2|40
ambient|Melancholia|Natura|snow_steps|670307|Zimowy las|252.5|75
ambient|Spokój|Natura|warm_wind|335889|Wiatr w drzewach
ambient|Ciepło i nostalgia|Natura|wind_wheat|240914|Wiatr w zbożu
ambient|Spokój|Natura|meadow|164656|Łąka w słońcu
ambient|Pogodnie|Natura|spring_garden|561305|Wiosenny ogród|46|75
ambient|Spokój|Natura|forest_summer|523372|Las latem
ambient|Spokój|Natura|blackbirds|690166|Ptaki o świcie|38|75
ambient|Pogodnie|Natura|forest|463903|Wiosenne ptaki
ambient|Ciepło i nostalgia|Natura|night_crickets|750836|Świerszcze nocą|38.5|75
ambient|Przytulnie|Natura|bonfire|563012|Ognisko
ambient|Spokój|Woda|lake|614299|Fale na jeziorze
ambient|Spokój|Woda|sea_waves|482291|Spokojne morze|48.5|75
ambient|Spokój|Woda|small_beach|872565|Mała plaża|23.5|70
ambient|Spokój|Woda|harbour|561815|Przystań|102.5|75
ambient|Spokój|Woda|stream|197023|Leśny strumień
ambient|Spokój|Woda|sea_dawn|518637|Morze i mewy
ambient|Przytulnie|Deszcz i burza|rain_window|648529|Deszcz na szybie
ambient|Przytulnie|Deszcz i burza|rain_indoors|832060|Pokój, deszcz za oknem
ambient|Przytulnie|Deszcz i burza|soft_rain|158689|Deszcz za uchylonym oknem|8|75
ambient|Melancholia|Deszcz i burza|rain_leaves|865323|Deszcz na liściach|9.5|75
ambient|Przytulnie|Deszcz i burza|rain_tent|397916|Deszcz na namiocie
ambient|Przytulnie|Deszcz i burza|rain_greenhouse|725603|Deszcz na szklarni
ambient|Melancholia|Deszcz i burza|rain_forest|629003|Lekki deszcz i ptaki
ambient|Melancholia|Deszcz i burza|rain_street|380651|Deszcz na ulicy
ambient|Przytulnie|Deszcz i burza|storm_window|158691|Burza za uchylonym oknem
ambient|Napięcie i tajemnica|Deszcz i burza|storm_far|319566|Daleka burza
ambient|Skupienie|Miasto i wieś|city_night|427841|Miasto nocą, cisza
ambient|Spokój|Miasto i wieś|city_park|563547|Park o poranku
ambient|Pogodnie|Miasto i wieś|courtyard|240578|Podwórko rano
ambient|Pogodnie|Miasto i wieś|village_summer|234628|Wieś latem|61.5|75
ambient|Pogodnie|Miasto i wieś|garden_cafe|611708|Balkon latem, jerzyki|167.5|75
ambient|Melancholia|Miasto i wieś|city_evening|237329|Wieczorne miasto
ambient|Melancholia|Miasto i wieś|wet_road|648786|Samochody na mokrej jezdni
ambient|Ciepło i nostalgia|Miasto i wieś|church_bells|413157|Dzwony w oddali|214|75
ambient|Pogodnie|Miasto i wieś|winter_market|457618|Jarmark świąteczny
ambient|Skupienie|Podróż|platform_night|420659|Stacja nocą|42.5|60
ambient|Skupienie|Podróż|car_inside|237374|W samochodzie
ambient|Skupienie|Podróż|airplane|456092|W samolocie
ambient|Ciepło i nostalgia|Podróż|train_inside|464770|W pociągu|7|62
ambient|Pogodnie|Podróż|tram_inside|582252|W tramwaju
ambient|Pogodnie|Podróż|station_hall|383401|Hala dworca|122.5|75
ambient|Ciepło i nostalgia|Taśma i projektor|tape_hiss|520162|Szum kasety
ambient|Ciepło i nostalgia|Taśma i projektor|vhs|719880|Szum VHS
ambient|Ciepło i nostalgia|Taśma i projektor|vinyl|471007|Trzask winylu
ambient|Ciepło i nostalgia|Taśma i projektor|projector|412145|Projektor filmowy
music|Spokój|Ambient|room_drone|854842|Ciepły dron
music|Spokój|Ambient|airy_pad|808032|Eteryczny chór
music|Spokój|Ambient|soft_pad|254856|Miękki pad
music|Napięcie i tajemnica|Ambient|dark_drone|421826|Ciemny dron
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
music|Wzruszenie|Elektronika|reflection|421887|Wspomnienie
music|Ciepło i nostalgia|Folk|folk_pop|735089|Folkowa gitara
music|Skupienie|Lo-fi|lofi_acoustic|664145|Akustyczne lo-fi
music|Skupienie|Lo-fi beat|lofi_scoop|653510|Miękki beat|10
music|Skupienie|Lo-fi beat|lofi_organ|629154|Jazzowe organy
music|Skupienie|Lo-fi beat|easy_going|691837|Bez pośpiechu|20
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
music|Wzruszenie|Smyczki|violin_piano|759032|Skrzypce i pianino
music|Wzruszenie|Smyczki|cello_guitar|167809|Wiolonczela i gitara
music|Melancholia|Filmowe|sad_movie|747623|Smutna scena
music|Wzruszenie|Filmowe|calm_score|671900|Spokojne tło filmowe
music|Wzruszenie|Filmowe|slow_cinema|384202|Powolne kino
music|Wzruszenie|Filmowe|curious|503244|Ciekawość|||90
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
music|Skupienie|Lo-fi beat|lofi_chill_background|670039|Miejski spokój||146.8
music|Melancholia|Lo-fi beat|lofi_70|659309|Gitara po zmroku||75.4
music|Ciepło i nostalgia|Lo-fi beat|lofi_guitar|678019|Ciepła elektryczna||123.43
music|Skupienie|Lo-fi beat|lofi_sixty|677169|Równy krok||115.6
music|Skupienie|Lo-fi beat|lofi_steady_pace|680399|Własne tempo
music|Spokój|Lo-fi beat|lofi_night_stars|680400|Nocne światła||221
music|Skupienie|Lo-fi beat|lofi_evening_beat|561282|Długi wieczór
music|Skupienie|Lo-fi beat|lofi_piano_break|809167|Pianino i jazzowy rytm||47
music|Melancholia|Lo-fi beat|lofi_low_bass|806474|Niski bas
music|Pogodnie|Lo-fi beat|lofi_funky_minute|545333|Lekki groove||32
music|Ciepło i nostalgia|Lo-fi beat|lofi_upright_bass|582121|Kontrabas i beat
music|Ciepło i nostalgia|Lo-fi beat|lofi_rhodes_groove|475549|Rhodes z gitarą
music|Spokój|Lo-fi beat|lofi_jazzy_keys|856663|Jazzowe klawisze
music|Spokój|Lo-fi beat|sweet_guitar|761556|Taśma i gitara
music|Melancholia|Lo-fi beat|lofi_quiet_loop|840001|Powolny powrót
music|Spokój|Lo-fi beat|lofi_piano_drums|842606|Pianino i perkusja
music|Ciepło i nostalgia|Lo-fi beat|lofi_late_pub|792178|Pusty lokal
music|Spokój|Lo-fi beat|lofi_long_peace|411080|Spokojny marsz||283
music|Ciepło i nostalgia|Lo-fi beat|lofi_jazz_mansion|416494|Stary salon
music|Melancholia|Lo-fi beat|lofi_dust|23042|Kurz na płycie
music|Skupienie|Lo-fi beat|lofi_analog_night|423160|Analogowa noc
music|Pogodnie|Lo-fi beat|lofi_acoustic_beat|853410|Akustyczny beat
music|Spokój|Lo-fi beat|lofi_soft_flute|858188|Flet i beat
music|Skupienie|Lo-fi beat|lofi_boom_bap|573844|Pianino i boom bap
music|Spokój|Lo-fi beat|lofi_calm_sketch|746329|Miękka gitara i rytm||58.2
music|Ciepło i nostalgia|Lo-fi beat|lofi_mellow_horn|544171|Dęte i beat||41
music|Spokój|Lo-fi beat|lofi_bells|506354|Dzwonki i rytm
music|Ciepło i nostalgia|Lo-fi|lofi_dusty_keys|629153|Zakurzone klawisze
music|Spokój|Lo-fi|lofi_quiet_piano|866741|Pianino przy oknie
music|Ciepło i nostalgia|Lo-fi|lofi_sweet_summer|826622|Koniec lata
music|Spokój|Lo-fi|lofi_rhodes_chords|514469|Akordy Rhodesa||112.9
music|Skupienie|Lo-fi|lofi_tape_piano|241862|Pianino z taśmy||141
music|Ciepło i nostalgia|Lo-fi|lofi_memories|827125|Stare fotografie||73.9
music|Spokój|Lo-fi|lofi_evening_chores|712772|Domowy wieczór||130
music|Ciepło i nostalgia|Lo-fi|lofi_warm_flutter|475547|Ciepła taśma||113.9
music|Ciepło i nostalgia|Lo-fi|lofi_hohner_keys|594440|Stare klawisze
music|Spokój|Lo-fi|lofi_soothing_guitar|689156|Kojąca gitara||40
music|Spokój|Lo-fi|lofi_lounge_piano|704972|Pianino w holu
music|Skupienie|Lo-fi|lofi_tape_rhodes|464739|Rhodes z taśmy
music|Melancholia|Lo-fi|lofi_by_the_pond|876056|Ławka nad stawem
music|Melancholia|Lo-fi|lofi_washed_piano|810857|Rozmyte akordy||96
music|Ciepło i nostalgia|Lo-fi|lofi_morning_breeze|678119|Poranna bryza
music|Ciepło i nostalgia|Lo-fi|lofi_wavy_acoustic|699651|Falująca gitara
music|Pogodnie|Lo-fi|lofi_neo_soul_guitar|717363|Gitara neo soul||33.49
music|Spokój|Gitara|serene_guitar|209334|Spokojne akordy
music|Spokój|Gitara|simple_guitar|322078|Prosta gitara
music|Spokój|Gitara|nylon_quiet|437387|Cicha gitara nylonowa
music|Spokój|Gitara|cloudy_guitar|652034|Pochmurne popołudnie
music|Spokój|Gitara|water_guitar|555722|Gitara nad wodą
music|Spokój|Gitara|field_guitar|759862|Gitara na polu
music|Spokój|Gitara|after_afternoon|718119|Po południu
music|Spokój|Gitara|airy_guitar|844527|Lekka gitara i syntezator
music|Skupienie|Gitara|podcast_guitar|699650|Riff pod rozmowę
music|Ciepło i nostalgia|Gitara|campfire_guitar|699371|Gitara przy ognisku
music|Ciepło i nostalgia|Gitara|spanish_guitar|449846|Hiszpańska gitara
music|Ciepło i nostalgia|Gitara|dandelions|849741|Dmuchawce
music|Pogodnie|Gitara|country_bliss|544916|Pogodna gitara country
music|Pogodnie|Gitara|happy_guitar|207558|Radosna gitara
music|Melancholia|Gitara|lonely_planet|714933|Samotna planeta
music|Melancholia|Gitara|indie_guitar|656016|Domowa gitara
music|Wzruszenie|Gitara|emotional_guitar|844528|Gitara pełna emocji
music|Pogodnie|Folk|porch_mandolin|545744|Mandolina na ganku
music|Pogodnie|Folk|cottage|512929|Domek na wsi
music|Spokój|Ukulele|ukulele_chords|643566|Akordy na ukulele
music|Spokój|Pianino|piano_improvisation|704877|Improwizacja
music|Spokój|Pianino|reverb_piano|818362|Pianino w pogłosie
music|Spokój|Pianino|time_to_think|617295|Czas na myślenie
music|Spokój|Pianino|cottage_piano|583528|Pianino i deszcz
music|Skupienie|Pianino|quiet_company|524308|Ciche pianino pod prezentację
music|Skupienie|Pianino|upbeat_piano|712610|Rytmiczne pianino
music|Wzruszenie|Pianino|new_growth|572449|Nowy początek
music|Melancholia|Pianino|late_spring|654840|Późna wiosna
music|Melancholia|Pianino|sad_chords|530977|Smutne akordy
music|Ciepło i nostalgia|Jazz|mansion_piano|414557|Jazzowe pianino w dworku
music|Ciepło i nostalgia|Jazz|sweet_vibes|574524|Wibrafon
music|Skupienie|Jazz|relaxing_blues|710963|Spokojny blues
music|Skupienie|Jazz|smooth_steps|512674|Powolne kroki
music|Pogodnie|Jazz|soul_loop|532828|Soul z lat 70.
music|Skupienie|Elektronika|pattern|529291|Wzór
music|Skupienie|Elektronika|robots|530217|Czy roboty się nudzą
music|Skupienie|Elektronika|unpretentious|529381|Bez pośpiechu, bez perkusji
music|Skupienie|Elektronika|pluck_loop|838527|Miękkie dźwięki syntezatora
music|Spokój|Elektronika|heaven_soft|529601|Poranek bez perkusji
music|Spokój|Elektronika|space_arp|473996|Lekkie arpeggio
music|Pogodnie|Pop|echo_guitar|713517|Gitara z echem i pianino
music|Pogodnie|Pop|light_pitch|760784|Lekko i pogodnie
music|Pogodnie|Pop|coming_home|740655|Powrót do domu
music|Wzruszenie|Smyczki|autumn_strings|700349|Jesień
music|Pogodnie|Smyczki|pizzicato|686391|Pizzicato
music|Melancholia|Smyczki|melancholy_strings|547076|Melancholijne skrzypce
music|Napięcie i tajemnica|Smyczki|constellation|540625|Konstelacja
music|Napięcie i tajemnica|Filmowe|space_travel|712797|Podróż w kosmos
sfx||Przejścia|soft_whoosh|179779|Miękki whoosh|0.09|0.75|hp
sfx||Przejścia|air_whoosh|701104|Powietrzny whoosh|0.29|0.80
sfx||Przejścia|swipe|515625|Przesunięcie|0.01|0.22
sfx||Przejścia|fast_whoosh|427823|Szybki whoosh|0.125|0.38
sfx||Przejścia|deep_whoosh|776651|Głęboki whoosh|0.64|1.30
sfx||Przejścia|whip|72190|Smagnięcie|0.015|0.30
sfx||Przejścia|whoosh_pass|558826|Przelot w stereo|0.40|1.70|hp
sfx||Przejścia|whoosh_slow|169867|Powolny whoosh|0.25|1.75
sfx||Przejścia|whoosh_title|341281|Wejście tytułu|0.35|2.20|hp
sfx||Uderzenia|soft_hit|559529|Miękkie uderzenie|0|1.70
sfx||Uderzenia|deep_hit|825864|Głębokie uderzenie|0|3.50
sfx||Uderzenia|drum_hit|577408|Krótkie uderzenie|0|0.70
sfx||Uderzenia|sub_drop|428073|Opadający bas|0.06|3.40
sfx||Uderzenia|title_hit|535554|Uderzenie z wybrzmieniem|0|4.50
sfx||Narastanie|riser|859482|Narastanie 2 s|0.35|2.00
sfx||Narastanie|reverse_swell|674291|Odwrócony talerz|1.25|1.52
sfx||Narastanie|piano_swell|396034|Odwrócony fortepian|1.70|2.48
sfx||Interfejs|click|268108|Kliknięcie|0.006|0.06
sfx||Interfejs|mouse_click|534103|Kliknięcie myszy|0.025|0.20|hp
sfx||Interfejs|soft_pop|789793|Miękki pop|0|0.12|hp
sfx||Interfejs|bubble_pop|537061|Bąbelek|0.01|0.045
sfx||Interfejs|low_pop|760370|Niski pop|0.025|0.12
sfx||Interfejs|double_pop|878606|Podwójny pop|0|0.72
sfx||Interfejs|notify|879787|Powiadomienie|0|1.60
sfx||Interfejs|warm_bell|883406|Ciepły sygnał|0|1.05
sfx||Interfejs|success|542004|Udało się|0|0.62
sfx||Interfejs|gentle_no|881018|Odmowa|0|0.44
sfx||Interfejs|sparkle|351408|Błysk|1.40|2.40
sfx||Interfejs|tick|810938|Tyknięcie|0|0.10|hp
sfx||Papier i pióro|page_turn|484909|Przewrócona strona|0.49|0.40
sfx||Papier i pióro|paper_rustle|211246|Szelest papieru|0.33|0.70|hp
sfx||Papier i pióro|paper_tear|181773|Rozdarcie papieru|0.47|0.66
sfx||Papier i pióro|pencil|335513|Ołówek|0.08|0.90|hp
sfx||Papier i pióro|pen_writing|337086|Pisanie piórem|0.03|2.50|hp
sfx||Papier i pióro|marker|321137|Marker – zakreślenie|0.05|0.50|hp
sfx||Papier i pióro|book_close|235588|Zamknięta książka|0.465|0.35
sfx||Papier i pióro|stamp|470710|Pieczątka|0.49|0.40
sfx||Biurko|keyboard|565205|Klawiatura|0.31|0.95
sfx||Biurko|key_press|570754|Pojedynczy klawisz|0.09|0.14|hp
sfx||Biurko|typewriter|204465|Maszyna do pisania|0.48|3.00|hp
sfx||Biurko|typewriter_return|345955|Powrót karetki|0.015|2.60
sfx||Biurko|cup|513775|Odstawiony kubek|0.725|0.35
sfx||Kamera i film|shutter|579883|Migawka aparatu|0.058|0.22
sfx||Kamera i film|film_advance|676375|Naciąg filmu i migawka|0.11|1.20|hp
sfx||Kamera i film|instant_camera|444682|Aparat natychmiastowy|0.61|2.20|hp
sfx||Kamera i film|focus_beep|467880|Ostrość ustawiona|0.18|0.14|hp
sfx||Kamera i film|projector_start|613832|Start projektora 8 mm|0.95|1.85|hp
sfx||Kamera i film|slide_projector|254713|Rzutnik slajdów|0.30|0.55
sfx||Kamera i film|tape_stop|832535|Zatrzymanie taśmy|0.15|1.25
sfx||Kamera i film|cassette_button|477684|Przycisk magnetofonu
sfx||Kamera i film|rewind|372876|Przewijanie taśmy|0.15|2.60|hp
sfx||Dom|coffee_pour|553148|Nalewana kawa|2.50|3.00|hp
sfx||Dom|match|248241|Zapałka|1.72|1.55|hp
sfx||Dom|light_switch|423512|Włącznik światła|0.055|0.22
sfx||Dom|door|426585|Zamykane drzwi|0.67|1.10
sfx||Kroki i ruch|steps_wood|533044|Kroki po drewnie|0|3.10
sfx||Kroki i ruch|steps_gravel|521588|Kroki po żwirze|0.09|2.55
sfx||Kroki i ruch|cloth|494789|Ruch ubrania|0.08|0.50|hp
sfx||Cyfrowe|glitch|58930|Zakłócenie|0|0.36|hp
sfx||Cyfrowe|phone_buzz|476836|Wibracja telefonu|0.08|0.44
"""

# Words people look for although they are not in the title. Films are made in Polish, so the words are Polish.
MOOD_TAGS = {
    "Spokój": "spokojny relaks medytacja łagodny", "Skupienie": "nauka podcast wywiad", "Ciepło i nostalgia": "ciepły nostalgiczny wspomnienia",
    "Pogodnie": "wesoły radość pozytywny vlog", "Melancholia": "smutek smutny zamyślony", "Wzruszenie": "wzruszający inspirujący emocje nadzieja",
    "Napięcie i tajemnica": "tajemniczy mroczny groza śledztwo", "Przytulnie": "przytulny domowy relaks"}
CATEGORY_TAGS = {
    "Lo-fi": "lofi chill", "Lo-fi beat": "lofi chill perkusja", "Pianino": "fortepian", "Pianino i gitara": "fortepian akustyczna", "Gitara": "akustyczna struny",
    "Ukulele": "gitara wakacje", "Jazz": "jazzowy kawiarnia klub", "Folk": "wieś akustyczna", "Pop": "reklama nowoczesny", "Rock": "gitara perkusja zespół",
    "Hip-hop": "beat rap", "Latino": "taniec lato", "Funk": "taniec disco bas", "Elektronika": "syntezator technologia", "Filmowe": "kino orkiestra ścieżka",
    "Smyczki": "skrzypce wiolonczela orkiestra", "Orkiestra": "bajka flet", "Pozytywka": "bajka dziecko kołysanka", "Ambient": "przestrzeń tło",
    "Natura": "przyroda plener", "Woda": "szum plusk", "Deszcz i burza": "krople pogoda", "Podróż": "jazda droga", "Taśma i projektor": "retro analog",
    "Przejścia": "świst przejście", "Uderzenia": "bum akcent", "Narastanie": "napięcie zapowiedź", "Kamera i film": "aparat kino", "Kroki i ruch": "chodzenie"}
# A word in the title brings its own words.
TITLE_TAGS = {
    "pianin": "fortepian", "gitar": "struny", "rhodes": "klawisze", "skrzyp": "smyczki", "świt": "poranek", "noc": "wieczór",
    "bas": "kontrabas", "trąbk": "dęte", "saksofon": "dęte", "dęte": "trąbka", "flet": "dęte"}
OWN_TAGS = {
    "room_tone": "cisza pokój tło", "study_night": "cisza dom", "fridge": "buczenie dom", "clock": "tykanie czas", "library": "cisza biblioteka nauka", "restaurant": "ludzie sklep książki",
    "kitchen": "tykanie dom", "open_window": "praca ulica", "cabin_wind": "wiatr góry świst", "fireplace": "ogień trzask zima", "cafe": "ludzie gwar kawa", "workshop": "warsztat narzędzia praca",
    "snow_steps": "śnieg zima kroki", "warm_wind": "wiatr liście las", "wind_wheat": "wiatr pole lato", "meadow": "owady lato pole", "spring_garden": "ptaki wiosna", "forest_summer": "ptaki lato",
    "blackbirds": "poranek las", "forest": "las poranek", "night_crickets": "lato wieczór owady", "bonfire": "ogień trzask biwak", "lake": "fale jezioro", "sea_waves": "ocean plaża fale",
    "small_beach": "ocean morze fale", "harbour": "port morze łodzie", "stream": "rzeka potok las", "sea_dawn": "ocean ptaki plaża", "rain_window": "okno dom", "rain_indoors": "okno dom",
    "soft_rain": "okno dom", "rain_leaves": "las liście", "rain_tent": "biwak kemping", "rain_greenhouse": "ogród dach", "rain_forest": "las przyroda", "rain_street": "miasto samochody",
    "storm_window": "grzmot piorun", "storm_far": "grzmot piorun", "city_night": "ulica wieczór", "city_park": "ptaki poranek", "courtyard": "ptaki dzieci miasto", "village_summer": "ptaki zwierzęta",
    "garden_cafe": "ptaki miasto", "city_evening": "ulica samochody", "wet_road": "deszcz ulica", "church_bells": "kościół niedziela", "winter_market": "święta śnieg ludzie", "platform_night": "pociąg peron kolej",
    "car_inside": "samochód silnik", "airplane": "samolot lot silnik", "train_inside": "kolej tory", "tram_inside": "miasto tory", "station_hall": "pociąg ludzie kolej", "tape_hiss": "kaseta magnetofon",
    "vhs": "wideo kaseta", "vinyl": "płyta gramofon", "projector": "film taśma kino", "airy_pad": "głosy niebo", "summer_night": "lato", "country_waltz": "taniec country",
    "whoosh_title": "napis", "swipe": "przesuń", "click": "pstryk przycisk", "mouse_click": "pstryk komputer", "soft_pop": "pstryk bąbel", "bubble_pop": "pstryk pęka",
    "low_pop": "pstryk bąbel", "double_pop": "pstryk bąbel", "notify": "dzwonek wiadomość", "warm_bell": "dzwonek wiadomość", "success": "dobrze sukces", "gentle_no": "błąd źle", "sparkle": "magia gwiazda",
    "tick": "zegar pstryk", "page_turn": "kartka książka", "paper_rustle": "kartka", "paper_tear": "kartka darcie", "pencil": "rysowanie kartka", "pen_writing": "długopis kartka notatki",
    "marker": "pisak podkreślenie", "book_close": "trzask", "stamp": "stempel poczta", "keyboard": "komputer pisanie", "key_press": "pstryk komputer pisanie", "typewriter": "pisanie retro", "typewriter_return": "maszyna dzwonek",
    "cup": "kawa herbata stół", "shutter": "pstryk zdjęcie", "film_advance": "pstryk zdjęcie", "instant_camera": "polaroid zdjęcie", "focus_beep": "sygnał zdjęcie", "slide_projector": "pstryk retro",
    "tape_stop": "kaseta koniec", "cassette_button": "pstryk kaseta", "rewind": "kaseta cofanie", "coffee_pour": "napój kuchnia", "match": "ogień świeca", "light_switch": "pstryk lampa",
    "door": "wyjście trzask", "steps_wood": "podłoga dom", "steps_gravel": "ścieżka plener", "cloth": "ubieranie materiał", "glitch": "błąd usterka", "phone_buzz": "wiadomość dzwonek"}


@dataclasses.dataclass
class Row:
    kind: str
    mood: str
    category: str
    id: str
    number: str
    title: str
    start: str = ""
    seconds: str = ""
    filtered: str = ""

    @property
    def file(self) -> str: return f"{FOLDER_OF.get(self.id, FOLDERS[self.kind])}/{self.id}.m4a"

    @property
    def cut(self) -> str: return "|".join((self.start, self.seconds, self.filtered)).strip("|")

    @property
    def tags(self) -> list[str]:
        """Without what the title, the kind and the mood already say."""
        # A mood of a place is only how it feels to be there, nobody interviews a fridge.
        words = f"{OWN_TAGS.get(self.id, '')} {CATEGORY_TAGS.get(self.category, '')} {MOOD_TAGS.get(self.mood, '') if self.kind == 'music' or self.mood in ('Spokój', 'Przytulnie') else ''}"
        words += "".join(" " + more for start, more in TITLE_TAGS.items() if re.search(rf"\b{start}", self.title.lower()))
        known = re.findall(r"\w+", f"{self.title} {self.category} {self.mood}".lower())
        return [word for word in dict.fromkeys(words.split()) if word not in known]

    def is_built(self, entry: dict | None) -> bool:
        return (entry is not None and "author" in entry and f"/{self.number}/" in entry["source"] and entry.get("cut", "") == self.cut
                and (OUT / self.file).exists())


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


def filtered(audio: np.ndarray, chain: str) -> np.ndarray:
    raw = subprocess.run(["ffmpeg", "-v", "error", "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-i", "-", "-af", chain, "-f", "f32le", "-"],
                         input=audio.astype(np.float32).tobytes(), check=True, capture_output=True).stdout
    return np.array(np.frombuffer(raw, np.float32).reshape(-1, 2))


def loudest_moment(audio: np.ndarray) -> tuple[float, float]:
    """Loudness (weighted as in BS.1770) of the loudest tenth of a second, and the middle of that moment in seconds."""
    window = RATE // 10
    padded = np.pad(audio, ((window, window), (0, 0)))
    power = (filtered(padded, "highpass=f=38:t=q:w=0.5,highshelf=f=1500:g=4:t=q:w=0.707").astype(np.float64) ** 2).sum(axis=1)
    total = np.concatenate([[0], np.cumsum(power)])
    sums = total[window:] - total[:-window]
    at = int(np.argmax(sums))
    return -0.691 + 10 * float(np.log10(sums[at] / window + 1e-12)), min(max((at - window / 2) / RATE, 0), len(audio) / RATE)


def levels(audio: np.ndarray, step: int = RATE // 10) -> np.ndarray:
    count = max(1, len(audio) // step)
    return 10 * np.log10((audio[:count * step].reshape(count, -1).astype(np.float64) ** 2).mean(axis=1) + 1e-12)


def quiet_ends(audio: np.ndarray) -> tuple[float, float]:
    """Seconds at the beginning and at the end that are much quieter than the song."""
    level = levels(audio)
    loud = np.flatnonzero(level > 10 * np.log10(np.mean(10 ** (level / 10))) - ENDS_DB)
    return loud[0] / 10, len(audio) / RATE - (loud[-1] + 1) / 10


def without_quiet_ends(audio: np.ndarray) -> np.ndarray:
    head, tail = quiet_ends(audio)
    if head < 0.1 and tail < 0.4: return audio
    audio = np.array(audio[max(0, int((head - 0.05) * RATE)):len(audio) - max(0, int((tail - 0.3) * RATE))])
    if tail > 0.3: audio[-RATE * 3 // 10:] *= np.linspace(1, 0, RATE * 3 // 10, dtype=np.float32)[:, None]
    # Without the silence the rest counts as louder, so there may be a little more to take.
    return without_quiet_ends(audio)


def download(sound: dict) -> None:
    target = CACHE / f"{sound['id']}.mp3"
    if target.exists():
        return
    with urllib.request.urlopen(sound["previews"]["preview-hq-mp3"], timeout=60) as response:
        data = response.read()
    partial = target.with_suffix(".part")
    partial.write_bytes(data)
    partial.rename(target)


def build(row: Row, sound: dict, target: Path) -> str:
    kind, (lufs, seconds) = row.kind, TARGETS[row.kind]
    if row.id in FOLDER_OF: lufs = TARGETS["ambient"][0]  # a pad is as quiet as the places
    seconds = float(row.seconds or seconds)
    with tempfile.TemporaryDirectory() as folder:
        part = Path(folder) / "part.wav"
        audio = decode(CACHE / f"{sound['id']}.mp3")
        if row.start:
            first = int(float(row.start) * RATE)
            audio = np.array(audio[first:] if kind == "music" else audio[first:first + int(seconds * RATE)])
        elif kind == "ambient":
            audio = steadiest_part(audio, seconds)
        elif kind == "sfx":
            audio = one_shot(audio, seconds)
        if kind == "music":
            # A slope below hearing eats the headroom, silence at the ends would be a gap in the loop.
            audio = without_quiet_ends(filtered(audio, "highpass=f=25,highpass=f=25"))
            length = int(seconds * RATE)
            if len(audio) > length + (0 if row.start or row.seconds else RATE // 2):
                audio = np.array(audio[:length])
                audio[-3 * RATE:] *= np.linspace(1, 0, 3 * RATE, dtype=np.float32)[:, None] ** 1.5
                audio = without_quiet_ends(audio)
        audio = np.array(audio)
        # Very short edges only: the app crossfades loops itself.
        edge_in, edge_out = (RATE // 1000, RATE // 20) if kind == "sfx" else (RATE // 100, RATE // 20)
        edge_out = min(edge_out, len(audio) // 4)
        audio[:edge_in] *= np.linspace(0, 1, edge_in, dtype=np.float32)[:, None]
        audio[-edge_out:] *= np.linspace(1, 0, edge_out, dtype=np.float32)[:, None]
        # A sound that is cut off in the middle needs a longer end.
        if kind == "sfx" and row.start and seconds > 0.8: audio[-RATE // 4:] *= np.linspace(1, 0, RATE // 4, dtype=np.float32)[:, None]
        edge = 70 if row.filtered == "hp" else int(row.filtered or 0)
        audio = filtered(audio, f"highpass=f={edge},highpass=f={edge}" if edge else "highpass=f=45" if kind == "ambient" else "anull")
        chain = "alimiter=limit=0.6:level=disabled:latency=1"
        if lufs is None:
            measured = loudest_moment(audio)[0]
            room = SFX_PEAK_DB - 20 * float(np.log10(np.abs(audio).max() + 1e-6))
            gain = min(SFX_LUFS - measured, room + SFX_LIMITING_DB)
        else:
            def write(samples: np.ndarray) -> float:
                subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-i", "-", "-c:a", "pcm_f32le", str(part)],
                               input=samples.astype(np.float32).tobytes(), check=True)
                return loudness(part)

            measured = write(audio)
            gain = lufs - max(measured, -65)
            # A quiet room stays a little quieter than a street.
            if kind == "ambient" and measured > -52: gain = min(gain, MAX_GAIN_DB)
            # What the limiter takes from a song with hard drums is given back.
            if kind == "music":
                for _ in range(3): gain += lufs - write(filtered(audio, f"volume={gain:.2f}dB,{chain}"))
        if gain > MAX_GAIN_DB + (12 if lufs is None else 0):
            raise ValueError(f"za cicho ({measured:.0f} dB)")
        target.parent.mkdir(parents=True, exist_ok=True)
        # AAC may raise the peak of a hard click, so what comes out of the file decides.
        for ceiling in (SFX_PEAK_DB, SFX_PEAK_DB - 1, SFX_PEAK_DB - 2, SFX_PEAK_DB - 3):
            if lufs is None:
                chain = f"alimiter=limit={10 ** (ceiling / 20):.4f}:attack=1:release=20:level=disabled:latency=1"
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-i", "-", "-af",
                            f"volume={gain:.2f}dB,{chain}", "-ar", str(RATE), "-c:a", "aac", "-b:a", "96k" if kind == "music" else "112k",
                            "-map_metadata", "-1", "-movflags", "+faststart", str(target)], input=audio.astype(np.float32).tobytes(), check=True)
            if lufs is not None or np.abs(decode(target)).max() < 10 ** (-2 / 20): break
    return f"{len(audio) / RATE:6.1f} s  {measured:6.1f} LUFS  {gain:+5.1f} dB"


def measured(row: Row) -> dict:
    """What the app shows and calculates with: length and loudness, and the peak that a swell or a whoosh runs up to."""
    audio = decode(OUT / row.file)
    fact = {"seconds": round(len(audio) / RATE, 2)}
    if row.kind != "sfx": return fact | {"lufs": round(loudness(OUT / row.file), 1)}
    level, peak = loudest_moment(audio)
    return fact | {"lufs": round(level, 1)} | ({"peak": round(peak, 2)} if row.category in ("Przejścia", "Narastanie") else {})


def problems(entry: dict) -> Iterator[str]:
    """Measures a finished file the way a listener would notice it."""
    audio = decode(OUT / entry["file"])
    offset = float(np.abs(audio.mean(axis=0)).max())
    if offset > 0.002: yield f"przesunięcie stałe {offset:.4f}"
    if (peak := 20 * np.log10(np.abs(audio).max() + 1e-9)) > (-2 if entry["kind"] == "sfx" else -1): yield f"szczyt {peak:.1f} dB"
    if entry["kind"] == "sfx":
        level = entry["lufs"]
        if level > SFX_LUFS + 2 or level < SFX_LUFS - 2 and peak < SFX_PEAK_DB - 1.5: yield f"głośność {level:.1f}"
        return
    power = np.abs(np.fft.rfft(audio.mean(axis=1))) ** 2
    if (share := power[np.fft.rfftfreq(len(audio), 1 / RATE) < 25].sum() / power.sum()) > 0.03: yield f"poniżej 25 Hz {share:.0%}"
    if entry["kind"] == "ambient": return
    head, tail = quiet_ends(audio)
    if max(head, tail) >= 0.7: yield f"cisza na początku {head:.1f} s, na końcu {tail:.1f} s"
    target = TARGETS["ambient" if entry["id"] in FOLDER_OF else "music"][0]
    if abs(entry["lufs"] - target) > 0.5: yield f"głośność {entry['lufs']}"


def write_sources(catalog: list[dict]) -> None:
    lines = ["# Źródła dźwięków", "",
             "Wszystkie dźwięki w repozytorium mają licencję CC0 1.0: wolno ich używać i rozpowszechniać je bez podpisu, także komercyjnie. "
             "Autorom i tak należy się podziękowanie.", "", "## Prawdziwe nagrania z Freesound", "",
             "Pobrał je i przygotował `scripts/fetch_cc0_audio.py` (wybór fragmentu, wyrównanie głośności). "
             "Do ponownego pobrania potrzebny jest darmowy klucz API, podany tylko lokalnie. Nie zapisuj go w repozytorium.", "",
             "| Tytuł | Autor | Źródło |", "| --- | --- | --- |"]
    lines += [f"| {e['title']} | {e['author']} | [{e['id']}]({e['source']}) |" for e in catalog]
    if any("hidden" in e for e in catalog):
        lines += ["", "Nie ma ich już na liście w aplikacji, ale zostają w repozytorium dla filmów, które ich używają: "
                  + ", ".join(f"{e['title']} (`{e['id']}`)" for e in catalog if "hidden" in e) + "."]
    lines += ["", "## Pixabay i Mixkit", "",
              "Ich licencje pozwalają używać dźwięków w filmach, ale nie rozpowszechniać samych plików. Dlatego nie ma ich w repozytorium. "
              "Pobierz je samodzielnie i dodaj w aplikacji: **Audio → Biblioteka dźwięków → Importuj**.", ""]
    (ROOT / "AUDIO_SOURCES.md").write_text("\n".join(lines), encoding="utf-8")


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    path = OUT / "catalog.json"
    previous = {entry["id"]: entry for entry in (json.loads(path.read_text(encoding="utf-8")) if path.exists() else [])}
    if "--check" in sys.argv:
        with concurrent.futures.ThreadPoolExecutor(6) as pool:
            found = [(entry["id"], text) for entry, texts in zip(previous.values(), pool.map(lambda e: list(problems(e)), previous.values())) for text in texts]
        print("\n".join(f"{name:22} {text}" for name, text in found) or "Wszystko w normie.")
        return 1 if found else 0
    rows = [Row(*line.split("|")) for line in SELECTION.strip().splitlines()]
    assert len({row.id for row in rows}) == len(rows) and len({row.number for row in rows}) == len(rows), "two rows with one id or one recording"
    again = set(sys.argv[1:]) - {"--all"}
    if unknown := again - {row.id for row in rows}: sys.exit("Nieznane: " + ", ".join(sorted(unknown)))
    # What was built from the same recording in the same way stays as it is.
    wanted = [row for row in rows if "--all" in sys.argv or row.id in again or not row.is_built(previous.get(row.id))]

    def known(row: Row) -> dict | None:
        """A recording that is still in the download folder; its licence was checked when it came."""
        entry = previous.get(row.id, {})
        if f"/{row.number}/" not in entry.get("source", "") or not (CACHE / f"{row.number}.mp3").exists(): return None
        return {"id": int(row.number), "url": entry["source"], "username": entry["author"], "license": "publicdomain/zero"}

    sounds = {int(row.number): sound for row in wanted if (sound := known(row))}
    if missing := [int(row.number) for row in wanted if int(row.number) not in sounds]:
        key = os.environ.get("FREESOUND_API_KEY", "").strip()
        if not key:
            print("Brak klucza. Ustaw zmienną FREESOUND_API_KEY w terminalu (opis na początku skryptu).", file=sys.stderr)
            return 2
        sounds |= describe(key, missing)

    def work(row: Row) -> tuple[str, dict] | None:
        sound = sounds.get(int(row.number))
        if sound is None or "publicdomain/zero" not in sound["license"]:
            print(f"! {row.id}: brak nagrania {row.number} albo inna licencja, pomijam")
            return None
        try:
            print(f"+ {row.id:20} {build(row, sound, OUT / row.file)}")
        except (OSError, ValueError, subprocess.CalledProcessError) as error:
            print(f"! {row.id}: {error}")
            return None
        return row.id, {"source": sound["url"], "author": sound["username"], **({"cut": row.cut} if row.cut else {})}

    CACHE.mkdir(parents=True, exist_ok=True)
    # The server sends each file slowly, so many are fetched at once. A failed one is reported by work().
    with concurrent.futures.ThreadPoolExecutor(10) as pool:
        concurrent.futures.wait([pool.submit(download, sound) for sound in sounds.values()])
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        built = dict(filter(None, pool.map(work, wanted)))
    def fact(row: Row) -> dict:
        old = {key: value for key, value in previous.get(row.id, {}).items() if key in ("seconds", "lufs", "peak")}
        return old if "lufs" in old and row.id not in built else measured(row) if (OUT / row.file).exists() else {}

    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        facts = dict(zip((row.id for row in rows), pool.map(fact, rows)))
    catalog = []
    for row in rows:
        origin = built.get(row.id) or {k: v for k, v in previous.get(row.id, {}).items() if k in ("source", "author", "cut")}
        if "author" not in origin: continue
        catalog.append({"id": row.id, "file": row.file, "title": row.title, "kind": row.kind, **({"mood": row.mood} if row.mood else {}), "category": row.category, "tags": row.tags, **facts[row.id],
                        **({"hidden": True} if row.id in HIDDEN else {}), "license": "CC0-1.0", **origin})
    listed = {entry["file"] for entry in catalog}
    for file in OUT.glob("*/*.*"):
        if file.relative_to(OUT).as_posix() not in listed:
            file.unlink()
    path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    write_sources(catalog)
    print(f"\n{len(catalog)} z {len(rows)} nagrań gotowych, w tym {len(built)} nowych.")
    return 0 if len(catalog) == len(rows) else 1


if __name__ == "__main__":
    sys.exit(main())
