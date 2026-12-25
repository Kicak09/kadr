import Foundation

/// The localisation layer. Polish is the built-in default of every key. To add English, create
/// `Kadr/Resources/en.lproj/Localizable.strings` with the same keys ("errors.noFrames" = "...";).
enum L {
    static func tr(_ key: String, _ polish: String) -> String {
        NSLocalizedString(key, tableName: nil, bundle: .main, value: polish, comment: "")
    }

    static func tr(_ key: String, _ polish: String, _ arguments: any CVarArg...) -> String {
        String(format: tr(key, polish), locale: Locale(identifier: "pl_PL"), arguments: arguments)
    }

    enum Errors {
        static var subtitleFormat: String { tr("errors.subtitleFormat", "Nie rozpoznaję tego formatu napisów. Obsługiwane: .srt, .vtt i .json z Whispera.") }
        static var subtitleEmpty: String { tr("errors.subtitleEmpty", "W pliku nie ma żadnych napisów z czasem.") }
        static var lutMissingSize: String { tr("errors.lutMissingSize", "Plik .cube nie zawiera LUT_3D_SIZE.") }
        static var lut1D: String { tr("errors.lut1D", "To jest LUT 1D. Kadr obsługuje LUT-y 3D.") }
        static func lutSize(_ size: Int) -> String { tr("errors.lutSize", "Nieprawidłowy rozmiar LUT: %ld.", size) }
        static func lutLine(_ line: Int) -> String { tr("errors.lutLine", "Błąd w pliku .cube w linii %ld.", line) }
        static func lutCount(_ expected: Int, _ found: Int) -> String {
            tr("errors.lutCount", "Plik .cube ma %2$ld wartości zamiast %1$ld.", expected, found)
        }
        static var lutDomain: String { tr("errors.lutDomain", "Zakres DOMAIN_MIN/MAX w pliku .cube jest nieprawidłowy.") }
        static var noFrames: String { tr("errors.noFrames", "Nie udało się odczytać kadrów z tego filmu.") }
        static var noVideo: String { tr("errors.noVideo", "Ten plik nie zawiera obrazu.") }
        static var noAudio: String { tr("errors.noAudio", "Ten plik nie zawiera dźwięku.") }
        static var emptyTimeline: String { tr("errors.emptyTimeline", "Oś czasu jest pusta. Najpierw dodaj film.") }
        static var metal: String { tr("errors.metal", "Nie udało się uruchomić silnika Metal na tym urządzeniu.") }
        static var font: String { tr("errors.font", "Nie udało się wczytać tej czcionki.") }
        static func fontPolish(_ missing: String) -> String { tr("errors.fontPolish", "Czcionka działa, ale nie ma znaków: %@", missing) }
        static var syncFailed: String { tr("errors.syncFailed", "Nie znalazłem wspólnego fragmentu w obu nagraniach.") }
        static var noSpeech: String { tr("errors.noSpeech", "Nie wykryłem mowy w tym nagraniu.") }
        static var modelDownload: String { tr("errors.modelDownload", "Nie udało się pobrać modelu mowy. Sprawdź internet i wolne miejsce (potrzeba około 3 GB), potem spróbuj ponownie. Pobrane już części zostają.") }
        static var modelMissing: String { tr("errors.modelMissing", "Najpierw pobierz model mowy (jednorazowo, potem działa offline).") }
        static func export(_ reason: String) -> String { tr("errors.export", "Eksport się nie udał: %@", reason) }
    }

    enum Project {
        static var untitled: String { tr("project.untitled", "Nowy film") }
        static var cannotOpen: String { tr("project.cannotOpen", "Nie udało się otworzyć projektu.") }
        static var new: String { tr("project.new", "Nowy projekt") }
        static var list: String { tr("project.list", "Projekty") }
        static var name: String { tr("project.name", "Nazwa projektu") }
        static var delete: String { tr("project.delete", "Usuń projekt") }
        static var deleteQuestion: String { tr("project.deleteQuestion", "Usunąć ten projekt i jego filmy z aplikacji? Tego nie można cofnąć.") }
    }

    enum Common {
        static var cancel: String { tr("common.cancel", "Anuluj") }
        static var done: String { tr("common.done", "Gotowe") }
        static var delete: String { tr("common.delete", "Usuń") }
        static var add: String { tr("common.add", "Dodaj") }
        static var save: String { tr("common.save", "Zapisz") }
        static var share: String { tr("common.share", "Udostępnij") }
        static var fromPhotos: String { tr("common.fromPhotos", "Ze Zdjęć") }
        static var fromFiles: String { tr("common.fromFiles", "Z Plików") }
        static var volume: String { tr("common.volume", "Głośność") }
        static var none: String { tr("common.none", "Brak") }
        static var seconds: String { tr("common.seconds", "s") }
        static var reset: String { tr("common.reset", "Przywróć") }
    }

    enum Jobs {
        static var importing: String { tr("jobs.importing", "Importuję") }
        static var transcribing: String { tr("jobs.transcribing", "Słucham i zapisuję") }
        static var downloadingModel: String { tr("jobs.downloading", "Pobieram model mowy (tylko raz)") }
        static var preparingModel: String { tr("jobs.preparingModel", "Przygotowuję model mowy. Za pierwszym razem kilka minut") }
        static var aligning: String { tr("jobs.aligning", "Dopasowuję tekst do mowy") }
        static var pauses: String { tr("jobs.pauses", "Szukam pauz") }
        static var reframing: String { tr("jobs.reframing", "Śledzę mówcę") }
        static var syncing: String { tr("jobs.syncing", "Synchronizuję dźwięk") }
        static var highlights: String { tr("jobs.highlights", "Szukam najlepszych fragmentów") }
        static var reels: String { tr("jobs.reels", "Tworzę rolki") }
        static var tracking: String { tr("jobs.tracking", "Śledzę obiekt") }
        static var stabilizing: String { tr("jobs.stabilizing", "Mierzę ruch kamery") }
        static var beats: String { tr("jobs.beats", "Szukam rytmu") }
        static var exporting: String { tr("jobs.exporting", "Eksportuję") }
    }

    enum Bar {
        static var safeZones: String { tr("bar.safeZones", "Strefy") }
        static var autoLook: String { tr("bar.autoLook", "Auto-Look") }
        static var export: String { tr("bar.export", "Eksport") }
        static var undo: String { tr("bar.undo", "Cofnij") }
        static var redo: String { tr("bar.redo", "Ponów") }
        static var settings: String { tr("bar.settings", "Projekty i ustawienia") }
        static func frameRate(_ value: Int) -> String { tr("bar.frameRate", "%ld kl./s", value) }
        static var format: String { tr("bar.format", "Format") }
        static var timeline: String { tr("bar.timeline", "Oś czasu") }
        static var browser: String { tr("bar.browser", "Looki, materiały i dźwięki") }
        static func page(_ page: WorkspacePage) -> String {
            switch page {
            case .edit: tr("page.edit", "Montaż")
            case .text: tr("page.text", "Tekst")
            case .color: tr("page.color", "Kolor")
            case .sound: tr("page.sound", "Dźwięk")
            case .reel: tr("page.reel", "Rolka")
            }
        }
    }

    enum Preview {
        static var empty: String { tr("preview.empty", "Zacznij od filmu z iPhone\u{2019}a") }
        static var emptyHint: String { tr("preview.emptyHint", "Format dopasuje się do pierwszego nagrania. Możesz też wybrać go sam.") }
        static var large: String { tr("preview.large", "Duży podgląd") }
        static var addVideo: String { tr("preview.addVideo", "Dodaj film") }
        static var useTemplate: String { tr("preview.useTemplate", "Szablon rolki") }
        static var before: String { tr("preview.before", "Przed") }
        static var after: String { tr("preview.after", "Po") }
        static var hold: String { tr("preview.hold", "Przytrzymaj: Przed") }
        static var compare: String { tr("preview.compare", "Porównaj suwakiem") }
        static var previousFrame: String { tr("preview.previousFrame", "Poprzednia klatka") }
        static var nextFrame: String { tr("preview.nextFrame", "Następna klatka") }
        static var play: String { tr("preview.play", "Odtwórz lub zatrzymaj") }
    }

    enum Tracking {
        static var stabilization: String { tr("tracking.stabilization", "Stabilizacja") }
        static var stabilize: String { tr("tracking.stabilize", "Uspokój obraz") }
        static var strength: String { tr("tracking.strength", "Siła") }
        static func crop(_ percent: Int) -> String { tr("tracking.crop", "Kadr przybliżony o %ld%%, żeby ukryć ruchome brzegi.", percent) }
        static var attach: String { tr("tracking.attach", "Przyklej do obiektu") }
        static var position: String { tr("tracking.position", "Podążaj za położeniem") }
        static var positionAndSize: String { tr("tracking.positionAndSize", "Podążaj za położeniem i rozmiarem") }
        static var reframe: String { tr("tracking.reframe", "Śledź wskazany obiekt") }
        static var draw: String { tr("tracking.draw", "Obrysuj obiekt palcem") }
        static var outside: String { tr("tracking.outside", "Ramka jest poza obrazem. Obrysuj coś, co widać w filmie.") }
        static var notVisible: String { tr("tracking.notVisible", "Ustaw głowicę na momencie, w którym widać ten element.") }
        static var lost: String { tr("tracking.lost", "Nie da się śledzić tego obiektu. Obrysuj wyraźniejszy fragment.") }
        static var done: String { tr("tracking.done", "Gotowe. Możesz to cofnąć.") }
        static func partly(_ seconds: Double) -> String { tr("tracking.partly", "Obiekt był widoczny przez %.1f s. Potem zostaje ostatnie położenie.", seconds) }
    }

    enum Cutout {
        static var title: String { tr("cutout.title", "Tło") }
        static var screenColor: String { tr("cutout.screenColor", "Kolor ekranu") }
        static var detect: String { tr("cutout.detect", "Wykryj kolor z brzegu kadru") }
        static var notDetected: String { tr("cutout.notDetected", "Przy brzegu kadru nie widać zielonego ani niebieskiego tła. Wybierz kolor ręcznie.") }
        static var tolerance: String { tr("cutout.tolerance", "Zakres koloru") }
        static var edge: String { tr("cutout.edge", "Krawędź") }
        static var softness: String { tr("cutout.softness", "Miękkość") }
        static var backdrop: String { tr("cutout.backdrop", "Pod spodem") }
        static var blur: String { tr("cutout.blur", "Rozmycie") }
        static var color: String { tr("cutout.color", "Kolor") }
        static var picture: String { tr("cutout.picture", "Zdjęcie") }
        static var needsPicture: String { tr("cutout.needsPicture", "Najpierw dodaj zdjęcie w zakładce Media.") }
        static func mode(_ mode: Kadr.Cutout.Mode, isPicture: Bool) -> String {
            switch mode {
            case .none: tr("cutout.none", "Zostaw")
            case .person: isPicture ? tr("cutout.object", "Wytnij obiekt") : tr("cutout.person", "Wytnij osobę")
            case .screen: tr("cutout.screen", "Zielony ekran")
            }
        }
        static func style(_ style: Backdrop.Style) -> String {
            switch style {
            case .black: tr("backdrop.black", "Czerń")
            case .blur: tr("backdrop.blur", "Rozmyty obraz")
            case .color: tr("backdrop.color", "Kolor")
            case .picture: tr("backdrop.picture", "Zdjęcie")
            }
        }
    }

    enum Highlights {
        static var title: String { tr("highlights.title", "Z długiego nagrania") }
        static var find: String { tr("highlights.find", "Znajdź najlepsze fragmenty") }
        static var select: String { tr("highlights.select", "Wybierz") }
        static var none: String { tr("highlights.none", "Nie ma tu fragmentu o tej długości. Wybierz krótszy przedział.") }
        static var needsText: String { tr("highlights.needsText", "Fragmenty wybieram po tym, co mówisz. Najpierw zamień mowę na tekst, wszystko dzieje się na iPadzie.") }
        static var hint: String { tr("highlights.hint", "Wskażę fragmenty z mocnym początkiem, jednym tematem i domkniętą myślą. Z każdego powstanie osobna pionowa rolka w Twoim stylu, a ten projekt zostanie bez zmian.") }
        static func range(_ from: Int, _ to: Int) -> String { tr("highlights.range", "%ld–%ld s", from, to) }
        static func create(_ count: Int) -> String { tr("highlights.create", "Utwórz rolki (%ld)", count) }
        static func created(_ count: Int) -> String { tr("highlights.created", "Gotowe rolki: %ld. Są na liście projektów.", count) }
        static func reason(_ reason: Highlight.Reason) -> String {
            switch reason {
            case .question: tr("highlights.question", "pytanie na start")
            case .promise: tr("highlights.promise", "mocna zapowiedź")
            case .number: tr("highlights.number", "konkretna liczba")
            case .direct: tr("highlights.direct", "do widza")
            case .lively: tr("highlights.lively", "żywy głos")
            case .focused: tr("highlights.focused", "jeden temat")
            case .complete: tr("highlights.complete", "domknięta myśl")
            }
        }
    }

    enum Takes {
        static var title: String { tr("takes.title", "Powtórki") }
        static var apply: String { tr("takes.apply", "Wytnij powtórki") }
        static var keepAll: String { tr("takes.keepAll", "To nie powtórka, zostaw wszystko") }
        static var hint: String { tr("takes.hint", "Te zdania padły więcej niż raz. Najlepsze ujęcie jest zaznaczone, dotknij innego, jeśli wolisz je.") }
        static var none: String { tr("takes.none", "Brak zdań powiedzianych dwa razy.") }
        static func done(_ count: Int) -> String { tr("takes.done", "Wycięte powtórki: %ld", count) }
    }

    enum Speed {
        static var title: String { tr("speed.title", "Tempo") }
        static var rate: String { tr("speed.rate", "Prędkość") }
        static var curve: String { tr("speed.curve", "Przebieg") }
        static var custom: String { tr("speed.custom", "Własny") }
        static var addPoint: String { tr("speed.addPoint", "Dodaj punkt") }
        static var removePoint: String { tr("speed.removePoint", "Usuń punkt") }
        static func length(_ before: Double, _ after: Double) -> String { tr("speed.length", "Długość: %.1f s → %.1f s", before, after) }
        static func fewFrames(_ rate: Int) -> String { tr("speed.fewFrames", "To nagranie ma %ld kl./s, więc zwolnienie będzie lekko skakać. Do płynnego zwolnienia nagrywaj w 120 lub 240 kl./s.", rate) }
        static func shape(_ shape: SpeedShape) -> String {
            switch shape {
            case .constant: tr("speed.constant", "Stałe tempo")
            case .montage: tr("speed.montage", "Szybko, potem wolno")
            case .slowMiddle: tr("speed.slowMiddle", "Zwolnienie w środku")
            case .fastMiddle: tr("speed.fastMiddle", "Przyspieszenie w środku")
            case .rampUp: tr("speed.rampUp", "Rozpęd")
            case .rampDown: tr("speed.rampDown", "Hamowanie")
            }
        }
    }

    enum Packs {
        static var title: String { tr("packs.title", "Paczki") }
        static var effects: String { tr("packs.effects", "Efekty na film") }
        static var titles: String { tr("packs.titles", "Gotowe napisy") }
        static var graphics: String { tr("packs.graphics", "Grafiki") }
        static var looks: String { tr("packs.looks", "Filtry") }
        static var styles: String { tr("packs.styles", "Style") }
        static var own: String { tr("packs.own", "Moje") }
        static var ownAbout: String { tr("packs.ownAbout", "Zapisane przez Ciebie szablony, napisy, kształty i filtry. Zapis pod tą samą nazwą zastępuje poprzedni.") }
        static var saveTemplate: String { tr("packs.saveTemplate", "Zapisz do paczki „Moje”") }
        static var templateSaved: String { tr("packs.templateSaved", "Zapisane w zakładce Paczki → Moje.") }
        static var share: String { tr("packs.share", "Wyślij jako paczkę") }
        static var prepare: String { tr("packs.prepare", "Przygotuj paczkę z moich elementów") }
        static var nothingToShare: String { tr("packs.nothingToShare", "Nie ma jeszcze nic do wysłania. Zapisz najpierw napis, kształt, filtr albo styl.") }
        static var rename: String { tr("packs.rename", "Zmień nazwę") }
        static var name: String { tr("packs.name", "Nazwa") }
        static var more: String { tr("packs.more", "Filtry z paczek") }
        static var importFile: String { tr("packs.import", "Wgraj paczkę .kadrpack") }
        static var importing: String { tr("packs.importing", "Rozpakowuję paczkę") }
        static var hint: String { tr("packs.hint", "Paczka może mieć filtry, style, gotowe napisy, grafiki, czcionki, efekty i dźwięki. Po wgraniu wszystko pojawia się na swoim miejscu. Aby usunąć paczkę, przesuń ją w lewo.") }
        static var failed: String { tr("packs.failed", "Nie udało się wgrać paczki. Plik jest uszkodzony albo to nie jest paczka Kadru.") }
        static func installed(_ name: String) -> String { tr("packs.installed", "Paczka „%@” jest gotowa.", name) }
        static func contents(looks: Int, styles: Int, titles: Int, graphics: Int, fonts: Int, effects: Int, sounds: Int) -> String {
            tr("packs.contents", "Filtry: %ld, style: %ld, napisy: %ld, grafiki: %ld, czcionki: %ld, efekty: %ld, dźwięki: %ld", looks, styles, titles, graphics, fonts, effects, sounds)
        }
    }

    enum Tool {
        static var film: String { tr("tool.film", "Film") }
        static var overlay: String { tr("tool.overlay", "Nakładka") }
        static var title: String { tr("tool.title", "Tekst") }
        static var sound: String { tr("tool.sound", "Dźwięk") }
        static var crop: String { tr("tool.crop", "Kadruj") }
        static var split: String { tr("tool.split", "Podziel") }
        static var delete: String { tr("tool.delete", "Usuń") }
        static var marker: String { tr("tool.marker", "Znacznik") }
    }

    enum Transform {
        static var turn: String { tr("transform.turn", "Obróć o 90°") }
        static var mirror: String { tr("transform.mirror", "Odbij") }
        static var duplicate: String { tr("transform.duplicate", "Duplikuj") }
        static var title: String { tr("transform.title", "Położenie i animacja") }
        static var addKey: String { tr("transform.addKey", "Dodaj klatkę kluczową") }
        static var removeKey: String { tr("transform.removeKey", "Usuń klatkę kluczową") }
        static var previousKey: String { tr("transform.previousKey", "Poprzednia klatka kluczowa") }
        static var nextKey: String { tr("transform.nextKey", "Następna klatka kluczowa") }
        static var moves: String { tr("transform.moves", "Gotowy ruch kamery") }
        static var scale: String { tr("transform.scale", "Rozmiar") }
        static var x: String { tr("transform.x", "Poziomo") }
        static var y: String { tr("transform.y", "Pionowo") }
        static var rotation: String { tr("transform.rotation", "Obrót") }
        static var opacity: String { tr("transform.opacity", "Krycie") }
        static var linear: String { tr("transform.linear", "Stałe tempo między klatkami") }
        static func move(_ move: CameraMove) -> String {
            switch move {
            case .pushIn: tr("move.pushIn", "Powolny najazd")
            case .pullOut: tr("move.pullOut", "Powolny odjazd")
            case .panLeft: tr("move.panLeft", "W lewo")
            case .panRight: tr("move.panRight", "W prawo")
            case .tiltUp: tr("move.tiltUp", "W górę")
            }
        }
    }

    enum Animation {
        static var title: String { tr("animation.title", "Animacja") }
        static var entrance: String { tr("animation.entrance", "Wejście") }
        static var loop: String { tr("animation.loop", "W trakcie") }
        static var exit: String { tr("animation.exit", "Wyjście") }
        static var length: String { tr("animation.length", "Czas wejścia i wyjścia") }
        static var strength: String { tr("animation.strength", "Siła ruchu") }
        static var play: String { tr("animation.play", "Pokaż animację") }
        static var off: String { tr("animation.off", "Wyłącz") }
        static var countsUp: String { tr("animation.countsUp", "Liczby rosną od zera") }
        static func move(_ move: ElementMove) -> String {
            switch move {
            case .none: tr("move.none", "Brak")
            case .fade: tr("move.fade", "Przenikanie")
            case .soft: tr("move.soft", "Miękko")
            case .pop: tr("move.pop", "Sprężyście")
            case .grow: tr("move.grow", "Powiększanie")
            case .drop: tr("move.drop", "Spadanie z góry")
            case .slideLeft: tr("move.slideLeft", "Z lewej")
            case .slideRight: tr("move.slideRight", "Z prawej")
            case .slideUp: tr("move.slideUp", "Z dołu")
            case .spin: tr("move.spin", "Obrót")
            case .drawRight: tr("move.drawRight", "Rysowanie w prawo")
            case .drawLeft: tr("move.drawLeft", "Rysowanie w lewo")
            case .drawUp: tr("move.drawUp", "Rysowanie w górę")
            case .drawAround: tr("move.drawAround", "Rysowanie dookoła")
            }
        }
        static func loopName(_ loop: ElementLoop) -> String {
            switch loop {
            case .none: tr("loop.none", "Brak")
            case .pulse: tr("loop.pulse", "Pulsowanie")
            case .heartbeat: tr("loop.heartbeat", "Bicie serca")
            case .float: tr("loop.float", "Unoszenie")
            case .sway: tr("loop.sway", "Kołysanie")
            case .wiggle: tr("loop.wiggle", "Drżenie rysunku")
            case .spin: tr("loop.spin", "Obracanie")
            case .blink: tr("loop.blink", "Miganie")
            case .progress: tr("loop.progress", "Postęp przez cały czas")
            }
        }
    }

    enum Templates {
        static var title: String { tr("templates.title", "Szablony filmów") }
        static var newFilm: String { tr("templates.newFilm", "Nowy film z moich nagrań") }
        static var apply: String { tr("templates.apply", "Nałóż na otwarty film") }
        static var save: String { tr("templates.save", "Zapisz ten film jako szablon") }
        static var own: String { tr("templates.own", "Układ zapisany z Twojego filmu") }
        static func shots(_ count: Int) -> String { String(format: tr("templates.shots", "Ujęcia: %ld"), count) }
    }

    enum Search {
        static var prompt: String { tr("search.prompt", "Szukaj we wszystkim") }
        static var none: String { tr("search.none", "Nic nie pasuje. Spróbuj krótszego słowa, na przykład „strzałka” albo „spokój”.") }
        static var sounds: String { tr("search.sounds", "Dźwięki") }
    }

    enum Colors {
        static var title: String { tr("colors.title", "Kolor") }
        static var own: String { tr("colors.own", "Własny kolor") }
        static var fromFilm: String { tr("colors.fromFilm", "Kolory z filmu") }
        static var mine: String { tr("colors.mine", "Moje kolory") }
        static var keep: String { tr("colors.keep", "Zapamiętaj albo usuń ten kolor") }
        static var match: String { tr("colors.match", "Dopasuj do filmu") }
        static var auto: String { tr("colors.auto", "Dopasuj kolory nowych elementów do filmu") }
        static var none: String { tr("colors.none", "Najpierw dodaj film, z którego mam wziąć kolory.") }
    }

    enum Browser {
        static func tab(_ tab: BrowserTab) -> String {
            switch tab {
            case .looks: tr("browser.looks", "Looki")
            case .styles: tr("browser.styles", "Style")
            case .packs: tr("browser.packs", "Paczki")
            case .media: tr("browser.media", "Media")
            case .sounds: tr("browser.sounds", "Dźwięki")
            }
        }
        static var noMedia: String { tr("browser.noMedia", "Tu pojawią się filmy i zdjęcia tego projektu.") }
        static var toMain: String { tr("browser.toMain", "Na koniec filmu") }
        static var toOverlay: String { tr("browser.toOverlay", "Jako nakładka w tym miejscu") }
    }

    enum Timeline {
        static var titles: String { tr("timeline.titles", "Tytuły") }
        static var overlays: String { tr("timeline.overlays", "Nakładki") }
        static var overlaysLong: String { tr("timeline.overlaysLong", "Nakładki (wstawki, screeny, B-roll)") }
        static var overlaysHint: String { tr("timeline.overlaysHint", "Obraz nad głównym filmem. Głos leci dalej.") }
        static var video: String { tr("timeline.video", "Film") }
        static var music: String { tr("timeline.music", "Muzyka") }
        static var ambient: String { tr("timeline.ambient", "Ambient") }
        static var sfx: String { tr("timeline.sfx", "SFX") }
        static var split: String { tr("timeline.split", "Podziel (S)") }
        static var cut: String { tr("timeline.cut", "Usuń (X)") }
        static var marker: String { tr("timeline.marker", "Znacznik (M)") }
        static var addVideo: String { tr("timeline.addVideo", "Film") }
        static var addOverlay: String { tr("timeline.addOverlay", "Nakładka") }
        static var addTitle: String { tr("timeline.addTitle", "Tytuł") }
        static var addSound: String { tr("timeline.addSound", "Dźwięk") }
        static var titleText: String { tr("timeline.titleText", "Tekst tytułu") }
        static var titleBehind: String { tr("timeline.titleBehind", "Za sylwetką mówcy") }
        static var transition: String { tr("timeline.transition", "Przejście") }
        static var transitionLength: String { tr("timeline.transitionLength", "Długość przejścia") }
        static var audioOffset: String { tr("timeline.audioOffset", "J-cut / L-cut") }
        static var audioOffsetHint: String { tr("timeline.audioOffsetHint", "W lewo: głos wchodzi przed obrazem (J). W prawo: poprzedni głos zostaje dłużej (L).") }
        static var clipStart: String { tr("timeline.clipStart", "Początek") }
        static var clipEnd: String { tr("timeline.clipEnd", "Koniec") }
        static var fit: String { tr("timeline.fit", "Pokaż cały kadr") }
        static var moveLeft: String { tr("timeline.moveLeft", "Wcześniej") }
        static var moveRight: String { tr("timeline.moveRight", "Później") }
        static var layout: String { tr("timeline.layout", "Układ") }
        static var corners: String { tr("timeline.corners", "Zaokrąglenie") }
        static var shadow: String { tr("timeline.shadow", "Cień") }
        static var border: String { tr("timeline.border", "Cienka ramka 1 px") }
        static var size: String { tr("timeline.size", "Rozmiar") }
        static var lightOnly: String { tr("timeline.lightOnly", "Tylko światło (czarne znika)") }
        static var appliesLook: String { tr("timeline.appliesLook", "Kolor jak w głównym filmie") }
        static var duration: String { tr("timeline.duration", "Czas trwania") }
        static var fadeIn: String { tr("timeline.fadeIn", "Fade in") }
        static var fadeOut: String { tr("timeline.fadeOut", "Fade out") }
        static var loop: String { tr("timeline.loop", "Zapętlaj bez szwu") }
        static var zoomIn: String { tr("timeline.zoomIn", "Przybliż oś") }
        static var zoomOut: String { tr("timeline.zoomOut", "Oddal oś") }
        static var selected: String { tr("timeline.selected", "Zaznaczony element") }

        static func layoutName(_ layout: OverlayLayout) -> String {
            switch layout {
            case .framed: tr("layout.framed", "Karta w kadrze")
            case .fullscreen: tr("layout.fullscreen", "Pełny ekran")
            case .pipTopLeading: tr("layout.pipTopLeading", "Małe okno, góra lewo")
            case .pipTopTrailing: tr("layout.pipTopTrailing", "Małe okno, góra prawo")
            case .pipBottomLeading: tr("layout.pipBottomLeading", "Małe okno, dół lewo")
            case .pipBottomTrailing: tr("layout.pipBottomTrailing", "Małe okno, dół prawo")
            case .splitSide: tr("layout.splitSide", "Podział obok siebie")
            case .splitStack: tr("layout.splitStack", "Podział góra / dół")
            }
        }
    }

    enum Transcript {
        static func fillersCut(_ count: Int) -> String { tr("transcript.fillersCut", "Wycięte wypełniacze: %ld", count) }
        static var transcribe: String { tr("transcript.transcribe", "Generuj napisy") }
        static var firstTime: String { tr("transcript.firstTime", "Za pierwszym razem pobierze się model mowy (626 MB, najlepiej przez Wi-Fi) i przygotuje się kilka minut. Nie zamykaj wtedy Kadru. Potem działa offline.") }
        static func again(_ count: Int) -> String { tr("transcript.again", "Napisy gotowe, słów: %ld", count) }
        static var importOrPaste: String { tr("transcript.importOrPaste", "Import / wklej") }
        static var fillers: String { tr("transcript.fillers", "Wytnij yyy, eee") }
        static var keywords: String { tr("transcript.keywords", "Wyróżnij kluczowe") }
        static var pauses: String { tr("transcript.pauses", "Pauzy od") }
        static var dynamic: String { tr("transcript.dynamic", "Dynamiczny (IG)") }
        static var natural: String { tr("transcript.natural", "Naturalny (Esej)") }
        static var apply: String { tr("transcript.apply", "Wytnij pauzy") }
        static var restore: String { tr("transcript.restore", "Przywróć pauzy") }
        static var toolCut: String { tr("transcript.toolCut", "Wytnij") }
        static var toolEmphasize: String { tr("transcript.toolEmphasize", "Wyróżnij") }
        static var toolSeek: String { tr("transcript.toolSeek", "Przejdź") }
        static var empty: String { tr("transcript.empty", "Montuj film, usuwając słowa") }
        static var emptyHint: String { tr("transcript.emptyHint", "Wygeneruj napisy na iPadzie, zaimportuj .srt / .vtt / .json albo wklej gotowy tekst.") }
        static var cutSentence: String { tr("transcript.cutSentence", "Wytnij zdanie") }
        static var restoreSentence: String { tr("transcript.restoreSentence", "Przywróć zdanie") }
        static var editWord: String { tr("transcript.editWord", "Popraw słowo") }
        static var file: String { tr("transcript.file", "Wybierz plik .srt / .vtt / .json / .txt") }
        static var fileHint: String { tr("transcript.fileHint", "Napisy z Whispera na iPadzie, whisper.cpp lub innego programu.") }
        static var paste: String { tr("transcript.paste", "Wklej tekst") }
        static var pasteHint: String { tr("transcript.pasteHint", "Kadr wykryje mowę i rozłoży zdania w czasie. Tekst zostaje dokładnie taki, jak go wkleisz.") }
        static var fromClipboard: String { tr("transcript.fromClipboard", "Wklej ze schowka") }
        static var align: String { tr("transcript.align", "Dopasuj do mowy") }
        static var refine: String { tr("transcript.refine", "Doprecyzuj dopasowanie") }
        static var refineHint: String { tr("transcript.refineHint", "Używa pobranego modelu WhisperKit jako punktów kotwiczących.") }
        static var source: String { tr("transcript.source", "Nagranie") }
        static var model: String { tr("transcript.model", "Model mowy") }
        static var modelAccurate: String { tr("transcript.modelAccurate", "Dokładny (large-v3, 626 MB)") }
        static var modelTurbo: String { tr("transcript.modelTurbo", "Szybszy (large-v3 turbo)") }
        static var modelQuick: String { tr("transcript.modelQuick", "Mały i szybki (więcej błędów)") }
        static var modelReady: String { tr("transcript.modelReady", "Pobrany, działa offline") }
        static var modelNotReady: String { tr("transcript.modelNotReady", "Pobierze się przy pierwszej transkrypcji") }
        static var modelDelete: String { tr("transcript.modelDelete", "Usuń model z iPada") }
        static var fillerList: String { tr("transcript.fillerList", "Wypełniacze (po przecinku)") }
    }

    enum Reel {
        static var needsVideo: String { tr("reel.needsVideo", "Dodaj film do slotu z mówioną częścią (01, 02 lub 04).") }
        static var title: String { tr("reel.title", "Szablon rolki") }
        static var build: String { tr("reel.build", "Zbuduj podgląd") }
        static var toTimeline: String { tr("reel.toTimeline", "Na oś czasu") }
        static var add: String { tr("reel.add", "Dodaj") }
        static var replace: String { tr("reel.replace", "Zmień") }
        static var automatic: String { tr("reel.automatic", "Zrobi się samo") }
        static func length(_ seconds: Int) -> String { tr("reel.length", "ok. %ld s", seconds) }
        static var sound: String { tr("reel.sound", "Pasujący dźwięk") }
    }

    enum Presets {
        static func saved(_ name: String) -> String { tr("presets.saved", "Zapisano preset: %@", name) }
        static var importFailed: String { tr("presets.importFailed", "To nie jest prawidłowy plik .kadrpreset.") }
        static var title: String { tr("presets.title", "Presety") }
        static var recipes: String { tr("presets.recipes", "Przepisy na montaż") }
        static var mine: String { tr("presets.mine", "Moje presety") }
        static var save: String { tr("presets.save", "Zapisz jako mój styl") }
        static var name: String { tr("presets.name", "Nazwa presetu") }
        static var importFile: String { tr("presets.importFile", "Importuj .kadrpreset") }
        static var sample: String { tr("presets.sample", "Dobry kadr") }
        static var hint: String { tr("presets.hint", "Zmienia kolor, czcionki, ruch, pauzy i dźwięk naraz. Możesz cofnąć.") }
    }

    enum Color {
        static var title: String { tr("color.title", "Kolor") }
        static var auto: String { tr("color.auto", "Przeanalizuj kadry i zaproponuj look") }
        static var intensity: String { tr("color.intensity", "Siła looku") }
        static var basic: String { tr("color.basic", "Korekcja") }
        static var exposure: String { tr("color.exposure", "Ekspozycja") }
        static var contrast: String { tr("color.contrast", "Kontrast") }
        static var highlights: String { tr("color.highlights", "Światła") }
        static var shadows: String { tr("color.shadows", "Cienie") }
        static var temperature: String { tr("color.temperature", "Temperatura") }
        static var tint: String { tr("color.tint", "Tinta") }
        static var saturation: String { tr("color.saturation", "Nasycenie") }
        static var wheels: String { tr("color.wheels", "Koła koloru") }
        static var midtones: String { tr("color.midtones", "Środek") }
        static var scope: String { tr("color.scope", "Wykres jasności") }
        static var noLook: String { tr("color.noLook", "Bez looku") }
        static func lookName(_ look: LookPreset) -> String {
            switch look {
            case .cleanWarm: tr("look.cleanWarm", "Czysty")
            case .essayWarm: tr("look.essayWarm", "Ciepły esej")
            case .goldenCottage: tr("look.goldenCottage", "Złota chatka")
            case .analogDesk: tr("look.analogDesk", "Rzemiosło")
            case .warmMinimal: tr("look.warmMinimal", "Ciepły minimal")
            case .nostalgia35: tr("look.nostalgia35", "35 mm")
            case .noir: tr("look.noir", "Noir")
            case .morning: tr("look.morning", "Poranek")
            case .nightLamp: tr("look.nightLamp", "Nocna lampka")
            }
        }
        static var film: String { tr("color.film", "Film") }
        static var bloom: String { tr("color.bloom", "Bloom") }
        static var halation: String { tr("color.halation", "Halacja") }
        static var grain: String { tr("color.grain", "Ziarno") }
        static var grainChroma: String { tr("color.grainChroma", "Kolor ziarna") }
        static var vignette: String { tr("color.vignette", "Winieta") }
        static var aces: String { tr("color.aces", "Krzywa ACES") }
        static var shadowWarmth: String { tr("color.shadowWarmth", "Ciepło cieni") }
        static var highlightWarmth: String { tr("color.highlightWarmth", "Ciepło świateł") }
        static var lut: String { tr("color.lut", "LUT 3D (.cube)") }
        static var lutImport: String { tr("color.lutImport", "Importuj .cube") }
        static var lutMix: String { tr("color.lutMix", "Siła LUT") }
        static var accept: String { tr("color.accept", "Zastosuj") }
        static var acceptRecipe: String { tr("color.acceptRecipe", "Zastosuj cały przepis") }
        static var strength: String { tr("color.strength", "Siła propozycji") }
        static var analysing: String { tr("color.analysing", "Oglądam 6 kadrów\u{2026}") }
        static var bestRecipe: String { tr("color.bestRecipe", "Najlepiej pasuje") }
        static var median: String { tr("color.median", "Mediana jasności") }
        static var clipped: String { tr("color.clipped", "Przepalone") }
        static var range: String { tr("color.range", "Rozpiętość") }
        static var deep: String { tr("color.deep", "Głębokie cienie") }
    }

    enum Captions {
        static var title: String { tr("captions.title", "Napisy") }
        static var visible: String { tr("captions.visible", "Pokaż napisy") }
        static var style: String { tr("captions.style", "Animacja") }
        static var font: String { tr("captions.font", "Czcionka") }
        static var box: String { tr("captions.box", "Etykieta pod tekstem") }
        static var boxColor: String { tr("captions.boxColor", "Kolor etykiety") }
        static var outline: String { tr("captions.outline", "Obrys liter") }
        static var uppercase: String { tr("captions.uppercase", "WIELKIE LITERY") }
        static var fix: String { tr("captions.fix", "Popraw ten napis") }
        static var accentFont: String { tr("captions.accentFont", "Czcionka akcentu") }
        static var importFont: String { tr("captions.importFont", "Importuj .ttf / .otf") }
        static var emphasis: String { tr("captions.emphasis", "Co wyróżniać") }
        static var activeWord: String { tr("captions.activeWord", "Aktywne słowo") }
        static var keywords: String { tr("captions.keywords", "Kluczowe słowa") }
        static var size: String { tr("captions.size", "Rozmiar") }
        static var weight: String { tr("captions.weight", "Grubość") }
        static var italic: String { tr("captions.italic", "Kursywa") }
        static var tracking: String { tr("captions.tracking", "Odstęp liter") }
        static var lineSpacing: String { tr("captions.lineSpacing", "Odstęp wierszy") }
        static var wrap: String { tr("captions.wrap", "Bezpieczne zawijanie") }
        static var position: String { tr("captions.position", "Położenie w pionie") }
        static var shadow: String { tr("captions.shadow", "Miękki cień") }
        static var words: String { tr("captions.words", "Słów na raz") }
        static var textColor: String { tr("captions.textColor", "Kolor tekstu") }
        static var accentColor: String { tr("captions.accentColor", "Kolor akcentu") }
        static var editsTitle: String { tr("captions.editsTitle", "Styl zaznaczonego tytułu") }
        static var sample: String { tr("captions.sample", "Zażółć gęślą jaźń") }
        static var missing: String { tr("captions.missing", "czcionka systemowa") }

        static func styleName(_ style: CaptionAnimationStyle) -> String {
            switch style {
            case .fadeLift: tr("captions.fadeLift", "Miękkie uniesienie")
            case .baselineReveal: tr("captions.baselineReveal", "Zza linii bazowej")
            case .trackingCollapse: tr("captions.trackingCollapse", "Zbiegające się litery")
            case .typewriterSoft: tr("captions.typewriterSoft", "Spokojna maszyna")
            case .activeWordGlow: tr("captions.activeWordGlow", "Aktywne słowo")
            case .activeWordUnderline: tr("captions.activeWordUnderline", "Rysowane podkreślenie")
            case .handDrawnUnderline: tr("captions.handDrawnUnderline", "Odręczna kreska")
            case .markerHighlight: tr("captions.markerHighlight", "Zakreślacz")
            case .editorialItalicSwap: tr("captions.editorialItalicSwap", "Kursywa szeryfowa")
            case .behindSpeakerChapter: tr("captions.behindSpeakerChapter", "Za sylwetką mówcy")
            }
        }

        static func category(_ category: FontCategory) -> String {
            switch category {
            case .serif: tr("fonts.serif", "Szeryfowe / filmowe")
            case .sans: tr("fonts.sans", "Bezszeryfowe / nowoczesne")
            case .handwritten: tr("fonts.handwritten", "Ręczne / notatnikowe")
            case .mono: tr("fonts.mono", "Mono / datowniki")
            case .user: tr("fonts.user", "Moje czcionki")
            }
        }
    }

    enum Motion {
        static var title: String { tr("motion.title", "Ruch") }
        static var zoom: String { tr("motion.zoom", "Zoom kadru") }
        static var none: String { tr("motion.none", "Bez ruchu") }
        static var punchIn: String { tr("motion.punchIn", "Punch-in") }
        static var breathing: String { tr("motion.breathing", "Oddychanie") }
        static var amount: String { tr("motion.amount", "Skala") }
        static var every: String { tr("motion.every", "Co który fragment") }
        static var spring: String { tr("motion.spring", "Sprężyna") }
        static var curve: String { tr("motion.curve", "Krzywa prędkości") }
        static var curveHint: String { tr("motion.curveHint", "Przeciągnij uchwyty palcem lub Apple Pencil.") }
        static var transitions: String { tr("motion.transitions", "Domyślne przejście") }
        static var applyToAll: String { tr("motion.applyToAll", "Ustaw między wszystkimi klipami") }
        static var optional: String { tr("motion.optional", "dynamiczne") }
        static var reframe: String { tr("motion.reframe", "Śledź mówcę w kadrze") }
        static var reframeHint: String { tr("motion.reframeHint", "Dla poziomych nagrań w formacie 9:16.") }
        static var reframed: String { tr("motion.reframed", "Kadr podąża za mówcą.") }
        static var noSubject: String { tr("motion.noSubject", "Nie znalazłem osoby w tym nagraniu.") }

        static func transition(_ kind: TransitionKind) -> String {
            switch kind {
            case .cut: tr("transition.cut", "Twarde cięcie")
            case .filmDissolve: tr("transition.filmDissolve", "Film Dissolve")
            case .lumaFade: tr("transition.lumaFade", "Luma Fade")
            case .softFilmFlash: tr("transition.softFilmFlash", "Film Flash")
            case .gentleZoom: tr("transition.gentleZoom", "Miękki zoom")
            case .whipPan: tr("transition.whipPan", "Whip Pan")
            }
        }
    }

    enum Audio {
        static var title: String { tr("audio.title", "Dźwięk") }
        static var imported: String { tr("audio.imported", "Moje pliki") }
        static func synced(_ offset: Double, _ confidence: Int) -> String { tr("audio.synced", "Zsynchronizowano: %.2f s, pewność %ld%%", offset, confidence) }
        static var needsMusic: String { tr("audio.needsMusic", "Najpierw dodaj muzykę.") }
        static func beatsFound(_ count: Int) -> String { tr("audio.beatsFound", "Znalezione uderzenia: %ld", count) }
        static var beat: String { tr("audio.beat", "Rytm") }
        static var voice: String { tr("audio.voice", "Głos") }
        static var mastering: String { tr("audio.mastering", "Mastering głosu (-14 LUFS)") }
        static var preset: String { tr("audio.preset", "Mikrofon") }
        static var highPass: String { tr("audio.highPass", "Filtr dolny") }
        static var deEss: String { tr("audio.deEss", "De-esser") }
        static var isolation: String { tr("audio.isolation", "Izolacja głosu") }
        static var noise: String { tr("audio.noise", "Redukcja szumu") }
        static var presence: String { tr("audio.presence", "Obecność") }
        static var ratio: String { tr("audio.ratio", "Kompresja") }
        static var external: String { tr("audio.external", "Dźwięk z zewnętrznego mikrofonu") }
        static var externalHint: String { tr("audio.externalHint", "WAV lub M4A, np. z PreSonus Studio 24c. Kadr dopasuje go po fali do dźwięku z iPhone\u{2019}a.") }
        static var externalAdd: String { tr("audio.externalAdd", "Wybierz i zsynchronizuj") }
        static var externalRemove: String { tr("audio.externalRemove", "Wróć do dźwięku z iPhone\u{2019}a") }
        static var externalOffset: String { tr("audio.externalOffset", "Ręczna korekta") }
        static var ducking: String { tr("audio.ducking", "Auto-ducking pod głos") }
        static var attack: String { tr("audio.attack", "Atak") }
        static var release: String { tr("audio.release", "Powrót") }
        static var musicReduction: String { tr("audio.musicReduction", "Ściszenie muzyki") }
        static var ambientReduction: String { tr("audio.ambientReduction", "Ściszenie ambientu") }
        static var library: String { tr("audio.library", "Biblioteka dźwięków") }
        static var libraryOpen: String { tr("audio.libraryOpen", "Otwórz bibliotekę") }
        static var importFiles: String { tr("audio.importFiles", "Importuj .wav / .m4a / .mp3") }
        static var favorites: String { tr("audio.favorites", "Ulubione") }
        static var mood: String { tr("audio.mood", "Nastrój") }
        static var search: String { tr("audio.search", "Szukaj") }
        static var allMoods: String { tr("audio.allMoods", "Wszystkie") }
        static var noResults: String { tr("audio.noResults", "Brak dźwięków dla tego wyboru.") }
        static var tracks: String { tr("audio.tracks", "Ścieżki") }
        static var autoSFX: String { tr("audio.autoSFX", "Automatyczne SFX") }
        static var autoSFXHint: String { tr("audio.autoSFXHint", "Dźwięki przy wejściach nakładek, tytułów i wyróżnionych słów.") }
        static var onOverlay: String { tr("audio.onOverlay", "Nakładka") }
        static var onTitle: String { tr("audio.onTitle", "Tytuł") }
        static var onKeyword: String { tr("audio.onKeyword", "Wyróżnione słowo") }
        static var onTransition: String { tr("audio.onTransition", "Przejście") }
        static var beats: String { tr("audio.beats", "Rytm muzyki") }
        static var beatMarkers: String { tr("audio.beatMarkers", "Znaczniki na uderzeniach") }
        static var beatSnap: String { tr("audio.beatSnap", "Dopasuj cięcia do rytmu") }
        static var empty: String { tr("audio.empty", "Tu jeszcze nic nie ma. Zaimportuj własne pliki.") }

        static func presetName(_ preset: VoicePreset) -> String {
            switch preset {
            case .iphone: tr("audio.presetIphone", "Głos z iPhone\u{2019}a")
            case .externalMic: tr("audio.presetExternal", "Zewnętrzny mikrofon (PreSonus)")
            case .vocalGuitar: tr("audio.presetGuitar", "Wokal i gitara")
            case .reverberant: tr("audio.presetReverb", "Nagranie z pogłosem")
            }
        }

        static func lane(_ lane: AudioLane) -> String {
            switch lane {
            case .music: Timeline.music
            case .ambient: Timeline.ambient
            case .sfx: Timeline.sfx
            }
        }
    }

    enum Export {
        static var title: String { tr("export.title", "Eksport") }
        static var video: String { tr("export.video", "Film") }
        static var start: String { tr("export.start", "Eksportuj film") }
        static var codec: String { tr("export.codec", "Kodek") }
        static var hevc: String { tr("export.hevc", "HEVC (zalecany)") }
        static var h264: String { tr("export.h264", "H.264") }
        static var resolution: String { tr("export.resolution", "Rozdzielczość") }
        static var quality: String { tr("export.quality", "Jakość (Mb/s)") }
        static var frameRate: String { tr("export.frameRate", "Klatki na sekundę") }
        static var files: String { tr("export.files", "Napisy i lista cięć") }
        static var srt: String { tr("export.srt", "Napisy .srt (YouTube)") }
        static var vtt: String { tr("export.vtt", "Napisy .vtt") }
        static var fcpxml: String { tr("export.fcpxml", "Lista cięć .fcpxml") }
        static var passthrough: String { tr("export.passthrough", "Audio Passthrough Remux") }
        static var passthroughHint: String { tr("export.passthroughHint", "Podmienia tylko dźwięk w oryginalnym klipie. Obraz bez ponownej kompresji, Dolby Vision zostaje.") }
        static var saveToPhotos: String { tr("export.saveToPhotos", "Zapisz w Zdjęciach") }
        static var savedToPhotos: String { tr("export.savedToPhotos", "Zapisano w Zdjęciach.") }
        static var ready: String { tr("export.ready", "Plik gotowy") }
        static var photosDenied: String { tr("export.photosDenied", "Brak zgody na zapis w Zdjęciach. Włącz ją w Ustawieniach iPada.") }
    }

    enum Settings {
        static var title: String { tr("settings.title", "Projekty i ustawienia") }
        static var privacy: String { tr("settings.privacy", "Kadr działa w 100% na iPadzie. Sieć służy tylko do jednorazowego pobrania modelu mowy.") }
        static var shortcuts: String { tr("settings.shortcuts", "Skróty klawiszowe") }
        static var shortcutsList: String { tr("settings.shortcutsList", "Spacja: odtwórz · S: podziel · X lub Backspace: usuń · M: znacznik · ⌘Z / ⇧⌘Z: cofnij i ponów · ← / →: klatka") }
        static var transcription: String { tr("settings.transcription", "Transkrypcja") }
    }

    enum Format {
        static var title: String { tr("format.title", "Format") }
        static var automatic: String { tr("format.automatic", "Teraz: automatycznie, według pierwszego nagrania") }
        static func use(_ shape: AspectPreset) -> String {
            switch shape {
            case .youtube: tr("format.youtube", "YouTube")
            case .reels, .shorts, .tiktok: tr("format.reels", "Rolki")
            case .portrait: tr("format.portrait", "Post")
            case .square: tr("format.square", "Kwadrat")
            case .classic: tr("format.classic", "Klasyczny")
            case .cinema: tr("format.cinema", "Kino")
            }
        }
        static func screen(_ screen: AspectPreset) -> String {
            switch screen {
            case .shorts: "Shorts"
            case .tiktok: "TikTok"
            default: "Reels"
            }
        }
    }

    enum Crop {
        static var title: String { tr("crop.title", "Kadruj") }
        static func film(_ ratio: String) -> String { tr("crop.film", "Jak film (%@)", ratio) }
        static var free: String { tr("crop.free", "Dowolnie") }
        static var whole: String { tr("crop.whole", "Cały kadr") }
        static var hint: String { tr("crop.hint", "Przeciągnij rogi albo przesuń ramkę. Inny kształt niż format filmu zostanie pokazany w całości, z tłem dookoła.") }
    }

    enum Scan {
        static var title: String { tr("scan.title", "Skan dla Claude") }
        static var intro: String { tr("scan.intro", "Popracuj w aplikacji tak jak zwykle. Kadr zapisuje w tle, co się dzieje: zacięcia, błędy i czas działania. Na koniec zrób skan i wyślij plik do Claude.") }
        static func steps(_ done: Int, _ all: Int) -> String { tr("scan.steps", "Co wypróbować (%ld z %ld)", done, all) }
        static var notes: String { tr("scan.notes", "Co Ci przeszkadzało?") }
        static var notesHint: String { tr("scan.notesHint", "Na przykład: podgląd rwał przy napisach, nie mogę znaleźć przycisku…") }
        static var scan: String { tr("scan.scan", "Skan") }
        static var start: String { tr("scan.start", "Skanuj aplikację i przygotuj plik") }
        static var journalOnly: String { tr("scan.journalOnly", "Tylko dziennik, bez sprawdzania") }
        static var ready: String { tr("scan.ready", "Plik jest gotowy") }
        static var send: String { tr("scan.send", "Udostępnij plik") }
        static var copy: String { tr("scan.copy", "Skopiuj treść") }
        static var copied: String { tr("scan.copied", "Skopiowano") }
        static var sendHint: String { tr("scan.sendHint", "Wybierz „Zachowaj w Plikach” i dołącz plik do rozmowy z Claude. W pliku nie ma nagrań ani transkrypcji, a nazwy projektów i plików są usunięte. Są w nim Twoje uwagi.") }
        static var results: String { tr("scan.results", "Wyniki sprawdzenia") }

        static func step(_ step: GuideStep) -> String {
            switch step {
            case .addFilm: tr("guide.addFilm", "Dodaj nagranie z iPhone\u{2019}a")
            case .play: tr("guide.play", "Obejrzyj film przez kilkanaście sekund")
            case .crop: tr("guide.crop", "Zmień format i wykadruj ujęcie")
            case .transcribe: tr("guide.transcribe", "Zrób transkrypcję")
            case .cutWords: tr("guide.cutWords", "Wytnij słowa i pauzy")
            case .look: tr("guide.look", "Zmień wygląd obrazu")
            case .sound: tr("guide.sound", "Dodaj muzykę lub ambient")
            case .cutout: tr("guide.cutout", "Wytnij osobę z tła")
            case .steady: tr("guide.steady", "Uspokój ruchome ujęcie")
            case .speed: tr("guide.speed", "Zmień tempo ujęcia")
            case .reels: tr("guide.reels", "Zrób rolki z długiego nagrania")
            case .export: tr("guide.export", "Wyeksportuj film")
            }
        }

        static func how(_ step: GuideStep) -> String {
            switch step {
            case .addFilm: tr("guide.addFilm.how", "Plus pod podglądem. Najlepiej takie, na którym mówisz do kamery.")
            case .play: tr("guide.play.how", "Zwróć uwagę, czy obraz nie rwie i czy głos zgadza się z ustami.")
            case .crop: tr("guide.crop.how", "Format na górnym pasku, Kadruj to ikona ramki pod podglądem.")
            case .transcribe: tr("guide.transcribe.how", "Zakładka Tekst, przycisk Transkrybuj. Za pierwszym razem pobierze model mowy, włącz Wi-Fi.")
            case .cutWords: tr("guide.cutWords.how", "W Tekście dotknij słów w trybie Wytnij, potem użyj Wytnij pauzy.")
            case .look: tr("guide.look.how", "Zakładka Kolor, wybierz look z lewej strony i przytrzymaj Przed / Po.")
            case .sound: tr("guide.sound.how", "Zakładka Dźwięk, lista z lewej strony.")
            case .cutout: tr("guide.cutout.how", "Dotknij klipu na osi czasu, z prawej wybierz Ruch, potem Wytnij osobę. Sprawdź włosy i dłonie.")
            case .steady: tr("guide.steady.how", "W tym samym miejscu włącz Uspokój obraz.")
            case .speed: tr("guide.speed.how", "Też w zakładce Ruch, przy zaznaczonym klipie.")
            case .reels: tr("guide.reels.how", "Po transkrypcji: zakładka Rolka, Znajdź najlepsze fragmenty.")
            case .export: tr("guide.export.how", "Przycisk Eksport w prawym górnym rogu. Obejrzyj gotowy plik w Zdjęciach.")
            }
        }
    }

    enum Check {
        static var running: String { tr("check.running", "Sprawdzam…") }
        static var hint: String { tr("check.hint", "Trwa kilka minut, zależnie od iPada i filmu. Używa pierwszych sekund otwartego projektu, niczego w nim nie zmienia i nic nie wysyła.") }
        static var device: String { tr("check.device", "Urządzenie") }
        static var graphics: String { tr("check.graphics", "Obraz (Metal)") }
        static var noGraphics: String { tr("check.noGraphics", "Układ graficzny nie odpowiada.") }
        static var fonts: String { tr("check.fonts", "Czcionki") }
        static var sounds: String { tr("check.sounds", "Biblioteka dźwięków") }
        static var film: String { tr("check.film", "Materiał do sprawdzenia") }
        static var yourFilm: String { tr("check.yourFilm", "Otwarty projekt") }
        static var sampleFilm: String { tr("check.sampleFilm", "Film testowy, bo projekt jest pusty") }
        static var export: String { tr("check.export", "Eksport 1080p") }
        static var export4K: String { tr("check.export4K", "Eksport 4K") }
        static var person: String { tr("check.person", "Wykrywanie osoby") }
        static var skipped: String { tr("check.skipped", "Pominięte: potrzebny jest film z głosem do 3 minut i pobrany model mowy") }
        static var notAvailable: String { tr("check.notAvailable", "Niedostępne na tym iPadzie") }
        static var silent: String { tr("check.silent", "W wyeksportowanym pliku jest cisza") }
        static func missing(_ names: String) -> String { tr("check.missing", "Brakuje: %@", names) }
        static func free(_ gigabytes: Double) -> String { tr("check.free", "wolne %.0f GB", gigabytes) }
        static func seconds(_ seconds: Double) -> String { tr("check.seconds", "Zajęło %.1f s", seconds) }
        static func speed(_ width: Int, _ height: Int, _ factor: Double) -> String { tr("check.speed", "%ld × %ld, %.1f× tempa filmu", width, height, factor) }
        static func wrongLength(_ found: Double, _ planned: Double) -> String { tr("check.wrongLength", "Plik ma %.1f s zamiast %.1f s", found, planned) }
        static func motion(_ frames: Int, _ seconds: Double, _ crop: Int) -> String { tr("check.motion", "%ld klatek w %.1f s, przybliżenie %ld%%", frames, seconds, crop) }
        static func personShare(_ percent: Int) -> String { tr("check.personShare", "Osoba zajmuje %ld%% kadru", percent) }
        static func words(_ count: Int, _ seconds: Double) -> String { tr("check.words", "Słów: %ld w %.1f s", count, seconds) }
    }

    enum AutoLook {
        static var night: String { tr("autolook.night", "Nocne, ciemne wnętrze") }
        static var dark: String { tr("autolook.dark", "Mocno niedoświetlone") }
        static var slightlyDark: String { tr("autolook.slightlyDark", "Lekko niedoświetlone") }
        static var wellExposed: String { tr("autolook.wellExposed", "Dobrze naświetlone") }
        static var bright: String { tr("autolook.bright", "Bardzo jasne") }
        static var coolLight: String { tr("autolook.cool", "chłodne światło dzienne") }
        static var neutralLight: String { tr("autolook.neutral", "neutralny balans bieli") }
        static var warmLight: String { tr("autolook.warm", "ciepłe światło") }
        static var veryWarmLight: String { tr("autolook.veryWarm", "bardzo ciepłe światło wieczorne") }
        static var greenCast: String { tr("autolook.green", "zielonkawa dominanta świetlówki") }
        static var magentaCast: String { tr("autolook.magenta", "lekka dominanta magenty") }
        static func clipped(_ percent: Int) -> String { tr("autolook.clipped", "przepalone światła (%ld%%)", percent) }
        static var flat: String { tr("autolook.flat", "płaski kontrast") }
        static var harsh: String { tr("autolook.harsh", "bardzo mocny kontrast") }
        static var sdr: String { tr("autolook.sdr", "SDR 8-bit") }
        static var dolbyVision: String { tr("autolook.dolby", "HDR Dolby Vision") }
        static var pq: String { tr("autolook.pq", "HDR PQ") }
        static var cinematic: String { tr("autolook.cinematic", "Tryb Filmowy") }
    }
}

enum KadrError: LocalizedError, Equatable {
    case cannotReadFrames, noVideoTrack, noAudioTrack, emptyTimeline, metalUnavailable
    case fontNotReadable, syncFailed, noSpeech, modelDownload, modelMissing
    case exportFailed(String)

    var errorDescription: String? {
        switch self {
        case .cannotReadFrames: L.Errors.noFrames
        case .noVideoTrack: L.Errors.noVideo
        case .noAudioTrack: L.Errors.noAudio
        case .emptyTimeline: L.Errors.emptyTimeline
        case .metalUnavailable: L.Errors.metal
        case .fontNotReadable: L.Errors.font
        case .syncFailed: L.Errors.syncFailed
        case .noSpeech: L.Errors.noSpeech
        case .modelDownload: L.Errors.modelDownload
        case .modelMissing: L.Errors.modelMissing
        case .exportFailed(let reason): L.Errors.export(reason)
        }
    }
}
