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
        static var notSaved: String { tr("errors.notSaved", "Nie udało się zapisać filmu, więc zostaje otwarty. Najczęściej brakuje miejsca na iPadzie: zwolnij je w Projekty → Miejsce na iPadzie. Kadr zapisze film przy następnej zmianie.") }
        /// A full disk in plain words; the rest as the system says it
        static func plain(_ error: Error) -> String {
            let all = [error as NSError, (error as NSError).userInfo[NSUnderlyingErrorKey] as? NSError].compactMap { $0 }
            let full = ["\(NSCocoaErrorDomain) \(NSFileWriteOutOfSpaceError)", "\(NSPOSIXErrorDomain) 28", "AVFoundationErrorDomain -11807"]
            let isFull = all.contains { full.contains("\($0.domain) \($0.code)") }
            return isFull ? tr("errors.full", "Na iPadzie brakuje miejsca. Zwolnij je w Projekty → Miejsce na iPadzie i spróbuj jeszcze raz.") : error.localizedDescription
        }
        static var otherKind: String { tr("errors.otherKind", "W miejsce filmu potrzebny jest film, a w miejsce zdjęcia zdjęcie.") }
        static var interruptedCaptions: String { tr("errors.interruptedCaptions", "Tworzenie napisów się przerwało, bo iPad zatrzymał Kadr w tle. Zostaw Kadr otwarty i naciśnij „Generuj napisy” jeszcze raz. Gotowe nagrania nie będą słuchane drugi raz.") }
        static func missingSound(_ name: String) -> String { tr("errors.missingSound", "Brakuje dźwięku „%@”. Usuń go z osi czasu albo dodaj jeszcze raz w zakładce Dźwięki.", name) }
        static func missingFile(_ name: String) -> String { tr("errors.missingFile", "Brakuje pliku „%@”. W zakładce Media dotknij go i wybierz „Wskaż plik ponownie”.", name) }
        static func noRoom(_ size: String) -> String { tr("errors.noRoom", "Za mało miejsca na iPadzie, żeby skopiować ten plik (%@). Zwolnij miejsce i dodaj go jeszcze raz.", size) }
        static func notCleaned(_ name: String) -> String { tr("errors.notCleaned", "Nie udało się oczyścić głosu w „%@”. W podglądzie słychać oryginalny dźwięk.", name) }
        static func diskFull(_ size: String) -> String { tr("errors.diskFull", "Za mało miejsca na iPadzie. Film zajmie około %@. Usuń coś albo wybierz niższą jakość.", size) }
        static var stalled: String { tr("errors.stalled", "od dłuższego czasu nic się nie posunęło. Zamknij inne aplikacje i spróbuj jeszcze raz") }
        static var interrupted: String { tr("errors.interrupted", "Eksport przerwał się, bo Kadr zniknął z ekranu. Ruszy ponownie po powrocie.") }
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
        static func copy(_ name: String) -> String { tr("project.copy", "%@ (kopia)", name) }
        static var duplicate: String { tr("project.duplicate", "Duplikuj") }
        /// "Film z 25 grudnia"
        static func dated(_ day: Date) -> String {
            let format = DateFormatter()
            format.locale = Locale(identifier: "pl_PL")
            format.dateFormat = "d MMMM"
            return tr("project.dated", "Film z %@", format.string(from: day))
        }
        static var deleteDamaged: String { tr("project.deleteDamaged", "Usuń uszkodzone projekty") }
        static var deleteDamagedQuestion: String { tr("project.deleteDamagedQuestion", "Usunąć uszkodzone projekty razem z ich wcześniejszymi wersjami? Tego nie da się cofnąć.") }
        static var undoQuestion: String { tr("project.undoQuestion", "Usunąć te nagrania na zawsze? Przycisk „Cofnij” zapomni wcześniejsze zmiany we wszystkich filmach.") }
        static func undoSize(_ size: String) -> String { tr("project.undoSize", "Zwolnij miejsce po usuniętych nagraniach (%@), bez możliwości cofnięcia", size) }
        static var lastSkipped: String { tr("project.lastSkipped", "Kadr dwa razy zamknął się zaraz po otwarciu ostatniego filmu, więc tym razem go nie otwiera. Film jest na liście w Projektach, a jego wcześniejsze wersje w: Projekty → Miejsce na iPadzie.") }
        static var lastDamaged: String { tr("project.lastDamaged", "Nie da się odczytać ostatniego projektu. Nic nie zostało usunięte. Wcześniejszą wersję otworzysz w: Projekty → Miejsce na iPadzie.") }
        static var olderOfDamaged: String { tr("project.olderOfDamaged", "Otwórz wcześniejszą wersję uszkodzonego projektu") }
        static func exportsQuestion(_ unsaved: Int) -> String { unsaved == 0 ? tr("project.exportsQuestion", "Usunąć gotowe filmy z pamięci Kadru? Wszystkie są już w Zdjęciach.") : tr("project.exportsUnsaved", "Usunąć gotowe filmy? Jeszcze nie zapisano w Zdjęciach: %ld.", unsaved) }
        static func versionsSize(_ size: String) -> String { tr("project.versionsSize", "Usuń wersje z poprzednich dni (%@)", size) }
        static var versionsQuestion: String { tr("project.versionsQuestion", "Usunąć wszystkie wersje z poprzednich dni i nagrania, których potrzebują tylko one? Obecne projekty zostają.") }
        static var more: String { tr("project.more", "Więcej o projekcie") }
        static var versions: String { tr("project.versions", "Wersje z poprzednich dni") }
        static var unknownStorage: String { tr("project.unknownStorage", "Teraz nie da się sprawdzić, które nagrania są używane. Poczekaj, aż skończy się praca w tle.") }
        static var damagedStorage: String { tr("project.damagedStorage", "Dopóki jest uszkodzony projekt, Kadr nie usuwa żadnych nagrań, bo mogą być w nim potrzebne.") }
        static var cleaning: String { tr("project.cleaning", "Zwalniam miejsce…") }
        static var counting: String { tr("project.counting", "Sprawdzam, co zajmuje miejsce…") }
        static func voices(_ size: String) -> String { tr("project.voices", "Usuń przygotowane dźwięki (%@)", size) }
        static var voicesHint: String { tr("project.voicesHint", "To oczyszczone głosy i dźwięk zmienionego tempa. Kadr zrobi je ponownie, gdy film będzie ich potrzebował.") }
        static func exports(_ size: String) -> String { tr("project.exports", "Usuń gotowe filmy z pamięci Kadru (%@)", size) }
        static var exportsHint: String { tr("project.exportsHint", "Filmy zapisane w Zdjęciach zostają. Kadr usuwa ich kopie po jednym dniu. Pozostałe czekają, aż je zapiszesz albo usuniesz.") }
        static func damaged(_ count: Int) -> String { tr("project.damaged", "Nie da się odczytać projektów: %ld. Ich pliki zostają na iPadzie, nic nie zostało usunięte.", count) }
        static var storage: String { tr("project.storage", "Miejsce na iPadzie") }
        static var allUsed: String { tr("project.allUsed", "Nie ma nagrań do usunięcia. Usunięte dzisiaj mogą jeszcze być potrzebne do „Cofnij” albo we wcześniejszych wersjach.") }
        static func unused(_ size: String) -> String { tr("project.unused", "Usuń nieużywane nagrania (%@)", size) }
        static var unusedQuestion: String { tr("project.unusedQuestion", "Usunąć kopie nagrań, których nie używa żaden projekt? Oryginały w Zdjęciach zostają. Nie będzie można cofnąć starszych zmian, które ich potrzebują.") }
        static var untitled: String { tr("project.untitled", "Nowy film") }
        static var cannotOpen: String { tr("project.cannotOpen", "Nie udało się otworzyć projektu.") }
        static var new: String { tr("project.new", "Nowy projekt") }
        static var list: String { tr("project.list", "Projekty") }
        static var name: String { tr("project.name", "Nazwa projektu") }
        static var delete: String { tr("project.delete", "Usuń projekt") }
        static func deleteQuestion(_ name: String, _ length: String) -> String { tr("project.deleteNamed", "Usunąć „%@” (%@) razem z jego nagraniami w aplikacji? Tego nie można cofnąć.", name, length) }
    }

    enum Common {
        static var closed: String { tr("common.closed", "Zwinięte") }
        static var opened: String { tr("common.opened", "Rozwinięte") }
        static var paste: String { tr("common.paste", "Wklej") }
        static var more: String { tr("common.more", "Więcej") }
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
        static var importFirst: String { tr("jobs.importFirst", "Nagrania jeszcze się dodają. Eksport ruszy dopiero z całym filmem.") }
        static var pausesWait: String { tr("jobs.pausesWait", "Pauzy wytnę, gdy dodadzą się wszystkie nagrania.") }
        static var captionsWait: String { tr("jobs.captionsWait", "Napisy powstaną, gdy dodadzą się wszystkie nagrania.") }
        static func oneOf(_ index: Int, _ count: Int) -> String { tr("jobs.oneOf", "%ld z %ld", index, count) }
        static func photo(_ number: Int) -> String { tr("jobs.photo", "Zdjęcie %ld", number) }
        static func file(_ number: Int) -> String { tr("jobs.file", "plik %ld", number) }
        static var loudness: String { tr("jobs.loudness", "Mierzę głośność") }
        static var colors: String { tr("jobs.colors", "Porównuję kolory") }
        static func busy(_ job: String) -> String { tr("jobs.busy", "Poczekaj chwilę, trwa: %@. Potem spróbuj jeszcze raz.", job) }
        static func queued(_ job: String) -> String { tr("jobs.queued", "Dodam to, gdy skończy się: %@.", job) }
        static func notImported(_ names: String, _ reason: String, all: Bool) -> String {
            let text = tr("jobs.notImported", "Nie udało się dodać: %@. %@", names, reason)
            return all ? text : text + " " + tr("jobs.restImported", "Reszta jest już w filmie.")
        }
        /// Why a file did not arrive, in words that tell what to do.
        static func reason(_ error: Error) -> String {
            if error is KadrError { return error.localizedDescription }
            switch ((error as NSError).domain, (error as NSError).code) {
            case (NSCocoaErrorDomain, NSFileWriteOutOfSpaceError), (NSPOSIXErrorDomain, 28): return tr("jobs.reasonFull", "Na iPadzie brakuje miejsca.")
            case (NSURLErrorDomain, _): return tr("jobs.reasonOffline", "Oryginał jest w iCloud, a iPad nie ma internetu. Połącz się z Wi-Fi i spróbuj jeszcze raz.")
            default: return tr("jobs.reasonOther", "Jeśli oryginał jest w iCloud, włącz Wi-Fi i spróbuj jeszcze raz.")
            }
        }
        static func logFootage(_ name: String) -> String { tr("jobs.logFootage", "„%@” jest nagrane w Apple Log, a Kadr sam zamienia je na zwykłe kolory. Nie wczytuj już pliku .cube „Apple Log do Rec.709”.", name) }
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
        static var safeZones: String { tr("bar.safeZones", "Miejsce na przyciski aplikacji") }
        static var autoLook: String { tr("bar.autoLook", "Dobierz filtr automatycznie") }
        static var export: String { tr("bar.export", "Eksport") }
        static var undo: String { tr("bar.undo", "Cofnij") }
        static var redo: String { tr("bar.redo", "Ponów") }
        static var settings: String { tr("bar.settings", "Projekty i ustawienia") }
        static func frameRate(_ value: Int) -> String { tr("bar.frameRate", "%ld kl./s", value) }
        static var format: String { tr("bar.format", "Format") }
        static var timeline: String { tr("bar.timeline", "Oś czasu") }
        static var browser: String { tr("bar.browser", "Filtry, materiały i dźwięki") }
        static var windows: String { tr("bar.windows", "Okna") }
        static var tallLibrary: String { tr("bar.tallLibrary", "Biblioteka na całą wysokość") }
        static var usualLayout: String { tr("bar.usualLayout", "Przywróć układ podstawowy") }
        static func part(_ part: DeskLayout.Part) -> String {
            switch part {
            case .library: tr("bar.library", "Biblioteka")
            case .settings: tr("bar.panelSettings", "Ustawienia")
            case .timeline: timeline
            }
        }
        static func showPart(_ part: DeskLayout.Part) -> String { tr("bar.showPart", "Pokaż: %@", self.part(part)) }
        static func partSize(_ part: DeskLayout.Part) -> String { tr("bar.partSize", "Rozmiar: %@", self.part(part)) }
        static var partSizeHint: String { tr("bar.partSizeHint", "Przeciągnij, żeby zmienić rozmiar. Dwa stuknięcia przywracają zwykły.") }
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
        static var previousCut: String { tr("preview.previousCut", "Poprzednie cięcie") }
        static var nextCut: String { tr("preview.nextCut", "Następne cięcie") }
        static var empty: String { tr("preview.empty", "Zacznij od filmu z iPhone\u{2019}a") }
        static var emptyHint: String { tr("preview.emptyHint", "Format dopasuje się do pierwszego nagrania. Możesz też wybrać go sam.") }
        static var large: String { tr("preview.large", "Duży podgląd") }
        static var addVideo: String { tr("preview.addVideo", "Dodaj film") }
        static var useTemplate: String { tr("preview.useTemplate", "Zacznij z szablonu") }
        static var before: String { tr("preview.before", "Oryginał") }
        static var hold: String { tr("preview.hold", "Przytrzymaj: Oryginał") }
        static var compare: String { tr("preview.compare", "Porównaj suwakiem") }
        static var previousFrame: String { tr("preview.previousFrame", "Poprzednia klatka") }
        static var nextFrame: String { tr("preview.nextFrame", "Następna klatka") }
        static var play: String { tr("preview.play", "Odtwórz lub zatrzymaj") }
        static func tempo(_ name: String) -> String { tr("preview.tempo", "Tempo odtwarzania: %@", name) }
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
        static var notVisible: String { tr("tracking.notVisible", "Ustaw czerwoną linię na momencie, w którym widać ten element.") }
        static var lost: String { tr("tracking.lost", "Nie da się śledzić tego obiektu. Obrysuj wyraźniejszy fragment.") }
        static var done: String { tr("tracking.done", "Gotowe, element podąża za obiektem") }
        static func partly(_ seconds: Double) -> String { tr("tracking.partly", "Obiekt był widoczny przez %.1f s. Potem zostaje ostatnie położenie.", seconds) }
    }

    enum Cutout {
        static var title: String { tr("cutout.title", "Tło za osobą") }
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
            case .person: isPicture ? tr("cutout.object", "Sam obiekt") : tr("cutout.person", "Sama osoba")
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
        static var opening: String { tr("highlights.opening", "Tekst na początku rolki") }
        static var withTitle: String { tr("highlights.withTitle", "Tytuł na początku") }
        static var title: String { tr("highlights.title", "Z długiego nagrania") }
        static var find: String { tr("highlights.find", "Znajdź najlepsze fragmenty") }
        static var select: String { tr("highlights.select", "Wybierz") }
        static var playEnd: String { tr("highlights.playEnd", "Odtwórz końcówkę") }
        static var own: String { tr("highlights.own", "Własny wybór") }
        static func ready(_ count: Int) -> String { tr("highlights.ready", "Gotowe rolki: %ld", count) }
        static var look: String { tr("highlights.look", "Obejrzyj") }
        static func export(_ count: Int) -> String { tr("highlights.export", "Eksportuj (%ld)", count) }
        static var moreReels: String { tr("highlights.moreReels", "Schowaj i wybieraj dalej") }
        static var back: String { tr("highlights.back", "Wróć do filmu") }
        static var before: String { tr("highlights.before", "Poprzednia rolka") }
        static var after: String { tr("highlights.after", "Następna rolka") }
        static func number(_ index: Int, _ count: Int) -> String { tr("highlights.position", "Rolka %ld z %ld", index, count) }
        static var isExported: String { tr("highlights.isExported", "Do eksportu") }
        static var startEarlier: String { tr("highlights.startEarlier", "Zacznij zdanie wcześniej") }
        static var startLater: String { tr("highlights.startLater", "Zacznij zdanie później") }
        static var endEarlier: String { tr("highlights.endEarlier", "Skończ zdanie wcześniej") }
        static var endLater: String { tr("highlights.endLater", "Skończ zdanie później") }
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
        static func notSaved(_ reason: String) -> String { tr("packs.notSaved", "Nie udało się zapisać w paczce „Moje”: %@", reason) }
        static func deleteQuestion(_ name: String) -> String { tr("packs.deleteQuestion", "Usunąć paczkę „%@”?", name) }
        static func graphicsGo(_ count: Int) -> String { tr("packs.graphicsGo", "Grafiki, które znikną z biblioteki: %ld. Te użyte w filmach zostają w filmach.", count) }
        static func fontsGo(_ fonts: String, _ films: String) -> String { tr("packs.fontsGo", "Zmieni się wygląd tekstu, bo zniknie czcionka (%@). Używa jej: %@.", fonts, films) }
        static func looksGo(_ films: String) -> String { tr("packs.looksGo", "Zmieni się kolor, bo zniknie filtr. Używa go: %@.", films) }
        static func soundsGo(_ films: String) -> String { tr("packs.soundsGo", "Zniknie dźwięk, którego używa: %@.", films) }
        static var filmsStay: String { tr("packs.filmsStay", "Żaden film nie używa jej czcionek, filtrów ani dźwięków.") }
        static var comesBack: String { tr("packs.comesBack", "Paczkę można przywrócić przyciskiem „Przywróć paczki Kadru”.") }
        static func deleted(_ name: String) -> String { tr("packs.deleted", "Usunięto paczkę „%@”", name) }
        static func delete(_ name: String) -> String { tr("packs.delete", "Usuń paczkę „%@”", name) }
        static var deleteThis: String { tr("packs.deleteThis", "Usuń paczkę") }
        static func restore(_ count: Int) -> String { tr("packs.restore", "Przywróć paczki Kadru (%ld)", count) }
        static func deleteItem(_ name: String) -> String { tr("packs.deleteItem", "Usunąć „%@”? Tego nie można cofnąć.", name) }
        static var deleteOwn: String { tr("packs.deleteOwn", "Usunąć paczkę „Moje” ze wszystkimi Twoimi szablonami, tytułami i filtrami? Tego nie można cofnąć.") }
        static var list: String { tr("packs.list", "Lista paczek") }
        static var title: String { tr("packs.title", "Paczki") }
        static var effects: String { tr("packs.effects", "Efekty na film") }
        static var titles: String { tr("packs.titles", "Tytuły") }
        static var graphics: String { tr("packs.graphics", "Grafiki") }
        static var looks: String { tr("packs.looks", "Filtry") }
        static var styles: String { tr("packs.styles", "Style") }
        static var own: String { tr("packs.own", "Moje") }
        static var ownAbout: String { tr("packs.ownAbout", "Zapisane przez Ciebie szablony, tytuły, kształty i filtry. Zapis pod tą samą nazwą zastępuje poprzedni.") }
        static var saveTemplate: String { tr("packs.saveTemplate", "Zapisz do paczki „Moje”") }
        static var templateSaved: String { tr("packs.templateSaved", "Zapisane w zakładce Paczki → Moje.") }
        static var share: String { tr("packs.share", "Wyślij jako paczkę") }
        static var prepare: String { tr("packs.prepare", "Przygotuj moją paczkę") }
        static var nothingToShare: String { tr("packs.nothingToShare", "Nie ma jeszcze nic do wysłania. Zapisz najpierw tytuł, kształt, filtr albo styl.") }
        static var rename: String { tr("packs.rename", "Zmień nazwę") }
        static var name: String { tr("packs.name", "Nazwa") }
        static var more: String { tr("packs.more", "Filtry z paczek") }
        static var importFile: String { tr("packs.import", "Wgraj paczkę") }
        static var importing: String { tr("packs.importing", "Rozpakowuję paczkę") }
        static var hint: String { tr("packs.hint", "Nową paczkę (plik .kadrpack) otwórz dotknięciem w Plikach albo wskaż przyciskiem „Wgraj paczkę”. Można wybrać kilka naraz. Jej grafiki same trafiają do swojej kategorii. Pojedynczą grafikę usuniesz, gdy ją przytrzymasz.") }
        static var damaged: String { tr("packs.damaged", "nie udało się wgrać. Plik jest uszkodzony, pobrany nie do końca albo to nie jest paczka Kadru. Pobierz go jeszcze raz.") }
        static var incomplete: String { tr("packs.incomplete", "nie udało się wgrać. Paczka jest źle przygotowana: brakuje w niej pliku albo części opisu. Trzeba ją zrobić od nowa.") }
        static func arrived(_ name: String, graphics: Int) -> String {
            graphics == 0 ? tr("packs.arrivedPlain", "Wgrano: %@", name) : tr("packs.arrived", "Wgrano: %@, grafiki: %ld", name, graphics)
        }
        static func arrivedMany(_ count: Int, graphics: Int) -> String { tr("packs.arrivedMany", "Wgrane paczki: %ld, grafiki: %ld", count, graphics) }
        static func contents(looks: Int, styles: Int, titles: Int, graphics: Int, fonts: Int, effects: Int, sounds: Int) -> String {
            [(tr("packs.countGraphics", "grafiki"), graphics), (tr("packs.countTitles", "tytuły"), titles), (tr("packs.countLooks", "filtry"), looks), (tr("packs.countStyles", "style"), styles),
             (tr("packs.countFonts", "czcionki"), fonts), (tr("packs.countEffects", "efekty"), effects), (tr("packs.countSounds", "dźwięki"), sounds)].filter { $0.1 > 0 }.map { "\($0.0): \($0.1)" }.joined(separator: ", ")
        }
    }

    /// Copying, the look of others, longer and shorter
    enum Again {
        static var copy: String { tr("again.copy", "Kopiuj") }
        static var paste: String { tr("again.paste", "Wklej") }
        static var pasteHere: String { tr("again.pasteHere", "Wklej tu") }
        static var everythingHere: String { tr("again.everythingHere", "Kopiuj wszystko w tym miejscu") }
        static var beside: String { tr("again.beside", "Duplikuj") }
        static var pasteLook: String { tr("again.pasteLook", "Wklej wygląd") }
        static func toAlike(_ count: Int) -> String { tr("again.toAlike", "Ten wygląd dla pozostałych (%ld)", count) }
        static func atMarkers(_ count: Int) -> String { tr("again.atMarkers", "Wklej na znacznikach (%ld)", count) }
        static var moveHere: String { tr("again.moveHere", "Przenieś tu") }
        static var toShot: String { tr("again.toShot", "Do końca ujęcia") }
        static var toFilm: String { tr("again.toFilm", "Do końca filmu") }
        static var longer: String { tr("again.longer", "O sekundę dłużej") }
        static var shorter: String { tr("again.shorter", "O sekundę krócej") }
        static func span(_ start: String, _ end: String, _ length: String) -> String { tr("again.span", "%@ – %@, trwa %@ s", start, end, length) }
        /// Closed section with everything that is not needed at once
        static var timeAndCopies: String { tr("again.timeAndCopies", "Czas i kopie") }
        static func lasts(_ length: String) -> String { tr("again.lasts", "Trwa teraz %@ s", length) }
        static var copied: String { tr("again.copied", "Skopiowano. Ustaw czerwoną linię i dotknij „Wklej”.") }
        static func copiedMany(_ count: Int) -> String { tr("again.copiedMany", "Skopiowano razem elementy: %ld. Ustaw czerwoną linię i dotknij „Wklej”.", count) }
        static func pastedMany(_ count: Int) -> String { tr("again.pastedMany", "Wklejono w miejscach: %ld", count) }
        static func lookGiven(_ count: Int) -> String { tr("again.lookGiven", "Zmieniono elementy: %ld", count) }
        static var nothingHere: String { tr("again.nothingHere", "W miejscu czerwonej linii nie ma grafik ani tytułów.") }
        static var fileGone: String { tr("again.fileGone", "Plik skopiowanego elementu został usunięty. Skopiuj go jeszcze raz z filmu, w którym jest.") }
        static var usedHint: String { tr("again.usedHint", "Gotowe elementy z Twoimi kolorami i animacją. Dotknij, a kopia pojawi się w miejscu czerwonej linii.") }
        static var usedNone: String { tr("again.usedNone", "Dodaj grafikę albo tytuł i ustaw je po swojemu. Potem wstawisz je stąd jednym dotknięciem.") }
        static var usedGraphics: String { tr("again.usedGraphics", "Grafiki i nakładki") }
        static var usedTitles: String { tr("again.usedTitles", "Tytuły") }
        static var show: String { tr("again.show", "Pokaż w filmie") }
        static var replace: String { tr("again.replace", "Zamień zaznaczoną grafikę") }
        static var save: String { tr("again.save", "Zapisz w paczce „Moje”") }
        static func times(_ count: Int) -> String { tr("again.times", "%ld×", count) }
    }

    enum Plates {
        static var sample: String { tr("plates.sample", "Twój tekst") }
        static var write: String { tr("plates.write", "Napisz na tym") }
        static var hint: String { tr("plates.hint", "Litery same dopasowują się do kartki i ruszają się razem z nią. Inny wygląd: przytrzymaj kartę w „Grafikach” i wybierz „Zamień zaznaczoną grafikę”. Tekst zostanie.") }
    }

    enum Ink {
        static var write: String { tr("ink.write", "Pisz na filmie") }
        static var newBoard: String { tr("ink.newBoard", "Pisz na tablicy") }
        static var writing: String { tr("ink.writing", "Pismo") }
        static var board: String { tr("ink.board", "Tablica") }
        static var noBoard: String { tr("ink.noBoard", "Bez tablicy") }
        static var edit: String { tr("ink.edit", "Dopisz lub wymaż") }
        static var live: String { tr("ink.live", "Pisz przy odtwarzaniu") }
        static var stopLive: String { tr("ink.stopLive", "Zatrzymaj") }
        static var givenUp: String { tr("ink.givenUp", "Pisanie przerwane, film bez zmian.") }
        static var resume: String { tr("ink.resume", "Wróć do pisania") }
        static var waits: String { tr("ink.waits", "Niedokończone pismo czeka w poprzednim filmie.") }
        static var noRoom: String { tr("ink.noRoom", "Film kończy się, zanim można coś dopisać przy odtwarzaniu. Zacznij pisać wcześniej.") }
        static var eraser: String { tr("ink.eraser", "Gumka") }
        static var surface: String { tr("ink.surface", "Obraz do pisania") }
        static var pace: String { tr("ink.pace", "Jak się pojawia") }
        static var seconds: String { tr("ink.seconds", "Czas pisania") }
        static var watch: String { tr("ink.watch", "Pokaż pisanie") }
        static var paper: String { tr("ink.paper", "Papier") }
        static var pattern: String { tr("ink.pattern", "Wzór") }
        static func color(_ name: String) -> String { tr("ink.color", "Kolor: %@", name) }
        static func pen(_ pen: InkPen) -> String {
            switch pen {
            case .pen: tr("ink.pen", "Pióro")
            case .fineliner: tr("ink.fineliner", "Cienki pisak")
            case .highlighter: tr("ink.highlighter", "Zakreślacz")
            }
        }
        /// Below the picture of the tool
        static func short(_ pen: InkPen) -> String {
            switch pen {
            case .pen: self.pen(pen)
            case .fineliner: tr("ink.finelinerShort", "Pisak")
            case .highlighter: tr("ink.highlighterShort", "Marker")
            }
        }
        static func width(_ number: Int) -> String { [tr("ink.thin", "Cienka kreska"), tr("ink.medium", "Średnia kreska"), tr("ink.thick", "Gruba kreska")][min(max(number, 0), 2)] }
        static func pace(_ pace: InkPace) -> String {
            switch pace {
            case .written: tr("ink.asWritten", "Tak jak napisano")
            case .timed: tr("ink.timed", "W wybranym czasie")
            case .still: tr("ink.still", "Od razu")
            case .live: tr("ink.atItsMoment", "Zgodnie z filmem")
            }
        }
        static func paper(_ paper: InkBoard.Paper) -> String {
            switch paper {
            case .cream: tr("ink.cream", "Kremowy")
            case .white: tr("ink.white", "Biały")
            case .graphite: tr("ink.graphite", "Grafitowy")
            }
        }
        static func pattern(_ pattern: InkBoard.Pattern) -> String {
            switch pattern {
            case .plain: tr("ink.plain", "Gładki")
            case .dots: tr("ink.dots", "Kropki")
            case .grid: tr("ink.grid", "Kratka")
            }
        }
    }

    enum Charts {
        static var values: String { tr("charts.values", "Wartości") }
        static var title: String { tr("charts.title", "Tytuł nad wykresem") }
        static var label: String { tr("charts.label", "Podpis") }
        static func value(_ number: Int) -> String { tr("charts.value", "Wartość %ld", number) }
        static var names: String { tr("charts.names", "Podpisy") }
        /// What stands at a place of a scheme
        static func place(_ kind: ChartSpec.Kind, _ index: Int) -> String {
            switch (kind, index) {
            case (.map, 0): tr("charts.center", "Środek")
            case (.map, _): tr("charts.branch", "Gałąź %ld", index)
            case (.steps, _): tr("charts.step", "Krok %ld", index + 1)
            case (.venn, 0): tr("charts.firstCircle", "Pierwsze koło")
            case (.venn, 1): tr("charts.secondCircle", "Drugie koło")
            case (.venn, _): tr("charts.common", "Część wspólna")
            default: tr("charts.point", "Punkt %ld", index + 1)
            }
        }
        static func removePlace(_ name: String) -> String { tr("charts.removePlace", "Usuń: %@", name) }
        static var kind: String { tr("charts.kind", "Rodzaj") }
        static func kindName(_ kind: ChartSpec.Kind) -> String {
            switch kind {
            case .number: tr("charts.number", "Liczba")
            case .ring: tr("charts.ring", "Pierścień")
            case .pie: tr("charts.pie", "Koło")
            case .bars: tr("charts.bars", "Słupki")
            case .rows: tr("charts.rows", "Paski")
            case .line: tr("charts.line", "Linia")
            case .progress: tr("charts.progress", "Pasek postępu")
            case .battery: tr("charts.battery", "Bateria")
            case .comparison: tr("charts.comparison", "Porównanie")
            case .axis: tr("charts.axis", "Oś czasu")
            case .steps: tr("charts.steps", "Kroki")
            case .map: tr("charts.map", "Mapa myśli")
            case .venn: tr("charts.common", "Część wspólna")
            }
        }
        static var circle: String { tr("charts.circle", "Okrąg wokół liczby") }
        static var noNegative: String { tr("charts.noNegative", "Ten wykres zaczyna się od zera. Wartości ujemne pokażą słupki albo linia.") }
        static var drawsItself: String { tr("charts.drawsItself", "Rysuje się po kolei") }
        static var pasteNamesHint: String { tr("charts.pasteNamesHint", "Można wkleić kilka naraz, każdy w osobnym wierszu.") }
        static var growthOfScheme: String { tr("charts.growthOfScheme", "Pojawianie się") }
        static func secondValue(_ number: Int) -> String { tr("charts.secondValue", "Druga linia, wartość %ld", number) }
        static func lineName(_ number: Int) -> String { tr("charts.lineName", "Linia %ld", number) }
        static var add: String { tr("charts.add", "Dodaj") }
        static func remove(_ number: Int) -> String { tr("charts.remove", "Usuń wartość %ld", number) }
        static var pasteHint: String { tr("charts.pasteHint", "Można wkleić kilka naraz: „12, 18, 30” albo wiersze „Maj 12”.") }
        static var noNumbers: String { tr("charts.noNumbers", "W schowku nie ma liczb.") }
        static func tooMany(_ count: Int) -> String { tr("charts.tooMany", "Tu mieści się najwyżej %ld wartości. Reszta została pominięta.", count) }
        static var unit: String { tr("charts.unit", "Jednostka") }
        static var look: String { tr("charts.look", "Wygląd wykresu") }
        static var showsValues: String { tr("charts.showsValues", "Pokaż liczby") }
        static var accent: String { tr("charts.accent", "Wyróżnienie") }
        static var accentPoint: String { tr("charts.accentPoint", "Wyróżniony punkt") }
        static var maximum: String { tr("charts.maximum", "Maksimum") }
        static func automatic(_ value: String) -> String { tr("charts.automatic", "auto: %@", value) }
        static var grid: String { tr("charts.grid", "Linie pomocnicze") }
        static var area: String { tr("charts.area", "Wypełnienie pod linią") }
        static var secondLine: String { tr("charts.secondLine", "Druga linia") }
        static var ground: String { tr("charts.ground", "Tło") }
        static func groundName(_ ground: ChartSpec.Ground) -> String {
            switch ground {
            case .none: L.Common.none
            case .dark: tr("charts.dark", "Ciemna karta")
            case .light: tr("charts.light", "Jasna karta")
            }
        }
        static func shape(_ shape: ChartSpec.Shape) -> String {
            switch shape {
            case .wide: tr("charts.wide", "Szeroki")
            case .square: tr("charts.square", "Kwadrat")
            case .tall: tr("charts.tall", "Wysoki")
            }
        }
        static var font: String { tr("charts.font", "Czcionka") }
        static var growth: String { tr("charts.growth", "Pojawianie się wartości") }
        static var length: String { tr("charts.length", "Czas wzrostu") }
        static var pause: String { tr("charts.pause", "Przerwa między wartościami") }
        static var pauseHint: String { tr("charts.pauseHint", "Następna wartość pojawi się dopiero po tym czasie. Zdążysz opowiedzieć o każdej.") }
    }

    enum Graphics {
        static var all: String { tr("graphics.all", "Wszystkie") }
        static var none: String { tr("graphics.none", "Nie ma tu takich grafik. Zmień wybór powyżej albo szukaj innym słowem.") }
        static var recent: String { tr("graphics.recent", "Ostatnio używane") }
        static func showAll(_ count: Int) -> String { tr("graphics.showAll", "Pokaż wszystkie (%ld)", count) }
        static func ofPack(_ count: Int) -> String { tr("graphics.ofPack", "Grafiki z tej paczki (%ld)", count) }
        static var filter: String { tr("graphics.filter", "Wybór grafik") }
        static func without(_ name: String) -> String { tr("graphics.without", "Pokaż nie tylko: %@", name) }
        static var clearFilter: String { tr("graphics.clearFilter", "Pokaż wszystkie grafiki") }
        static var allPacks: String { tr("graphics.allPacks", "Paczki") }
        static var look: String { tr("graphics.look", "Styl") }
        static var library: String { tr("graphics.library", "Cała biblioteka") }
        static func shelf(_ shelf: GraphicShelf) -> String {
            switch shelf {
            case .everyday: tr("graphics.everyday", "Na co dzień")
            case .pictures: tr("graphics.pictures", "Obrazki")
            case .used: tr("graphics.used", "W filmie")
            }
        }
        static var moving: String { tr("graphics.moving", "Ruchome") }
        static var moves: String { tr("graphics.moves", "Ma własną animację") }
        static var add: String { tr("graphics.add", "Dodaj do filmu") }
        static var remove: String { tr("graphics.remove", "Usuń z biblioteki") }
        static func removeAll(_ category: String, _ count: Int) -> String { tr("graphics.removeAll", "Usuń wszystkie z „%@” (%ld)", category, count) }
        static var pick: String { tr("graphics.pick", "Zaznacz kilka") }
        static func picked(_ count: Int) -> String { tr("graphics.picked", "Zaznaczone: %ld", count) }
        static func removed(_ name: String) -> String { tr("graphics.removed", "Usunięto: %@", name) }
        static func removedMany(_ count: Int) -> String { tr("graphics.removedMany", "Usunięte grafiki: %ld", count) }
        static func restore(_ count: Int) -> String { tr("graphics.restore", "Przywróć usunięte grafiki (%ld)", count) }
        static func restored(_ count: Int) -> String { tr("graphics.restored", "Przywrócone grafiki: %ld", count) }
        static var motion: String { tr("graphics.motion", "Animacja przedmiotu") }
        static var play: String { tr("graphics.play", "Odtwarzanie") }
        static var forwards: String { tr("graphics.forwards", "Do przodu") }
        static var backwards: String { tr("graphics.backwards", "Od końca") }
        static var speed: String { tr("graphics.speed", "Tempo") }
        static var held: String { tr("graphics.held", "Zatrzymaj na") }
        static func playName(_ play: ObjectMotion.Play) -> String {
            switch play {
            case .once: tr("graphics.once", "Raz")
            case .loop: tr("graphics.loop", "W pętli")
            case .backForth: tr("graphics.backForth", "Tam i z powrotem")
            case .whole: tr("graphics.whole", "Przez cały czas")
            }
        }
        static func category(_ category: GraphicCategory) -> String {
            switch category {
            case .cards: tr("graphics.cards", "Karty z tekstem")
            case .arrows: tr("graphics.arrows", "Strzałki i linie")
            case .notes: tr("graphics.notes", "Karteczki")
            case .tags: tr("graphics.tags", "Paski i plakietki")
            case .bubbles: tr("graphics.bubbles", "Dymki")
            case .shapes: tr("graphics.shapes", "Kształty")
            case .frames: tr("graphics.frames", "Ramki")
            case .marks: tr("graphics.highlights", "Zaznaczenia i linie")
            case .numbers: tr("graphics.numbers", "Liczby i znaki")
            case .charts: tr("graphics.charts", "Schematy i postęp")
            case .cinema: tr("graphics.cinema", "Kino")
            case .time: tr("graphics.time", "Czas i zegary")
            case .paper: tr("graphics.paper", "Kartki i papier")
            case .screens: tr("graphics.screens", "Ekrany i sprzęt")
            case .objects: tr("graphics.objects", "Przedmioty")
            case .people: tr("graphics.people", "Ludzie i emocje")
            case .music: tr("graphics.music", "Muzyka i film")
            case .nature: tr("graphics.nature", "Przyroda")
            case .travel: tr("graphics.travel", "Podróże")
            case .holidays: tr("graphics.holidays", "Święta i światło")
            case .other: tr("graphics.other", "Inne")
            // A group of a pack has the name that stands in it.
            default: category.rawValue
            }
        }
    }

    enum Tool {
        static var large: String { tr("tool.large", "Podgląd") }
        static var zones: String { tr("tool.zones", "Strefy") }
        static var whole: String { tr("tool.whole", "Całość") }
        static var less: String { tr("tool.less", "Mniej") }
        static var more: String { tr("tool.more", "Więcej") }
        static var film: String { tr("tool.add", "Dodaj") }
        static var graphic: String { tr("tool.graphic", "Grafika") }
        static var title: String { tr("tool.title", "Tytuł") }
        static var sound: String { tr("tool.sound", "Dźwięk") }
        static var crop: String { tr("tool.crop", "Kadruj") }
        static var split: String { tr("tool.split", "Podziel") }
        static var delete: String { tr("tool.delete", "Usuń") }
        static var marker: String { tr("tool.marker", "Znacznik") }
        static var compare: String { tr("tool.compare", "Porównaj") }
    }

    enum Desk {
        static var pickMore: String { tr("desk.pickMore", "Zaznacz też inne") }
        static var pickSeveral: String { tr("desk.pickSeveral", "Zaznacz kilka elementów") }
        static var pickFromHere: String { tr("desk.pickFromHere", "Zaznacz wszystko od tego miejsca") }
        static var fromHere: String { tr("desk.fromHere", "Wszystko odtąd") }
        static var tapToPick: String { tr("desk.tapToPick", "Dotykaj elementów na osi czasu") }
        static func picked(_ count: Int) -> String { tr("desk.picked", "Zaznaczone: %ld", count) }
        static func track(_ name: String) -> String { tr("desk.track", "Ścieżka: %@", name) }
        static var mute: String { tr("desk.mute", "Wycisz ścieżkę") }
        static var unmute: String { tr("desk.unmute", "Włącz dźwięk ścieżki") }
        static var hide: String { tr("desk.hide", "Ukryj ścieżkę") }
        static var show: String { tr("desk.show", "Pokaż ścieżkę") }
        static var solo: String { tr("desk.solo", "Słychać tylko tę ścieżkę") }
        static var lock: String { tr("desk.lock", "Zablokuj ścieżkę") }
        static var unlock: String { tr("desk.unlock", "Odblokuj ścieżkę") }
        static var off: String { tr("desk.off", "Wyłączona") }
        static var locked: String { tr("desk.locked", "Zablokowana") }
    }

    enum Cameras {
        static var title: String { tr("cameras.title", "Druga kamera") }
        static var fromPhotos: String { tr("cameras.fromPhotos", "Dodaj kamerę ze Zdjęć") }
        static var fromFiles: String { tr("cameras.fromFiles", "Dodaj kamerę z Plików") }
        static var hint: String { tr("cameras.hint", "Dotknij, żeby od tego miejsca pokazać inną kamerę. Działa też podczas odtwarzania.") }
        static var ready: String { tr("cameras.ready", "Kamera jest zrównana z dźwiękiem. Ustaw film w wybranym miejscu i przełącz kamerę nad osią czasu.") }
        static var noSound: String { tr("cameras.noSound", "To ujęcie nie ma dźwięku, a kamery zrównuje się po dźwięku.") }
        static func number(_ number: Int) -> String { tr("cameras.number", "Kamera %ld", number) }
    }

    enum Travel {
        static var title: String { tr("travel.title", "Kopia projektu") }
        static var save: String { tr("travel.save", "Zapisz cały projekt do pliku") }
        static var open: String { tr("travel.open", "Otwórz projekt z pliku") }
        static var hint: String { tr("travel.hint", "Jeden plik .kadrfilm z cięciami, napisami, nagraniami i dźwiękami. Trzymaj go w iCloud albo na dysku: otworzysz go na innym iPadzie lub po ponownej instalacji. Grafiki i czcionki z paczek działają razem z nim.") }
        static var saving: String { tr("travel.saving", "Zapisuję projekt do pliku") }
        static var opening: String { tr("travel.opening", "Otwieram projekt z pliku") }
        static var notAFilm: String { tr("travel.notAFilm", "To nie jest plik projektu .kadrfilm.") }
        static var damaged: String { tr("travel.damaged", "Ten plik jest uszkodzony albo niepełny. Skopiuj go jeszcze raz.") }
        static func sound(_ name: String) -> String { tr("travel.sound", "dźwięk „%@”", name) }
        static func table(_ name: String) -> String { tr("travel.table", "tabela kolorów „%@”", name) }
        static func font(_ name: String) -> String { tr("travel.font", "czcionka „%@”", name) }
        static func notInFile(_ list: String) -> String { tr("travel.notInFile", "Plik projektu jest gotowy, ale brakuje w nim: %@. Nie ma ich już na tym iPadzie.", list) }
        static func notHere(_ list: String) -> String { tr("travel.notHere", "W projekcie brakuje: %@. Bez nich film może inaczej wyglądać albo brzmieć.", list) }
        static func opened(_ name: String) -> String { tr("travel.opened", "Projekt „%@” jest otwarty.", name) }
    }

    enum Prompter {
        static var title: String { tr("prompter.title", "Tekst do czytania") }
        static var placeholder: String { tr("prompter.placeholder", "Tekst do czytania podczas nagrywania") }
        static var slower: String { tr("prompter.slower", "Wolniej") }
        static var faster: String { tr("prompter.faster", "Szybciej") }
        static func pace(_ words: Int) -> String { tr("prompter.pace", "%ld słów na minutę", words) }
    }

    enum Hues {
        static var title: String { tr("hues.title", "Pojedyncze kolory") }
        static var hint: String { tr("hues.hint", "Zmienia tylko wybrany kolor, na przykład drewno, skórę, zieleń albo niebo. Reszta obrazu zostaje.") }
        static var hue: String { tr("hues.hue", "Odcień") }
        static var brightness: String { tr("hues.brightness", "Jasność") }
        static func name(_ index: Int) -> String { [tr("hues.red", "Czerwony"), tr("hues.orange", "Pomarańczowy: skóra i drewno"), tr("hues.yellow", "Żółty"), tr("hues.green", "Zielony"), tr("hues.turquoise", "Turkusowy"), tr("hues.blue", "Niebieski"), tr("hues.violet", "Fioletowy"), tr("hues.pink", "Różowy")][min(max(index, 0), 7)] }
    }

    enum Languages {
        static var all: [(code: String, name: String)] {
            [("en", tr("languages.en", "Angielski")), ("de", tr("languages.de", "Niemiecki")), ("es", tr("languages.es", "Hiszpański")), ("fr", tr("languages.fr", "Francuski")), ("it", tr("languages.it", "Włoski")), ("uk", tr("languages.uk", "Ukraiński"))]
        }
        static var title: String { tr("languages.title", "Napisy .srt w innym języku") }
        static var hint: String { tr("languages.hint", "Tłumaczy iPadOS, na urządzeniu. Za pierwszym razem system zapyta o pobranie języka. Przejrzyj wynik przed publikacją.") }
        static var failed: String { tr("languages.failed", "Tłumaczenie się nie udało. Sprawdź, czy język jest pobrany w Ustawieniach iPada → Aplikacje → Przetłumacz.") }
    }

    enum Effects {
        static var title: String { tr("effects.title", "Efekty na chwilę") }
        static var track: String { tr("effects.track", "Efekty") }
        static var element: String { tr("effects.element", "Efekt") }
        static var hint: String { tr("effects.hint", "Zaczynają się w miejscu czerwonej linii i same łagodnie znikają. Tytuły i grafiki zostają ostre.") }
        static var settings: String { tr("effects.settings", "Ustawienia efektu") }
        static var kind: String { tr("effects.kind", "Rodzaj efektu") }
        static var amount: String { tr("effects.amount", "Siła") }
        static var zoom: String { tr("effects.zoom", "Powiększenie") }
        static var dim: String { tr("effects.dim", "Przyciemnienie") }
        static var dimAround: String { tr("effects.dimAround", "Przyciemnienie dookoła") }
        static var rise: String { tr("effects.rise", "Pojawia się przez") }
        static var fall: String { tr("effects.fall", "Znika przez") }
        static var tied: String { tr("effects.tied", "Efekt trzyma się tytułu: przesuwa się, wydłuża i znika razem z nim.") }
        static var place: String { tr("effects.place", "Gdzie działa") }
        static var placeHint: String { tr("effects.placeHint", "Przesuń i rozciągnij pole w podglądzie. Może też podążać za twarzą albo przedmiotem.") }
        static var inside: String { tr("effects.inside", "W polu") }
        static var outside: String { tr("effects.outside", "Poza polem") }
        static var proportion: String { tr("effects.proportion", "Szerokość do wysokości") }
        static var softness: String { tr("effects.softness", "Miękki brzeg") }
        static var sparesPerson: String { tr("effects.sparesPerson", "Osoba zostaje bez efektu") }
        static var blurFilm: String { tr("effects.blurFilm", "Rozmyj film") }
        static var blurBehind: String { tr("effects.blurBehind", "Rozmyj tło za osobą") }
        static var cover: String { tr("effects.cover", "Zakryj twarz") }
        static var magnifier: String { tr("effects.magnifier", "Lupa") }
        static var darkenFilm: String { tr("effects.darkenFilm", "Przyciemnij") }
        static var brightenPlace: String { tr("effects.brightenPlace", "Rozjaśnij miejsce") }
        static var monoFilm: String { tr("effects.monoFilm", "Czarno-biały") }
        static var blurBelow: String { tr("effects.blurBelow", "Rozmyj film pod tym tytułem") }
        static var sharpBelow: String { tr("effects.sharpBelow", "Usuń rozmycie pod tytułem") }
        static var freeze: String { tr("effects.freeze", "Stopklatka") }
        static var frozen: String { tr("effects.frozen", "Obraz stoi przez 2 sekundy, dźwięk idzie dalej.") }
        static var saveFrame: String { tr("effects.saveFrame", "Zapisz klatkę jako zdjęcie") }
        static var saveClean: String { tr("effects.saveClean", "Zapisz klatkę bez napisów") }
        static var saved: String { tr("effects.saved", "Zdjęcie jest w aplikacji Zdjęcia.") }
        static var moment: String { tr("effects.moment", "Klatka w tym miejscu") }
        static var ends: String { tr("effects.ends", "Początek i koniec filmu") }
        static var endsHint: String { tr("effects.endsHint", "Obraz wyłania się z czerni i w niej znika, a dźwięk razem z nim.") }
        static var opening: String { tr("effects.opening", "Z czerni przez") }
        static var closing: String { tr("effects.closing", "Do czerni przez") }
        static var volumeChanges: String { tr("effects.volumeChanges", "Głośność w wybranym miejscu") }
        static var volumeHint: String { tr("effects.volumeHint", "Zmiana zaczyna się w miejscu czerwonej linii i łagodnie przechodzi w zwykłą głośność.") }
        static var quieterHere: String { tr("effects.quieterHere", "Ciszej tutaj") }
        static var louderHere: String { tr("effects.louderHere", "Głośniej tutaj") }
        static var toFront: String { tr("effects.toFront", "Na wierzch") }
        static var toBack: String { tr("effects.toBack", "Pod spód") }
        static var whiteGone: String { tr("effects.whiteGone", "Tylko ciemne (białe znika)") }
        static var words: String { tr("effects.words", "rozmycie rozmyty blur efekt filtr maska przyciemnienie mozaika zakryj twarz cenzura czarno-biały lupa") }
        static var frameWords: String { tr("effects.frameWords", "klatka zdjęcie okładka miniatura zatrzymaj obraz") }
        static var endsWords: String { tr("effects.endsWords", "czerń ściemnienie rozjaśnienie wygaszenie fade") }
        static func from(_ time: String) -> String { tr("effects.from", "Od %@", time) }

        static func areaName(_ area: FilmEffect.Area) -> String {
            switch area {
            case .whole: tr("effects.whole", "Cały obraz")
            case .oval: tr("effects.oval", "Owal")
            case .rectangle: tr("effects.rectangle", "Prostokąt")
            }
        }

        static func name(_ kind: FilmEffect.Kind) -> String {
            switch kind {
            case .blur: tr("effect.blur", "Rozmycie")
            case .darken: tr("effect.darken", "Przyciemnienie")
            case .brighten: tr("effect.brighten", "Rozjaśnienie")
            case .mosaic: tr("effect.mosaic", "Mozaika")
            case .mono: tr("effect.mono", "Czarno-biały obraz")
            case .magnify: tr("effect.magnify", "Lupa")
            }
        }
    }

    enum Transform {
        static var byFinger: String { tr("transform.byFinger", "Przesuwaj palcem w podglądzie") }
        static var fingerHint: String { tr("transform.fingerHint", "Ujęcie nie przesuwa się przypadkiem. Żeby zmienić kadr, użyj „Kadruj” albo włącz „Przesuwaj palcem w podglądzie” w ustawieniach ujęcia.") }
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
        static var outer: String { tr("animation.outer", "Wejście, ruch i wyjście") }
        static var entrance: String { tr("animation.entrance", "Wejście") }
        static var loop: String { tr("animation.loop", "W trakcie") }
        static var exit: String { tr("animation.exit", "Wyjście") }
        static var length: String { tr("animation.length", "Czas wejścia i wyjścia") }
        static var strength: String { tr("animation.strength", "Siła ruchu") }
        static var play: String { tr("animation.play", "Odtwórz") }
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
        static var chooseFilm: String { tr("templates.chooseFilm", "Wybierz film") }
        static var reopen: String { tr("templates.reopen", "Miejsca i teksty szablonu") }
        static var beat: String { tr("templates.beat", "Dopasuj cięcia do rytmu muzyki") }
        static var later: String { tr("templates.later", "Później") }
        static var earlier: String { tr("templates.earlier", "Przesuń ujęcie o jedno miejsce wcześniej") }
        static var oneLater: String { tr("templates.nextPlace", "Przesuń ujęcie o jedno miejsce dalej") }
        static var pauses: String { tr("templates.pauses", "Skróć pauzy w mówieniu") }
        static var speechCut: String { tr("templates.speechCut", "Mowa trwa dłużej niż to miejsce. Włącz „Całe ujęcie”, żeby jej nie uciąć.") }
        static var shotsTitle: String { tr("templates.shotsTitle", "Ujęcia") }
        static func shot(_ number: Int) -> String { tr("templates.shot", "Ujęcie %ld", number) }
        static var whole: String { tr("templates.whole", "Całe ujęcie") }
        static func tooShort(_ has: String, _ wanted: String) -> String { tr("templates.tooShort", "Nagranie ma %@ s, a miejsce %@ s. Film będzie krótszy.", has, wanted) }
        static var repeated: String { tr("templates.repeated", "Dodatkowe ujęcie w tym samym miejscu") }
        static var photos: String { tr("templates.photos", "Zdjęcia z szablonu") }
        static var texts: String { tr("templates.texts", "Tytuły w filmie") }
        static var textsHint: String { tr("templates.textsHint", "Wpisz własne słowa. Puste pole usuwa tytuł.") }
        static var captions: String { tr("templates.captions", "Dodaj też napisy z tego, co mówisz") }
        static var title: String { tr("templates.title", "Szablony filmów") }
        static var startFromTemplate: String { tr("templates.startFromTemplate", "Nowy film z szablonu") }
        static var newFilm: String { tr("templates.newFilm", "Nowy film z moich nagrań") }
        static var apply: String { tr("templates.apply", "Nałóż na otwarty film") }
        static var speaking: String { tr("templates.speaking", "Mówienie do kamery") }
        static var detail: String { tr("templates.detail", "Zbliżenie albo detal") }
        static var saving: String { tr("templates.saving", "Zapisuję szablon") }
        static func deleteQuestion(_ name: String) -> String { tr("templates.deleteQuestion", "Usunąć szablon „%@”? Tego nie można cofnąć. Filmy zrobione z niego zostają.", name) }
        static var save: String { tr("templates.save", "Zapisz ten film jako szablon") }
        static var own: String { tr("templates.own", "Układ zapisany z Twojego filmu") }
        static func shots(_ count: Int) -> String { String(format: tr("templates.shots", "Ujęcia: %ld"), count) }
    }

    enum Search {
        static var cameraWords: String { tr("search.cameraWords", "multicam dwie kamery przełącz ujęcie synchronizacja") }
        static var cameraPlace: String { tr("search.cameraPlace", "Druga kamera: przycisk Dodaj pod podglądem") }
        static var pickWords: String { tr("search.pickWords", "zaznacz wiele kilka naraz przesuń razem grupa") }
        static var hueWords: String { tr("search.hueWords", "hsl odcień skóra drewno zieleń niebo pojedynczy kolor") }
        static var languageWords: String { tr("search.languageWords", "tłumaczenie angielski srt napisy język") }
        static var travelWords: String { tr("search.travelWords", "kopia zapasowa backup przenieś projekt plik icloud") }
        static var functions: String { tr("search.functions", "Funkcje") }
        static var speedWords: String { tr("search.speedWords", "tempo szybciej wolniej zwolnione slow motion przyspiesz") }
        static var steadyWords: String { tr("search.steadyWords", "drgania trzęsie stabilizator wygładź") }
        static var cutoutWords: String { tr("search.cutoutWords", "wytnij osobę green screen zielony ekran rozmycie tła") }
        static var transitionWords: String { tr("search.transitionWords", "efekt między ujęciami przenikanie") }
        static var cropWords: String { tr("search.cropWords", "przytnij wykadruj proporcje") }
        static var captionWords: String { tr("search.captionWords", "podpisy tekst transkrypcja słowa") }
        static var pauseWords: String { tr("search.pauseWords", "cisza przerwy usuń skróć") }
        static var duckingWords: String { tr("search.duckingWords", "ciszej muzyka pod głosem ducking") }
        static var voiceWords: String { tr("search.voiceWords", "głos szum odszumianie mastering głośność") }
        static var narrationWords: String { tr("search.narrationWords", "nagraj komentarz mikrofon voice over") }
        static var externalWords: String { tr("search.externalWords", "rejestrator mikrofon synchronizacja") }
        static var beatWords: String { tr("search.beatWords", "bit tempo muzyki cięcie do rytmu") }
        static var reframeWords: String { tr("search.reframeWords", "śledź osobę pion format") }
        static var colorWords: String { tr("search.colorWords", "jasność kontrast nasycenie ekspozycja balans bieli") }
        static var reelWords: String { tr("search.reelWords", "rolka shorts krótki film najlepsze momenty") }
        static var exportWords: String { tr("search.exportWords", "zapisz wyślij gotowy film 4k") }
        static var musicWords: String { tr("search.musicWords", "piosenka podkład utwór melodia") }
        static var effectWords: String { tr("search.effectWords", "whoosh klik dźwięk wejścia efekty dźwiękowe odgłosy") }
        static var shapeWords: String { tr("search.shapeWords", "strzałka ramka podkreślenie kółko naklejka") }
        static var templateWords: String { tr("search.templateWords", "szablon gotowy układ seria odcinek") }
        static var transformWords: String { tr("search.transformWords", "powiększ przesuń obróć klatki kluczowe zoom animacja") }
        static var shotColorWords: String { tr("search.shotColorWords", "dopasuj kolor ujęcia rozjaśnij jasność") }
        static var takeWords: String { tr("search.takeWords", "dubel powtórzone zdania najlepsze ujęcie") }
        static var prompt: String { tr("search.prompt", "Szukaj w Kadrze") }
        static var none: String { tr("search.none", "Nic nie pasuje. Spróbuj krótszego słowa, na przykład „strzałka” albo „spokój”.") }
        static var sounds: String { tr("search.sounds", "Dźwięki") }
    }

    enum Colors {
        /// Spoken instead of a colour that cannot be seen
        static func name(_ color: RGBAColor) -> String {
            let (high, low) = (max(color.red, color.green, color.blue), min(color.red, color.green, color.blue))
            let depth = high - low
            if depth < 0.08 { return high > 0.85 ? tr("color.white", "biały") : high < 0.15 ? tr("color.black", "czarny") : tr("color.grey", "szary") }
            var hue = high == color.red ? (color.green - color.blue) / depth : high == color.green ? 2 + (color.blue - color.red) / depth : 4 + (color.red - color.green) / depth
            if hue < 0 { hue += 6 }
            let names = [tr("color.red", "czerwony"), tr("color.orange", "pomarańczowy"), tr("color.yellow", "żółty"), tr("color.green", "zielony"), tr("color.teal", "turkusowy"),
                         tr("color.blue", "niebieski"), tr("color.violet", "fioletowy"), tr("color.pink", "różowy")]
            let borders = [0.25, 0.75, 1.15, 2.4, 3.2, 4.3, 5, 5.7]
            let base = names[(borders.firstIndex { hue < $0 } ?? 0) % names.count]
            return high < 0.4 ? tr("color.dark", "ciemny") + " " + base : low > 0.6 ? tr("color.light", "jasny") + " " + base : base
        }
        static var title: String { tr("colors.title", "Kolor") }
        static var own: String { tr("colors.own", "Własny kolor") }
        static var fromFilm: String { tr("colors.fromFilm", "Kolory z filmu") }
        static var mine: String { tr("colors.mine", "Moje kolory") }
        static var keep: String { tr("colors.keep", "Zapamiętaj albo usuń ten kolor") }
        static var match: String { tr("colors.match", "Dopasuj do filmu") }
        static var matchAll: String { tr("colors.matchAll", "Dopasuj wszystkie") }
        static var transparent: String { tr("colors.transparent", "Ta grafika jest półprzezroczysta, więc pasuje do filmu") }
        static var matched: String { tr("colors.matched", "Grafiki i tytuły mają kolory filmu") }
        static var each: String { tr("colors.each", "Dotknij koloru grafiki, a potem wybierz nowy.") }
        static var chosen: String { tr("colors.chosen", "Zaznaczony kolor") }
        static var one: String { tr("colors.one", "Jeden kolor dla całości") }
        static var original: String { tr("colors.original", "Przywróć kolory oryginału") }
        static var auto: String { tr("colors.auto", "Nowe w kolorach filmu") }
        static var none: String { tr("colors.none", "Najpierw dodaj film, z którego mam wziąć kolory.") }
    }

    enum Browser {
        static var remove: String { tr("browser.remove", "Usuń z projektu") }
        static var missing: String { tr("browser.missing", "Brak pliku") }
        static func relinkShorter(_ new: String, _ old: String) -> String { tr("browser.relinkShorter", "Ten film jest krótszy od poprzedniego (%@ zamiast %@). Ostatnie ujęcia mogą być puste.", new, old) }
        static var relink: String { tr("browser.relink", "Wskaż plik ponownie") }
        static var relinkSound: String { tr("browser.relinkSound", "Wskaż ponownie dźwięk z rejestratora") }
        static func recorderSound(_ title: String) -> String { tr("browser.recorderSound", "%@, dźwięk z rejestratora", title) }
        static func tab(_ tab: BrowserTab) -> String {
            switch tab {
            case .graphics: tr("browser.graphics", "Grafiki")
            case .looks: tr("browser.looks", "Filtry")
            case .styles: tr("browser.styles", "Style")
            case .packs: tr("browser.packs", "Paczki")
            case .media: tr("browser.media", "Media")
            case .sounds: tr("browser.sounds", "Dźwięki")
            }
        }
        static var onlyLooks: String { tr("browser.onlyLooks", "Filtry i efekty") }
        static var noMedia: String { tr("browser.noMedia", "Tu pojawią się filmy i zdjęcia tego projektu.") }
        static var toMain: String { tr("browser.toMain", "Na koniec filmu") }
        static var toOverlay: String { tr("browser.toOverlay", "Jako nakładka w tym miejscu") }
    }

    enum Timeline {
        static var pencilHint: String { tr("timeline.pencilHint", "Apple Pencil przesuwa końce cztery razy dokładniej niż palec.") }
        static var shotSection: String { tr("timeline.shotSection", "Montaż ujęcia") }
        static var toFilm: String { tr("timeline.toFilm", "Ujęcia na oś filmu") }
        static var insertSection: String { tr("timeline.insertSection", "Nakładka") }
        static var soundSection: String { tr("timeline.soundSection", "Głośność") }
        static var sameRecording: String { tr("timeline.sameRecording", "Ta sama korekta dla całego nagrania") }
        static var soundKind: String { tr("timeline.soundKind", "Dźwięk nagrania") }
        static var soundVoice: String { tr("timeline.soundVoice", "Mowa") }
        static var soundPlace: String { tr("timeline.soundPlace", "Otoczenie") }
        static var soundKindHint: String { tr("timeline.soundKindHint", "Mowa jest oczyszczana i wyrównywana, a muzyka pod nią cichnie. Otoczenie zostaje takie, jak nagrane.") }
        static var matchChosen: String { tr("timeline.matchChosen", "Dopasuj do wybranego ujęcia") }
        static func parked(_ count: Int) -> String { tr("timeline.parked", "Schowane razem z wyciętą sceną: %ld (nakładki, tytuły lub dźwięki). Wrócą, gdy ją przywrócisz.", count) }
        static var layoutForAll: String { tr("timeline.layoutForAll", "Taki układ dla wszystkich nakładek") }
        static func chapterAt(_ name: String, _ time: String) -> String { "\(time)  \(name)" }
        static var dragHint: String { tr("timeline.dragHint", "Przytrzymaj ujęcie na osi czasu i przesuń je na nowe miejsce.") }
        static var isChapter: String { tr("timeline.isChapter", "Początek rozdziału na YouTube") }
        static var shapes: String { tr("timeline.shapes", "Strzałki, grafiki i efekty") }
        static var edgeStart: String { tr("timeline.edgeStart", "Początek") }
        static var edgeEnd: String { tr("timeline.edgeEnd", "Koniec") }
        static var frameEarlier: String { tr("timeline.frameEarlier", "klatka wcześniej") }
        static var frameLater: String { tr("timeline.frameLater", "klatka później") }
        static var insertColor: String { tr("timeline.insertColor", "Kolor tej nakładki") }
        static var matchBelow: String { tr("timeline.matchBelow", "Dopasuj do ujęcia pod spodem") }
        static var replaceInsert: String { tr("timeline.replaceInsert", "Zamień zdjęcie lub film") }
        static var overview: String { tr("timeline.overview", "Cały film. Przesuń, żeby przejść do innego miejsca.") }
        static func position(_ start: String, _ end: String) -> String { tr("timeline.position", "od %@ do %@", start, end) }
        static func jerkyRates(_ rates: String) -> String { tr("timeline.jerkyRates", "Nagrania z %@ kl./s mogą przy tym ustawieniu lekko szarpać.", rates) }
        static func rates(_ clip: Int, _ film: Int) -> String { tr("timeline.rates", "To nagranie ma %ld kl./s, a film %ld. Ruch może lekko szarpać. Klatki na sekundę zmienisz w Eksporcie.", clip, film) }
        static var place: String { tr("timeline.place", "Miejsce") }
        static func placeNumber(_ number: Int) -> String { tr("timeline.placeNumber", "Jako ujęcie %ld", number) }
        static var trimBefore: String { tr("timeline.trimBefore", "Utnij przed") }
        static var trimAfter: String { tr("timeline.trimAfter", "Utnij po") }
        static var trimBeforeKey: String { tr("timeline.trimBeforeKey", "Utnij przed czerwoną linią (Q)") }
        static var trimAfterKey: String { tr("timeline.trimAfterKey", "Utnij po czerwonej linii (W)") }
        static var isLocked: String { tr("timeline.isLocked", "Ta ścieżka jest zablokowana.") }
        static func pauseHere(_ seconds: String) -> String { tr("timeline.pauseHere", "Wycięta pauza: %@ s", seconds) }
        static func wordsHere(_ text: String) -> String { tr("timeline.wordsHere", "Wycięte: „%@”", text) }
        static var listen: String { tr("timeline.listen", "Posłuchaj") }
        static var bringBack: String { tr("timeline.bringBack", "Przywróć") }
        static func cutAway(_ seconds: String) -> String { tr("timeline.cutAway", "Wycięte: %@ s", seconds) }
        static var noSplit: String { tr("timeline.noSplit", "Tu już jest cięcie") }
        static var splitDone: String { tr("timeline.splitDone", "Ujęcie podzielone") }
        static var markerSet: String { tr("timeline.markerSet", "Znacznik postawiony") }
        static var markerGone: String { tr("timeline.markerGone", "Znacznik usunięty") }
        static var startHere: String { tr("timeline.startHere", "Zacznij tu") }
        static var endHere: String { tr("timeline.endHere", "Skończ tu") }
        static var startOutside: String { tr("timeline.startOutside", "Czerwona linia stoi za końcem elementu. Ustaw ją wcześniej.") }
        static var endOutside: String { tr("timeline.endOutside", "Czerwona linia stoi przed początkiem elementu. Ustaw ją dalej, tam się skończy.") }
        static var trimOutside: String { tr("timeline.trimOutside", "Ustaw czerwoną linię na zaznaczonym elemencie. Tam zostanie przycięty.") }
        static var shotName: String { tr("timeline.shotName", "Ujęcie") }
        static var overlayName: String { tr("timeline.overlayName", "Nakładka") }
        static var slip: String { tr("timeline.slip", "Fragment") }
        static var slipHint: String { tr("timeline.slipHint", "Zmienia to, co widać w ujęciu. Jego długość i miejsce zostają.") }
        static var replace: String { tr("timeline.replace", "Zamień nagranie") }
        static var fitAll: String { tr("timeline.fitAll", "Pokaż cały film na osi") }
        static var shotColor: String { tr("timeline.shotColor", "Kolor tego ujęcia") }
        static var matchPrevious: String { tr("timeline.matchPrevious", "Dopasuj do sąsiedniego ujęcia") }
        static var titles: String { tr("timeline.titles", "Tytuły") }
        static var overlays: String { tr("timeline.overlays", "Nakładki") }
        static var overlaysLong: String { tr("timeline.overlaysLong", "Nakładki (zdjęcia, filmy, zrzuty ekranu)") }
        static var overlaysHint: String { tr("timeline.overlaysHint", "Obraz nad głównym filmem. Głos leci dalej.") }
        static var video: String { tr("timeline.video", "Film") }
        static var music: String { tr("timeline.music", "Muzyka") }
        static var ambient: String { tr("timeline.ambient", "Tło") }
        static var sfx: String { tr("timeline.sfx", "Odgłosy") }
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
        static var audioOffset: String { tr("timeline.audioOffset", "Głos wcześniej lub później") }
        static var audioOffsetHint: String { tr("timeline.audioOffsetHint", "W lewo: głos wchodzi przed obrazem. W prawo: poprzedni głos zostaje dłużej.") }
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
        static var wholeFilm: String { tr("timeline.wholeFilm", "Przez cały film") }
        static var lightOnly: String { tr("timeline.lightOnly", "Tylko światło (czarne znika)") }
        static var appliesLook: String { tr("timeline.appliesLook", "Kolor jak w głównym filmie") }
        static var duration: String { tr("timeline.duration", "Czas trwania") }
        static var fadeIn: String { tr("timeline.fadeIn", "Narastanie") }
        static var fadeOut: String { tr("timeline.fadeOut", "Wyciszenie na końcu") }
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
        static var holdHint: String { tr("transcript.holdHint", "Przytrzymaj słowo i przeciągnij po następnych, żeby wybrać kilka naraz.") }
        static func chosen(_ count: Int) -> String { tr("transcript.chosen", "Słowa: %ld", count) }
        static func wordsGone(_ count: Int) -> String { tr("transcript.wordsGone", "Usunięte słowa: %ld", count) }
        static var dropChoice: String { tr("transcript.dropChoice", "Odznacz") }
        static var moreActions: String { tr("transcript.moreActions", "Więcej") }
        static var chooseSentence: String { tr("transcript.chooseSentence", "Zaznacz zdanie") }
        static var toReel: String { tr("transcript.toReel", "Rolka") }
        static var reelOfSentence: String { tr("transcript.reelOfSentence", "Rolka z tego zdania") }
        static var showCaption: String { tr("transcript.showCaption", "Pokaż napis") }
        static var edges: String { tr("transcript.edges", "Granice słowa") }
        static var fixSentence: String { tr("transcript.fixSentence", "Popraw zdanie") }
        static func doubts(_ count: Int) -> String { tr("transcript.doubts", "Niepewne: %ld", count) }
        static var nextDoubt: String { tr("transcript.nextDoubt", "Następne niepewne") }
        static var isDoubtful: String { tr("transcript.isDoubtful", "niepewne") }
        static func pause(_ length: String, isCut: Bool) -> String { isCut ? tr("transcript.pauseCut", "Wycięta pauza %@", length) : tr("transcript.pauseKept", "Pauza %@", length) }
        static var cutPause: String { tr("transcript.cutPause", "Wytnij ponownie") }
        static var listenShort: String { tr("transcript.listenShort", "Posłuchaj") }
        static var pausesShort: String { tr("transcript.pausesShort", "Pauzy") }
        static func pausesFound(_ count: Int, _ length: String) -> String { tr("transcript.pausesFound", "Pauzy do wycięcia: %ld, razem %@", count, length) }
        static var clean: String { tr("transcript.clean", "Oczyść") }
        static var matchBefore: String { tr("transcript.matchBefore", "Poprzedni wynik") }
        static var matchAfter: String { tr("transcript.matchAfter", "Następny wynik") }
        static var againNarration: String { tr("transcript.againNarration", "Lektor ma już napisy. Utworzyć je od nowa? Poprawki w słowach przepadną.") }
        static var sentenceActions: String { tr("transcript.sentenceActions", "Zdanie: wytnij, przykryj, przenieś") }
        static var chapterHere: String { tr("transcript.chapterHere", "Rozdział od tego zdania") }
        static var narrationHint: String { tr("transcript.narrationHint", "To słowa lektora. Dotknij słowa, żeby je poprawić. Samo nagranie przytniesz na osi czasu.") }
        static func modelQuestion(_ megabytes: Int) -> String { tr("transcript.modelQuestion", "Usunąć model mowy? Nowe napisy będą wymagały internetu i ponownego pobrania %ld MB.", megabytes) }
        static var putFirst: String { tr("transcript.putFirst", "Daj też na początek filmu") }
        static var isFirst: String { tr("transcript.isFirst", "To zdanie otwiera teraz film. W środku też zostało.") }
        static var coverWith: String { tr("transcript.coverWith", "Czym przykryć to miejsce?") }
        static func everywhere(_ count: Int) -> String { tr("transcript.everywhere", "Popraw wszędzie (%ld)", count) }
        static var listen: String { tr("transcript.listen", "Posłuchaj tego miejsca") }
        static var edgeStartLater: String { tr("transcript.edgeStartLater", "Zacznij słowo 0,05 s później") }
        static var edgeEndEarlier: String { tr("transcript.edgeEndEarlier", "Skończ słowo 0,05 s wcześniej") }
        static var againAll: String { tr("transcript.againAll", "Utwórz napisy od nowa w całym filmie") }
        static func againOne(_ name: String) -> String { tr("transcript.againOne", "Tylko nagranie „%@”", name) }
        static var noSpeechTitle: String { tr("transcript.noSpeechTitle", "W tych nagraniach nie było słychać mowy. Spróbować jeszcze raz?") }
        static var usedTwice: String { tr("transcript.usedTwice", "Ten fragment jest w filmie dwa razy, więc zmienił się w obu ujęciach.") }
        static var nothingToCover: String { tr("transcript.nothingToCover", "Tych słów nie ma już w filmie.") }
        static var toolCover: String { tr("transcript.toolCover", "Nakładka") }
        static var coverSentence: String { tr("transcript.coverSentence", "Pokaż nakładkę na tym zdaniu") }
        static var alsoCut: String { tr("transcript.alsoCut", "Wycinaj też słowa") }
        static func fillersNow(_ count: Int) -> String { tr("transcript.fillersNow", "Wytnij yyy, eee (%ld)", count) }
        static var toolFix: String { tr("transcript.toolFix", "Popraw") }
        static var search: String { tr("transcript.search", "Szukaj w tekście") }
        static var cutFromHere: String { tr("transcript.cutFromHere", "Wytnij wszystko przed tym zdaniem") }
        static var againTitle: String { tr("transcript.againTitle", "Ten film ma już napisy. Utworzyć je od nowa?") }
        static var againText: String { tr("transcript.againText", "Twoje poprawki w słowach znikną. Wycięte fragmenty zostaną wycięte. Możesz to cofnąć.") }
        static func matches(_ index: Int, _ count: Int) -> String { tr("transcript.matches", "%ld z %ld", index, count) }
        static var edgeEarlier: String { tr("transcript.edgeEarlier", "Zacznij słowo 0,05 s wcześniej") }
        static var edgeLater: String { tr("transcript.edgeLater", "Skończ słowo 0,05 s później") }
        static func fillersCut(_ count: Int) -> String { tr("transcript.fillersCut", "Wycięte wypełniacze: %ld", count) }
        static var transcribe: String { tr("transcript.transcribe", "Generuj napisy") }
        static func firstTime(_ megabytes: Int) -> String { tr("transcript.firstTime", "Za pierwszym razem pobierze się model mowy (około %ld MB, najlepiej przez Wi-Fi) i przygotuje się kilka minut. Na czas przygotowania zostaw około 3 GB wolnego miejsca. Nie zamykaj wtedy Kadru. Potem działa bez internetu.", megabytes) }
        static func again(_ count: Int) -> String { tr("transcript.again", "Napisy gotowe, słów: %ld", count) }
        static var importOrPaste: String { tr("transcript.importOrPaste", "Wgraj lub wklej") }
        static var pauses: String { tr("transcript.pauses", "Pauzy od") }
        static var dynamic: String { tr("transcript.dynamic", "Dynamiczny") }
        static var natural: String { tr("transcript.natural", "Naturalny") }
        static var apply: String { tr("transcript.apply", "Wytnij pauzy") }
        static var restoreShort: String { tr("transcript.restoreShort", "Przywróć") }
        static func pausesCut(_ count: Int) -> String { tr("transcript.pausesCut", "Skrócone pauzy: %ld", count) }
        static var noPauses: String { tr("transcript.noPauses", "Nie ma pauz dłuższych niż wybrany limit.") }
        static var againNarrationYes: String { tr("transcript.againNarrationYes", "Utwórz od nowa napisy lektora") }
        static var replaceTitle: String { tr("transcript.replaceTitle", "To nagranie ma już tekst. Zastąpić go? Poprawki słów znikną, wycięcia zostaną.") }
        static var replaceYes: String { tr("transcript.replaceYes", "Zastąp tekst") }
        static var restore: String { tr("transcript.restore", "Przywróć pauzy") }
        static var toolCut: String { tr("transcript.toolCut", "Wytnij film") }
        static var toolHide: String { tr("transcript.toolHide", "Usuń napis") }
        static var hideSentence: String { tr("transcript.hideSentence", "Usuń napis zdania, film zostaje") }
        static var showSentence: String { tr("transcript.showSentence", "Pokaż napis zdania") }
        static var isCut: String { tr("transcript.isCut", "wycięte z filmu") }
        static var isHidden: String { tr("transcript.isHidden", "usunięte z napisów") }
        static var toolEmphasize: String { tr("transcript.toolEmphasize", "Wyróżnij") }
        static var toolSeek: String { tr("transcript.toolSeek", "Przejdź") }
        static var empty: String { tr("transcript.empty", "Montuj film, usuwając słowa") }
        static var emptyHint: String { tr("transcript.emptyHint", "Wygeneruj napisy na iPadzie, zaimportuj .srt / .vtt / .json albo wklej gotowy tekst.") }
        static var cutSentence: String { tr("transcript.cutSentence", "Wytnij zdanie z filmu") }
        static var restoreSentence: String { tr("transcript.restoreSentence", "Przywróć zdanie") }
        static var editWord: String { tr("transcript.editWord", "Popraw słowo") }
        static var file: String { tr("transcript.file", "Wybierz plik .srt / .vtt / .json / .txt") }
        static var fileHint: String { tr("transcript.fileHint", "Napisy z Whispera na iPadzie, whisper.cpp lub innego programu.") }
        static var paste: String { tr("transcript.paste", "Wklej tekst") }
        static var pasteHint: String { tr("transcript.pasteHint", "Kadr wykryje mowę i rozłoży zdania w czasie. Tekst zostaje dokładnie taki, jak go wkleisz.") }
        static var align: String { tr("transcript.align", "Dopasuj do mowy") }
        static var refine: String { tr("transcript.refine", "Doprecyzuj dopasowanie") }
        static var refineHint: String { tr("transcript.refineHint", "Używa pobranego modelu mowy, żeby trafić dokładniej.") }
        static var source: String { tr("transcript.source", "Nagranie") }
        static var model: String { tr("transcript.model", "Model mowy") }
        static var modelAccurate: String { tr("transcript.modelAccurate", "Dokładny (626 MB)") }
        static var modelTurbo: String { tr("transcript.modelTurbo", "Szybszy (największy plik, ponad 1 GB)") }
        static var modelQuick: String { tr("transcript.modelQuick", "Mały (216 MB, więcej błędów)") }
        static var modelReady: String { tr("transcript.modelReady", "Pobrany, działa offline") }
        static var modelNotReady: String { tr("transcript.modelNotReady", "Pobierze się przy pierwszych napisach") }
        static var modelDelete: String { tr("transcript.modelDelete", "Usuń model z iPada") }
        static var fillerList: String { tr("transcript.fillerList", "Wypełniacze (po przecinku)") }
    }

    enum Reel {
        static var needsVideo: String { tr("reel.needsVideo", "Dodaj film w miejscu z mówioną częścią (01, 02 lub 04).") }
        static var title: String { tr("reel.title", "Rolka krok po kroku") }
        static var build: String { tr("reel.build", "Zbuduj podgląd") }
        static var toTimeline: String { tr("reel.toTimeline", "Na oś czasu") }
        static var add: String { tr("reel.add", "Dodaj") }
        static var replace: String { tr("reel.replace", "Zmień") }
        static var automatic: String { tr("reel.automatic", "Zrobi się samo") }
        static func length(_ seconds: Int) -> String { tr("reel.length", "ok. %ld s", seconds) }
        static var sound: String { tr("reel.sound", "Pasujący dźwięk") }
    }

    enum Presets {
        static func saved(_ name: String) -> String { tr("presets.saved", "Zapisano styl: %@", name) }
        static var importFailed: String { tr("presets.importFailed", "To nie jest prawidłowy plik .kadrpreset.") }
        static var title: String { tr("presets.title", "Style") }
        static var recipes: String { tr("presets.recipes", "Style montażu") }
        static var mine: String { tr("presets.mine", "Moje style") }
        static var save: String { tr("presets.save", "Zapisz jako mój styl") }
        static var name: String { tr("presets.name", "Nazwa stylu") }
        static var importFile: String { tr("presets.importFile", "Wgraj styl .kadrpreset") }
        static var sample: String { tr("presets.sample", "Dobry kadr") }
        static var hint: String { tr("presets.hint", "Styl zmienia kolor, czcionki, ruch i dźwięk naraz. Pauzy wycina tylko w filmie, którego jeszcze nie tniesz. Możesz cofnąć.") }
    }

    enum Color {
        static var wholeFilm: String { tr("color.wholeFilm", "Cały film") }
        static var wholeFilmHint: String { tr("color.wholeFilmHint", "Zaznacz ujęcie na osi czasu, żeby dać filtr tylko jemu.") }
        static var thisShot: String { tr("color.thisShot", "To ujęcie") }
        static var shotLook: String { tr("color.shotLook", "Filtr jednego ujęcia") }
        static var likeFilm: String { tr("color.likeFilm", "Jak w całym filmie") }
        static var title: String { tr("color.title", "Kolor") }
        static var auto: String { tr("color.auto", "Przeanalizuj kadry i zaproponuj filtr") }
        static var intensity: String { tr("color.intensity", "Siła filtra") }
        static var basic: String { tr("color.basic", "Korekcja") }
        static var exposure: String { tr("color.exposure", "Ekspozycja") }
        static var contrast: String { tr("color.contrast", "Kontrast") }
        static var highlights: String { tr("color.highlights", "Światła") }
        static var shadows: String { tr("color.shadows", "Cienie") }
        static var temperature: String { tr("color.temperature", "Temperatura") }
        static var tint: String { tr("color.tint", "Zieleń lub magenta") }
        static var saturation: String { tr("color.saturation", "Nasycenie") }
        static var wheels: String { tr("color.wheels", "Koła koloru") }
        static var midtones: String { tr("color.midtones", "Środek") }
        static var parade: String { tr("color.parade", "Osobno czerwony, zielony i niebieski") }
        static var scope: String { tr("color.scope", "Wykres jasności") }
        static var noLook: String { tr("color.noLook", "Bez filtra") }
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
        static var bloom: String { tr("color.bloom", "Poświata") }
        static var halation: String { tr("color.halation", "Czerwona poświata") }
        static var grain: String { tr("color.grain", "Ziarno") }
        static var grainChroma: String { tr("color.grainChroma", "Kolor ziarna") }
        static var vignette: String { tr("color.vignette", "Winieta") }
        static var aces: String { tr("color.aces", "Krzywa filmowa (ACES)") }
        static var shadowWarmth: String { tr("color.shadowWarmth", "Ciepło cieni") }
        static var highlightWarmth: String { tr("color.highlightWarmth", "Ciepło świateł") }
        static var lut: String { tr("color.lut", "LUT 3D (.cube)") }
        static var lutImport: String { tr("color.lutImport", "Importuj .cube") }
        static var lutMix: String { tr("color.lutMix", "Siła LUT") }
        static var accept: String { tr("color.accept", "Zastosuj") }
        static var acceptRecipe: String { tr("color.acceptRecipe", "Zastosuj cały styl") }
        static var strength: String { tr("color.strength", "Siła propozycji") }
        static var analysing: String { tr("color.analysing", "Oglądam 6 kadrów\u{2026}") }
        static var bestRecipe: String { tr("color.bestRecipe", "Najlepiej pasuje") }
        static var median: String { tr("color.median", "Mediana jasności") }
        static var clipped: String { tr("color.clipped", "Przepalone") }
        static var range: String { tr("color.range", "Rozpiętość") }
        static var deep: String { tr("color.deep", "Głębokie cienie") }
    }

    enum Captions {
        static var arrangement: String { tr("captions.arrangement", "Układ") }
        /// Sections are remembered by their names, so no two may have the same.
        static var placement: String { tr("captions.placement", "Położenie w kadrze") }
        static var colours: String { tr("captions.colours", "Kolor i tło") }
        static var leaderHint: String { tr("captions.leaderHint", "Przeciągnij kółko w podglądzie na rzecz, którą opisujesz.") }
        static var listMark: String { tr("captions.listMark", "Znak przed punktem") }
        static var listDot: String { tr("captions.listDot", "Kropka") }
        static var listNumber: String { tr("captions.listNumber", "Numer") }
        static var side: String { tr("captions.side", "Wyrównanie") }
        static var sideLeft: String { tr("captions.sideLeft", "Do lewej") }
        static var sideMiddle: String { tr("captions.sideMiddle", "Środek") }
        static var sideRight: String { tr("captions.sideRight", "Do prawej") }
        static var lineDelay: String { tr("captions.lineDelay", "Kolejny wiersz po") }
        static var smallerSecond: String { tr("captions.smallerSecond", "Dalsze wiersze mniejsze") }
        static var returnHint: String { tr("captions.returnHint", "Enter w tekście zaczyna nowy wiersz. Wiersze mogą pojawiać się po kolei.") }
        static var leader: String { tr("captions.leader", "Linia do punktu w obrazie") }
        static var hideUnderTitle: String { tr("captions.hideUnderTitle", "Usuń napisy pod tym tytułem") }
        static var noneHere: String { tr("captions.noneHere", "W tym miejscu nie ma napisu") }
        static var phraseHidden: String { tr("captions.phraseHidden", "Napis ukryty, głos zostaje") }
        static var showHidden: String { tr("captions.showHidden", "Przywróć ukryte napisy") }
        static var pop: String { tr("captions.pop", "Wyskakujące słowa") }
        static var title: String { tr("captions.title", "Napisy") }
        static var visible: String { tr("captions.visible", "Pokaż napisy") }
        static var style: String { tr("captions.style", "Animacja") }
        static var font: String { tr("captions.font", "Czcionka") }
        static var box: String { tr("captions.box", "Etykieta pod tekstem") }
        static var boxColor: String { tr("captions.boxColor", "Kolor etykiety") }
        static var outline: String { tr("captions.outline", "Obrys liter") }
        static var backing: String { tr("captions.backing", "Cień pod tekstem") }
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
            case .popWord: pop
            case .handwriting: tr("captions.handwriting", "Pismo")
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
        static var zoom: String { tr("motion.zoom", "Zbliżenia") }
        static var none: String { tr("motion.none", "Bez ruchu") }
        static var punchIn: String { tr("motion.punchIn", "Skokowe zbliżenia") }
        static var breathing: String { tr("motion.breathing", "Oddychanie") }
        static var amount: String { tr("motion.amount", "Skala") }
        static var every: String { tr("motion.every", "Co który fragment") }
        static var spring: String { tr("motion.spring", "Sprężyna") }
        static var curve: String { tr("motion.curve", "Krzywa prędkości") }
        static var curveHint: String { tr("motion.curveHint", "Przeciągnij uchwyty palcem lub Apple Pencil.") }
        static var transitions: String { tr("motion.transitions", "Domyślne przejście") }
        static var applyToAll: String { tr("motion.applyToAll", "Ustaw między wszystkimi ujęciami") }
        static var optional: String { tr("motion.optional", "dynamiczne") }
        static var reframe: String { tr("motion.reframe", "Śledź mówcę w kadrze") }
        static var reframeHint: String { tr("motion.reframeHint", "Dla poziomych nagrań w formacie 9:16. Obejmuje wszystkie takie nagrania w filmie, a własne kadry zostawia.") }
        static var reframed: String { tr("motion.reframed", "Kadr podąża za mówcą.") }
        static var noSubject: String { tr("motion.noSubject", "Nie znalazłem osoby w tym nagraniu.") }

        static func transition(_ kind: TransitionKind) -> String {
            switch kind {
            case .cut: tr("transition.cut", "Twarde cięcie")
            case .filmDissolve: tr("transition.filmDissolve", "Przenikanie filmowe")
            case .lumaFade: tr("transition.lumaFade", "Przez światło")
            case .softFilmFlash: tr("transition.softFilmFlash", "Błysk filmu")
            case .gentleZoom: tr("transition.gentleZoom", "Miękki zoom")
            case .whipPan: tr("transition.whipPan", "Szybki obrót kamery")
            case .throughBlack: tr("transition.throughBlack", "Przez czerń")
            case .throughBlur: tr("transition.throughBlur", "Przez rozmycie")
            case .pushLeft: tr("transition.pushLeft", "Przesunięcie w bok")
            case .pushUp: tr("transition.pushUp", "Przesunięcie w górę")
            case .softWipe: tr("transition.softWipe", "Miękkie odsłonięcie")
            }
        }
    }

    enum Audio {
        static var camera: String { tr("audio.camera", "Kamera") }
        static var recorder: String { tr("audio.recorder", "Rejestrator") }
        static func voiceKind(_ kind: VoiceKind) -> String {
            switch kind {
            case .camera: camera
            case .recorder: recorder
            case .commentary: tr("audio.commentary", "Lektor")
            }
        }
        static var voiceReduction: String { tr("audio.voiceReduction", "Rozmówca pod lektorem") }
        static var recorderPreset: String { tr("audio.recorderPreset", "Dźwięk z rejestratora") }
        static var recorderNoise: String { tr("audio.recorderNoise", "Szum rejestratora") }
        static var nobodySpeaks: String { tr("audio.nobodySpeaks", "W tych nagraniach nikt nie mówi, więc nie ma pauz do skrócenia. Jeśli to pomyłka, ustaw przy ujęciu „Dźwięk nagrania: Mowa”.") }
        static var microphoneBusy: String { tr("audio.microphoneBusy", "Mikrofon jest teraz zajęty. Zakończ rozmowę albo zamknij inną aplikację, która nagrywa, i spróbuj ponownie.") }
        static var recordingInterrupted: String { tr("audio.recordingInterrupted", "Nagrywanie zostało przerwane przez połączenie albo inną aplikację. To, co już powiedziano, jest w filmie.") }
        static var whatIsIt: String { tr("audio.whatIsIt", "Co jest w tych plikach?") }
        static var measure: String { tr("audio.measure", "Zmierz głośność całego filmu") }
        static func tooLoud(_ value: Double) -> String { tr("audio.tooLoud", "W najgłośniejszym miejscu dźwięk jest za głośny o %.1f dB i zostanie ściszony przy eksporcie. Jeśli to słychać, ścisz muzykę albo odgłosy.", value) }
        static var peaksFine: String { tr("audio.peaksFine", "Najgłośniejsze miejsca mieszczą się w normie.") }
        static func syncedPart(_ from: String, _ to: String) -> String { tr("audio.syncedPart", "Zsynchronizowano. Mikrofon nagrywał od %@ do %@. W pozostałych miejscach zostaje dźwięk z kamery.", from, to) }
        static func deleteQuestion(_ name: String) -> String { tr("audio.deleteQuestion", "Usunąć dźwięk „%@”? Filmy, w których jest, trzeba będzie przed eksportem poprawić. Tego nie można cofnąć.", name) }
        static var captionNarration: String { tr("audio.captionNarration", "Generuj napisy z tego nagrania") }
        static var narration: String { tr("audio.narration", "Lektor") }
        static var narrationHint: String { tr("audio.narrationHint", "Mów do filmu: nagranie zaczyna się tam, gdzie stoi czerwona linia. Film gra bez dźwięku, żeby mikrofon go nie słyszał.") }
        static var record: String { tr("audio.record", "Nagraj lektora") }
        static var stopRecording: String { tr("audio.stopRecording", "Zakończ nagranie") }
        static var narrationFile: String { tr("audio.narrationFile", "Dodaj nagrany plik") }
        static var noMicrophone: String { tr("audio.noMicrophone", "Kadr nie ma zgody na mikrofon. Włącz ją w Ustawieniach iPada → Kadr.") }
        static func cutsMoved(_ count: Int, _ all: Int) -> String { tr("audio.cutsMoved", "Cięcia dopasowane do rytmu: %ld z %ld. Pozostałe były za daleko od uderzenia.", count, all) }
        static var title: String { tr("audio.title", "Dźwięk") }
        static var imported: String { tr("audio.imported", "Moje pliki") }
        static func syncedSeveral(_ count: Int, _ all: Int) -> String { tr("audio.syncedSeveral", "Dźwięk dopasowany do %ld z %ld nagrań.", count, all) }
        static func synced(_ offset: Double, _ confidence: Int) -> String { tr("audio.synced", "Zsynchronizowano: %.2f s, pewność %ld%%", offset, confidence) }
        static var needsMusic: String { tr("audio.needsMusic", "Najpierw dodaj muzykę.") }
        static func beatsFound(_ count: Int) -> String { tr("audio.beatsFound", "Znalezione uderzenia: %ld", count) }
        static var beat: String { tr("audio.beat", "Rytm") }
        static var voice: String { tr("audio.voice", "Głos") }
        static var mastering: String { tr("audio.mastering", "Wyrównaj i oczyść głos") }
        static var preset: String { tr("audio.preset", "Mikrofon") }
        static var highPass: String { tr("audio.highPass", "Odcięcie dudnienia") }
        static var deEss: String { tr("audio.deEss", "Mniej syczenia") }
        static var isolation: String { tr("audio.isolation", "Izolacja głosu") }
        static var noise: String { tr("audio.noise", "Redukcja szumu") }
        static var presence: String { tr("audio.presence", "Wyrazistość") }
        static var ratio: String { tr("audio.ratio", "Kompresja") }
        static var external: String { tr("audio.external", "Dźwięk z zewnętrznego mikrofonu") }
        static var externalHint: String { tr("audio.externalHint", "WAV lub M4A, np. z PreSonus Studio 24c. Kadr dopasuje go po fali do dźwięku z iPhone\u{2019}a.") }
        static var externalAdd: String { tr("audio.externalAdd", "Wybierz i zsynchronizuj") }
        static var externalRemove: String { tr("audio.externalRemove", "Wróć do dźwięku z iPhone\u{2019}a") }
        static var externalOffset: String { tr("audio.externalOffset", "Ręczna korekta") }
        static var ducking: String { tr("audio.ducking", "Ściszaj muzykę pod głosem") }
        static var attack: String { tr("audio.attack", "Atak") }
        static var release: String { tr("audio.release", "Powrót") }
        static var musicReduction: String { tr("audio.musicReduction", "Ściszenie muzyki") }
        static var ambientReduction: String { tr("audio.ambientReduction", "Ściszenie tła") }
        static var library: String { tr("audio.library", "Biblioteka dźwięków") }
        static var libraryOpen: String { tr("audio.libraryOpen", "Otwórz bibliotekę") }
        static var importFiles: String { tr("audio.importFiles", "Importuj .wav / .m4a / .mp3") }
        static var favorites: String { tr("audio.favorites", "Ulubione") }
        static var mood: String { tr("audio.mood", "Nastrój") }
        static var underVoice: String { tr("audio.underVoice", "Słuchaj pod głosem") }
        static func belowVoice(_ value: Int, isClose: Bool) -> String {
            if value <= 0 { return tr("audio.overVoice", "Za głośno: zagłusza głos") }
            return isClose ? tr("audio.nearVoice", "Za głośno: tylko %ld dB pod głosem", value) : tr("audio.belowVoice", "%ld dB pod głosem", value)
        }
        static var loop: String { tr("audio.loop", "pętla") }
        static var stop: String { tr("audio.stop", "Zatrzymaj") }
        static var place: String { tr("audio.place", "Miejsce w dźwięku") }
        static var kind: String { tr("audio.kind", "Rodzaj") }
        static var allMoods: String { tr("audio.allMoods", "Wszystkie") }
        static var noResults: String { tr("audio.noResults", "Brak dźwięków dla tego wyboru.") }
        static var tracks: String { tr("audio.tracks", "Ścieżki") }
        static var autoSFX: String { tr("audio.autoSFX", "Automatyczne odgłosy") }
        static var autoSFXHint: String { tr("audio.autoSFXHint", "Dźwięki przy wejściach nakładek, tytułów i wyróżnionych słów.") }
        static var onOverlay: String { tr("audio.onOverlay", "Nakładka") }
        static var onTitle: String { tr("audio.onTitle", "Tytuł") }
        static var onKeyword: String { tr("audio.onKeyword", "Wyróżnione słowo") }
        static var onTransition: String { tr("audio.onTransition", "Przejście") }
        static var beats: String { tr("audio.beats", "Rytm muzyki") }
        static var beatMarkers: String { tr("audio.beatMarkers", "Znaczniki na uderzeniach") }
        static var varied: String { tr("audio.varied", "Zmieniaj podobne dźwięki") }
        static var strongBeats: String { tr("audio.strongBeats", "Tylko mocne uderzenia") }
        static var beatSnap: String { tr("audio.beatSnap", "Dopasuj cięcia do rytmu") }
        static var empty: String { tr("audio.empty", "Tu jeszcze nic nie ma. Zaimportuj własne pliki.") }

        static func presetName(_ preset: VoicePreset) -> String {
            switch preset {
            case .iphone: tr("audio.presetIphone", "Głos z iPhone\u{2019}a")
            case .externalMic: tr("audio.presetExternal", "Zewnętrzny mikrofon")
            case .vocalGuitar: tr("audio.presetGuitar", "Wokal i gitara")
            case .reverberant: tr("audio.presetReverb", "Nagranie z pogłosem")
            }
        }

        static func shelf(_ shelf: SoundShelf) -> String {
            switch shelf {
            case .music: Timeline.music
            case .ambient: tr("audio.shelfAmbient", "Tło")
            case .places: tr("audio.shelfPlaces", "Miejsca")
            case .sfx: Timeline.sfx
            case .narration: narration
            }
        }

        static func lane(_ lane: AudioLane) -> String {
            switch lane {
            case .music: Timeline.music
            case .ambient: Timeline.ambient
            case .sfx: Timeline.sfx
            case .narration: narration
            }
        }
    }

    enum Export {
        static func waiting(_ count: Int) -> String { tr("export.waiting", "Miejsca bez filmu: %ld. W gotowym filmie ich nie będzie.", count) }
        static var earlier: String { tr("export.earlier", "Wcześniejsze pliki") }
        static var levelsSound: String { tr("export.levelsSound", "Wyrównaj dźwięk do −14 LUFS") }
        static var fcpxmlHint: String { tr("export.fcpxmlHint", "Plik przenosi cięcia, nakładki i głośność. Ściszanie muzyki pod głosem, wygaszenia i przesunięty dźwięk trzeba tam ustawić jeszcze raz.") }
        static func fewChapters(_ count: Int) -> String { tr("export.fewChapters", "Skopiowane, ale YouTube potrzebuje co najmniej trzech rozdziałów, a jest: %ld. Rozdział robi się z tytułu.", count) }
        static func skippedChapters(_ count: Int) -> String { tr("export.skippedChapters", "Skopiowane. Pominięte tytuły: %ld, bo rozdział musi trwać co najmniej 10 sekund.", count) }
        static func someFailed(_ count: Int, _ all: Int, _ list: String) -> String { tr("export.someFailed", "Nie udało się wyeksportować %ld z %ld filmów. Pozostałe są gotowe.\n%@", count, all, list) }
        static func deleteUnsaved(_ name: String) -> String { tr("export.deleteUnsaved", "Usunąć „%@”? Tego filmu nie ma jeszcze w Zdjęciach.", name) }
        static func putAway(_ name: String) -> String { tr("export.putAway", "Usuń: %@", name) }
        static func more(_ count: Int) -> String { tr("export.more", "i jeszcze %ld", count) }
        static var chapterStart: String { tr("export.chapterStart", "Początek") }
        static var chapters: String { tr("export.chapters", "Kopiuj rozdziały do opisu na YouTube") }
        static var chaptersCopied: String { tr("export.chaptersCopied", "Rozdziały skopiowane. Wklej je w opisie filmu.") }
        static var keepOpen: String { tr("export.keepOpen", "Zostaw Kadr otwarty. W tle iPad przerywa eksport i film rusza od początku po powrocie.") }
        /// Behind the name of a film that is made again
        static var again: String { tr("export.again", "od początku, po przerwie") }
        static var goesOn: String { tr("export.goesOn", "Dokańczam eksport, który przerwał się, gdy iPad zamknął Kadr.") }
        static var dismiss: String { tr("export.dismiss", "Schowaj") }
        static var title: String { tr("export.title", "Eksport") }
        static var video: String { tr("export.video", "Film") }
        static var startOpen: String { tr("export.startOpen", "Eksportuj tylko otwarty film") }
        static var start: String { tr("export.start", "Eksportuj film") }
        static var codec: String { tr("export.codec", "Kodek") }
        static var hevc: String { tr("export.hevc", "HEVC (zalecany)") }
        static var h264: String { tr("export.h264", "H.264 (starsze urządzenia)") }
        static var master: String { tr("export.master", "ProRes (do dalszej obróbki)") }
        static func size(_ size: String) -> String { tr("export.size", "Rozmiar około %@", size) }
        static func loudness(_ value: Double) -> String { tr("export.loudness", "Głośność filmu: %@ LUFS. YouTube i Instagram wyrównują do około −14.", String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",").replacingOccurrences(of: "-", with: "−")) }
        static var several: String { tr("export.several", "Kilka filmów naraz") }
        static func startSeveral(_ count: Int) -> String { tr("export.startSeveral", "Eksportuj wybrane (%ld)", count) }
        static func saveAll(_ count: Int) -> String { tr("export.saveAll", "Zapisz wszystkie w Zdjęciach (%ld)", count) }
        static var resolution: String { tr("export.resolution", "Rozdzielczość") }
        static var quality: String { tr("export.quality", "Jakość (Mb/s)") }
        static var frameRate: String { tr("export.frameRate", "Klatki na sekundę") }
        static var files: String { tr("export.files", "Napisy i lista cięć") }
        static var srt: String { tr("export.srt", "Napisy .srt (YouTube)") }
        static var vtt: String { tr("export.vtt", "Napisy .vtt") }
        static var fcpxml: String { tr("export.fcpxml", "Lista cięć .fcpxml") }
        static var passthrough: String { tr("export.passthrough", "Podmień tylko dźwięk w nagraniu") }
        static var passthroughHint: String { tr("export.passthroughHint", "Podmienia tylko dźwięk w oryginalnym nagraniu. Obraz bez ponownej kompresji, Dolby Vision zostaje.") }
        static var saveToPhotos: String { tr("export.saveToPhotos", "Zapisz w Zdjęciach") }
        static var savedToPhotos: String { tr("export.savedToPhotos", "Zapisano w Zdjęciach.") }
        static var savesToPhotos: String { tr("export.savesToPhotos", "Od razu zapisz w Zdjęciach") }
        static var ready: String { tr("export.ready", "Plik gotowy") }
        static var photosDenied: String { tr("export.photosDenied", "Brak zgody na zapis w Zdjęciach. Włącz ją w Ustawieniach iPada.") }
    }

    enum Sources {
        static var title: String { tr("sources.title", "Źródło") }
        static var own: String { tr("sources.own", "To mój materiał") }
        static var name: String { tr("sources.name", "Tytuł") }
        static var author: String { tr("sources.author", "Autor lub kanał") }
        static var link: String { tr("sources.link", "Link") }
        static var licence: String { tr("sources.licence", "Licencja lub zgoda") }
        static var note: String { tr("sources.note", "Notatka") }
        static var badLink: String { tr("sources.badLink", "To nie wygląda na adres strony, więc nie da się go otworzyć dotknięciem.") }
        static var sign: String { tr("sources.sign", "Podpis źródła") }
        static func signature(_ text: String) -> String { tr("sources.signature", "Źródło: %@", text) }
        static var signed: String { tr("sources.signed", "Podpis stoi dokładnie tak długo jak wstawka.") }
        static var hint: String { tr("sources.hint", "Kadr zapamięta to przy tym pliku, także w następnych filmach. Wpis trafia do opisu i listy źródeł w Eksporcie.") }
    }

    enum Publish {
        static var title: String { tr("publish.title", "Do publikacji") }
        static var intro: String { tr("publish.intro", "Wstęp do opisu tego filmu") }
        static var links: String { tr("publish.links", "Stałe linki pod każdym filmem") }
        static var linksHint: String { tr("publish.linksHint", "Stałe linki są wspólne dla wszystkich filmów. Rozdziały, źródła i muzykę Kadr dopisze sam.") }
        static var preview: String { tr("publish.preview", "Podgląd opisu") }
        static var copy: String { tr("publish.copy", "Kopiuj opis") }
        static func tooLong(_ count: Int) -> String { tr("publish.tooLong", "Opis ma %ld znaków, a YouTube przyjmuje 5000.", count) }
        static var chapters: String { tr("publish.chapters", "Rozdziały:") }
        static var pictures: String { tr("publish.pictures", "Źródła:") }
        static var music: String { tr("publish.music", "Muzyka i dźwięki:") }
        static var effects: String { tr("publish.effects", "Efekty dźwiękowe:") }
        static var list: String { tr("publish.list", "Użyte materiały") }
        static var nothing: String { tr("publish.nothing", "W tym filmie nie ma cudzych materiałów. Źródło ujęcia, wstawki i dźwięku wpiszesz w panelu po prawej.") }
        static var noSource: String { tr("publish.noSource", "bez źródła") }
        static func licence(_ name: String) -> String { tr("publish.licence", "Licencja: %@", name) }
        static func reportAbout(_ length: String) -> String { tr("publish.reportAbout", "Użyte materiały. Długość filmu: %@", length) }
        static var copyList: String { tr("publish.copyList", "Kopiuj listę") }
        static var pdf: String { tr("publish.pdf", "Lista jako PDF") }
        static var pdfHint: String { tr("publish.pdfHint", "Gotowy PDF pojawi się na górze tego okna. Linki w nim można dotknąć.") }
        static var fileEnding: String { tr("publish.fileEnding", "źródła") }
        static var checks: String { tr("publish.checks", "Warto sprawdzić") }
        static var checksHint: String { tr("publish.checksHint", "Dotknij, żeby przejść do miejsca w filmie. Eksport działa także bez tych poprawek.") }
        static func withoutSource(_ name: String, _ time: String) -> String { tr("publish.withoutSource", "Wstawka bez źródła: %@ (%@)", name, time) }
        static func noFilm(_ time: String) -> String { tr("publish.noFilm", "Puste miejsce na film (%@). W gotowym filmie go nie będzie.", time) }
        static func missing(_ name: String) -> String { tr("publish.missing", "Brakuje pliku: %@", name) }
        static var tooLoud: String { tr("publish.tooLoud", "Całość jest za głośna i może trzeszczeć.") }
        static func coversVoice(_ name: String) -> String { tr("publish.coversVoice", "„%@” zagłusza głos.", name) }
        static func hardlyHeard(_ name: String) -> String { tr("publish.hardlyHeard", "„%@” jest prawie niesłyszalne.", name) }
        static func covered(_ text: String) -> String { tr("publish.covered", "Napis wchodzi pod przyciski aplikacji: %@", text) }
        static var coveredCaptions: String { tr("publish.coveredCaptions", "Napisy z mowy wchodzą pod przyciski aplikacji.") }
    }

    enum Update {
        static var title: String { tr("update.title", "Aktualizacje") }
        static func installed(_ version: String) -> String { tr("update.installed", "Zainstalowana wersja: %@", version) }
        static var check: String { tr("update.check", "Sprawdź aktualizacje") }
        static var asking: String { tr("update.asking", "Sprawdzam…") }
        static var current: String { tr("update.current", "Masz najnowszą wersję.") }
        static var failed: String { tr("update.failed", "Nie udało się sprawdzić. Potrzebny jest internet; spróbuj jeszcze raz za chwilę.") }
        static func found(_ version: String) -> String { tr("update.found", "Jest nowa wersja: %@", version) }
        static var news: String { tr("update.news", "Co nowego") }
        static var openStore: String { tr("update.openStore", "Otwórz SideStore") }
        static var openPage: String { tr("update.openPage", "Otwórz stronę z wersją") }
        static var storeHint: String { tr("update.storeHint", "W SideStore wybierz „My Apps” i zaktualizuj Kadr. Projekty zostają.") }
        static var pageHint: String { tr("update.pageHint", "Pobierz Kadr.ipa i zainstaluj na obecną wersję. Projekty zostają.") }
    }

    enum Licences {
        static var title: String { tr("licences.title", "Licencje") }
        static var speech: String { tr("licences.speech", "Rozpoznawanie mowy") }
        static var fonts: String { tr("licences.fonts", "Czcionki (SIL Open Font License)") }
        static var packFonts: String { tr("licences.packFonts", "Czcionki z paczek (SIL Open Font License)") }
        static var sounds: String { tr("licences.sounds", "Muzyka i dźwięki") }
        static var soundsText: String { tr("licences.soundsText", "Muzyka i dźwięki biblioteki są na licencji CC0 1.0: wolno ich używać także w filmach, które zarabiają, bez podawania autora.") }
        static func authors(_ names: String) -> String { tr("licences.authors", "Dziękujemy autorom: %@", names) }
    }

    enum Settings {
        static var openSystem: String { tr("settings.openSystem", "Otwórz Ustawienia") }
        static var title: String { tr("settings.title", "Projekty i ustawienia") }
        static var privacy: String { tr("settings.privacy", "Kadr działa w 100% na iPadzie. Sieć służy tylko do jednorazowego pobrania modelu mowy i do sprawdzenia aktualizacji, gdy sam o to poprosisz.") }
        static var shortcuts: String { tr("settings.shortcuts", "Skróty klawiszowe") }
        static var shortcutsList: String { tr("settings.shortcutsList", "Spacja: odtwórz · J / K / L: 3 sekundy wstecz, zatrzymaj, odtwórz i przyspiesz · S: podziel · Q / W: utnij ujęcie od najbliższego cięcia do czerwonej linii i od niej do następnego · X lub Backspace: usuń · M: znacznik · B / I / T: pokaż lub schowaj bibliotekę, ustawienia, oś czasu · ⌘Z / ⇧⌘Z: cofnij i ponów · ← / →: klatka · ⇧← / ⇧→: sekunda · ↑ / ↓: poprzednie i następne cięcie · [ / ]: oddal i przybliż oś · ⌘1 do ⌘5: strony · ⌘E: eksport · ⌘A: zaznacz wszystkie elementy · Esc: zakończ zaznaczanie") }
        static var transcription: String { tr("settings.transcription", "Napisy z mowy") }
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
        static var title: String { tr("scan.title", "Zgłoś problem") }
        static var intro: String { tr("scan.intro", "Popracuj w aplikacji tak jak zwykle. Kadr zapisuje w tle, co się dzieje: zacięcia, błędy i czas działania. Na koniec zrób skan i wyślij plik osobie, która pomaga Ci z aplikacją.") }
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
        static var sendHint: String { tr("scan.sendHint", "Wybierz „Zachowaj w Plikach” i wyślij plik osobie, która pomaga Ci z aplikacją. W pliku nie ma nagrań ani transkrypcji, a nazwy projektów i plików są usunięte. Są w nim Twoje uwagi.") }
        static var results: String { tr("scan.results", "Wyniki sprawdzenia") }

        static func step(_ step: GuideStep) -> String {
            switch step {
            case .addFilm: tr("guide.addFilm", "Dodaj nagranie z iPhone\u{2019}a")
            case .play: tr("guide.play", "Obejrzyj film przez kilkanaście sekund")
            case .crop: tr("guide.crop", "Zmień format i wykadruj ujęcie")
            case .transcribe: tr("guide.transcribe", "Zrób napisy")
            case .cutWords: tr("guide.cutWords", "Wytnij słowa i pauzy")
            case .look: tr("guide.look", "Zmień wygląd obrazu")
            case .sound: tr("guide.sound", "Dodaj muzykę lub odgłosy tła")
            case .cutout: tr("guide.cutout", "Zostaw samą osobę, bez tła")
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
            case .transcribe: tr("guide.transcribe.how", "Zakładka Tekst, przycisk „Generuj napisy”. Za pierwszym razem pobierze model mowy, włącz Wi-Fi.")
            case .cutWords: tr("guide.cutWords.how", "W Tekście wybierz Wytnij film i dotknij słów, potem użyj Wytnij pauzy.")
            case .look: tr("guide.look.how", "Zakładka Kolor, wybierz filtr z lewej strony i przytrzymaj Oryginał.")
            case .sound: tr("guide.sound.how", "Zakładka Dźwięk, lista z lewej strony.")
            case .cutout: tr("guide.cutout.how", "Dotknij ujęcia na osi czasu, z prawej otwórz „Tło za osobą” i wybierz „Sama osoba”. Sprawdź włosy i dłonie.")
            case .steady: tr("guide.steady.how", "W tym samym miejscu włącz Uspokój obraz.")
            case .speed: tr("guide.speed.how", "Dotknij ujęcia na osi czasu i z prawej otwórz „Tempo”.")
            case .reels: tr("guide.reels.how", "Gdy film ma napisy: zakładka Rolka, Znajdź najlepsze fragmenty.")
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
    case otherKind, cannotReadFrames, noVideoTrack, noAudioTrack, emptyTimeline, metalUnavailable
    case fontNotReadable, syncFailed, noSpeech, modelDownload, modelMissing
    case exportFailed(String)
    case interrupted, interruptedCaptions
    case missingFile(String)
    case missingSound(String)
    case diskFull(Int64)
    case noRoom(Int64)

    var errorDescription: String? {
        switch self {
        case .otherKind: L.Errors.otherKind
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
        case .interrupted: L.Errors.interrupted
        case .interruptedCaptions: L.Errors.interruptedCaptions
        case .missingFile(let name): L.Errors.missingFile(name)
        case .missingSound(let name): L.Errors.missingSound(name)
        case .diskFull(let bytes): L.Errors.diskFull(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
        case .noRoom(let bytes): L.Errors.noRoom(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
        }
    }
}
