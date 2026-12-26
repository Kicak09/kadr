import Foundation

enum SpringPreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case editorialCrisp, velvetSettle, microSnap, slowBreath
    var id: String { rawValue }

    var title: String {
        switch self {
        case .editorialCrisp: "Editorial Crisp"
        case .velvetSettle: "Velvet Settle"
        case .microSnap: "Micro Snap"
        case .slowBreath: "Slow Breath"
        }
    }

    var solver: SpringSolver {
        switch self {
        case .editorialCrisp: SpringSolver(mass: 1, stiffness: 210, damping: 26)
        case .velvetSettle: SpringSolver(mass: 1, stiffness: 90, damping: 19)
        case .microSnap: SpringSolver(mass: 1, stiffness: 420, damping: 30)
        case .slowBreath: SpringSolver(mass: 1, stiffness: 28, damping: 10.6)
        }
    }
}

enum ZoomMode: String, Codable, CaseIterable, Sendable, Identifiable {
    /// No movement at all.
    case none
    /// Every n-th piece starts closer.
    case punchIn
    /// The frame slowly grows over the whole piece.
    case breathing
    var id: String { rawValue }
}

struct MotionSettings: Codable, Sendable, Equatable {
    var zoomMode: ZoomMode = .none
    /// Largest scale, 1.09 = 109 %.
    var zoomAmount: Double = 1.05
    /// Punch in on every n-th piece.
    var punchEvery: Int = 2
    var spring: SpringPreset = .velvetSettle
    var curve = CubicBezierCurve.cinematic
    var defaultTransition = ClipTransition()
}

struct PauseSettings: Codable, Sendable, Equatable {
    var threshold: Double
    var padding: Double

    static let dynamic = PauseSettings(threshold: 0.35, padding: 0.055)
    static let natural = PauseSettings(threshold: 0.65, padding: 0.120)
}

/// Which sounds are played automatically. Values are ids from catalog.json.
struct AutoSFXSettings: Codable, Sendable, Equatable {
    var isEnabled = false
    var overlaySound: String?
    var emphasisSound: String?
    var titleSound: String?
    var transitionSound: String?
    var volume: Double = 0.25
    /// Takes turns with related sounds; `nil` = yes
    var isVaried: Bool?

    /// Sounds of one kind that may stand for each other
    static let relatives: [String: [String]] = {
        let families = [["soft_pop", "bubble_pop", "low_pop"], ["click", "mouse_click", "key_press"], ["soft_whoosh", "air_whoosh", "swipe"], ["fast_whoosh", "whip", "swipe"],
                        ["soft_hit", "drum_hit", "low_pop"], ["paper_rustle", "page_turn"], ["shutter", "slide_projector"], ["pencil", "paper_rustle"], ["keyboard", "typewriter"]]
        var result: [String: [String]] = [:]
        for family in families { for sound in family where result[sound] == nil { result[sound] = family.filter { $0 != sound } } }
        return result
    }()
}

struct ReelSlot: Codable, Sendable, Equatable, Identifiable {
    enum Role: String, Codable, Sendable { case main, insert }
    var id = UUID()
    var role: Role
    var title: String
    var hint: String
    var automation: String
    var suggestedDuration: Double
    var mediaID: UUID?
}

/// A complete editing recipe, not just a colour filter.
struct EditingRecipePreset: Codable, Sendable, Equatable, Identifiable {
    static let fileExtension = "kadrpreset"

    var id: String
    var name: String
    var summary: String
    var isBuiltIn = false
    var look: LookParameters
    var captionStyle: CaptionStyle
    /// Style for chapters and titles made while this recipe is active.
    var titleStyle: CaptionStyle
    var motion: MotionSettings
    var pauses: PauseSettings
    var ambientSound: String?
    var ambientVolume: Double
    var musicSound: String?
    var musicVolume: Double = 0.3
    var ducking: DuckingSettings
    var sfx: AutoSFXSettings
    var overlayFrame: OverlayFrameStyle
    var overlayLayout: OverlayLayout = .framed
    /// Offers cuts snapped to the beat of the music.
    var syncsCutsToBeat = false
    var slots: [ReelSlot]
}

extension EditingRecipePreset {
    private static func slots(hook: String, idea: String, insert: String, close: String,
                              opening: Double = 3, body: Double = 14, middle: Double = 6,
                              end: Double = 5, automation: [String]) -> [ReelSlot] {
        [ReelSlot(role: .main, title: "01. Hook 0–3 s", hint: hook, automation: automation[0], suggestedDuration: opening),
         ReelSlot(role: .main, title: "02. Główna myśl", hint: idea, automation: automation[1], suggestedDuration: body),
         ReelSlot(role: .insert, title: "03. Przykład / Zrzut", hint: insert, automation: automation[2], suggestedDuration: middle),
         ReelSlot(role: .main, title: "04. Domknięcie / CTA", hint: close, automation: automation[3], suggestedDuration: end)]
    }

    static let builtIn: [EditingRecipePreset] = [
        productivity, essay, cinematicEssay, deskCraft, igMinimal, fastReel, bigWord,
        nostalgia35, noirDocumentary, morningVlog, nightDiary,
    ]

    static let productivity = EditingRecipePreset(
        id: "productivity", name: "Produktywność",
        summary: "Czyste cięcia, punch-in do 109%, zakreślacz na słowach kluczowych.", isBuiltIn: true,
        look: LookPreset.cleanWarm.parameters,
        captionStyle: CaptionStyle(fontID: "Inter", accentFontID: "Caveat", weight: 650,
                                   animation: .markerHighlight, emphasis: .keywords, size: 0.056,
                                   accentColor: .butter),
        titleStyle: CaptionStyle(fontID: "Caveat", accentFontID: "Inter", weight: 700, animation: .handDrawnUnderline,
                                 size: 0.095, verticalPosition: 0.30, accentColor: .sage),
        motion: MotionSettings(zoomMode: .punchIn, zoomAmount: 1.09, punchEvery: 2, spring: .editorialCrisp),
        pauses: PauseSettings(threshold: 0.32, padding: 0.055),
        ambientSound: "room_tone", ambientVolume: 0.12, musicSound: nil, ducking: DuckingSettings(ambientReductionDB: -10),
        sfx: AutoSFXSettings(isEnabled: true, overlaySound: "click", emphasisSound: "pencil", titleSound: "soft_pop", volume: 0.18),
        overlayFrame: OverlayFrameStyle(cornerRadius: 0.05, shadow: 0.5, scale: 0.84),
        slots: slots(hook: "Obietnica w jednym zdaniu, mów prosto do kamery.",
                     idea: "Jedna metoda, trzy krótkie kroki. Pauzy wytniemy.",
                     insert: "Zrzut ekranu narzędzia albo notatki.",
                     close: "Co widz ma zrobić dziś wieczorem?",
                     automation: ["Punch-in 109% i zakreślone słowo", "Czyste cięcia, pauzy > 0,32 s znikają",
                                  "Ramka z cieniem + dźwięk kliknięcia", "Powrót do szerokiego kadru, cichy room tone"]))

    static let essay = EditingRecipePreset(
        id: "essay", name: "Esej i Refleksja",
        summary: "Naturalny oddech, przenikanie światła, spokojne szeryfy i numery rozdziałów.", isBuiltIn: true,
        look: LookPreset.essayWarm.parameters,
        captionStyle: CaptionStyle(fontID: "EB Garamond", accentFontID: "Inter", weight: 500, animation: .fadeLift,
                                   size: 0.062, tracking: 0, textColor: .cream, accentColor: .amber, maxWordsPerCue: 8),
        titleStyle: CaptionStyle(fontID: "Libre Baskerville", accentFontID: "EB Garamond", weight: 400,
                                 animation: .trackingCollapse, size: 0.070, tracking: 0.02, verticalPosition: 0.45, textColor: .cream),
        motion: MotionSettings(zoomMode: .breathing, zoomAmount: 1.02, spring: .velvetSettle,
                               defaultTransition: ClipTransition(kind: .filmDissolve, duration: 0.6)),
        pauses: PauseSettings(threshold: 0.60, padding: 0.120),
        ambientSound: "room_tone", ambientVolume: 0.16, musicSound: "soft_piano", musicVolume: 0.22,
        ducking: DuckingSettings(), sfx: AutoSFXSettings(),
        overlayFrame: OverlayFrameStyle(cornerRadius: 0.03, shadow: 0.35, scale: 0.80),
        slots: slots(hook: "Pytanie, które nie daje Ci spokoju.", idea: "Rozwiń jedną myśl, zostaw ciszę między zdaniami.",
                     insert: "Kadr z książki, cytat albo zdjęcie.", close: "Wniosek bez morału, ostatnie zdanie wybrzmiewa.",
                     opening: 4, body: 20, middle: 6, end: 7,
                     automation: ["Miękkie pojawienie napisu", "Pauzy do 0,60 s zostają", "Film Dissolve 0,6 s", "Pianino wraca, gdy milkniesz"]))

    static let cinematicEssay = EditingRecipePreset(
        id: "cinematicEssay", name: "Filmowy Esej",
        summary: "Złote światło, bloom, organiczne ziarno, oddychający kadr i dźwięki natury.", isBuiltIn: true,
        look: LookPreset.goldenCottage.parameters,
        captionStyle: CaptionStyle(fontID: "Cormorant Garamond", accentFontID: "DM Sans", weight: 500, italic: true,
                                   animation: .baselineReveal, size: 0.070, tracking: 0.005, textColor: .cream,
                                   accentColor: .amber, maxWordsPerCue: 8),
        titleStyle: CaptionStyle(fontID: "Cormorant Garamond", accentFontID: "DM Sans", weight: 400, italic: true,
                                 animation: .trackingCollapse, size: 0.110, tracking: 0.03, verticalPosition: 0.45, textColor: .cream),
        motion: MotionSettings(zoomMode: .breathing, zoomAmount: 1.03, spring: .slowBreath,
                               defaultTransition: ClipTransition(kind: .filmDissolve, duration: 0.8)),
        pauses: PauseSettings(threshold: 0.75, padding: 0.180),
        ambientSound: "soft_rain", ambientVolume: 0.38, musicSound: nil,
        ducking: DuckingSettings(attackMs: 180, releaseMs: 900, ambientReductionDB: -6), sfx: AutoSFXSettings(),
        overlayFrame: OverlayFrameStyle(cornerRadius: 0.02, shadow: 0.30, scale: 0.86), overlayLayout: .fullscreen,
        slots: slots(hook: "Obraz bez słów: okno, dłonie, światło.", idea: "Spokojna narracja na tle codziennej czynności.",
                     insert: "Zbliżenie natury albo detalu, najlepiej wideo.", close: "Szeroki plan, który zostaje w pamięci.",
                     opening: 3, body: 18, middle: 8, end: 6,
                     automation: ["Napis wysuwa się z linii bazowej", "Oddychanie kadru 100→103%", "Miękkie przenikanie na pełny ekran", "Deszcz podnosi się w ciszy"]))

    static let deskCraft = EditingRecipePreset(
        id: "deskCraft", name: "Biurko i Rzemiosło",
        summary: "Chłodniejsze cienie, ciepłe światła, precyzyjne cięcia i etykiety mono.", isBuiltIn: true,
        look: LookPreset.analogDesk.parameters,
        captionStyle: CaptionStyle(fontID: "Plus Jakarta Sans", accentFontID: "JetBrains Mono", weight: 600,
                                   animation: .activeWordUnderline, size: 0.052, accentColor: .amber),
        titleStyle: CaptionStyle(fontID: "JetBrains Mono", accentFontID: "Plus Jakarta Sans", weight: 500,
                                 animation: .typewriterSoft, size: 0.036, tracking: 0.04, verticalPosition: 0.20, textColor: .cream),
        motion: MotionSettings(zoomMode: .punchIn, zoomAmount: 1.05, punchEvery: 3, spring: .microSnap),
        pauses: PauseSettings(threshold: 0.42, padding: 0.070),
        ambientSound: "tape_hiss", ambientVolume: 0.14, musicSound: nil, ducking: DuckingSettings(),
        sfx: AutoSFXSettings(isEnabled: true, overlaySound: "paper_rustle", emphasisSound: nil, titleSound: "keyboard", volume: 0.24),
        overlayFrame: OverlayFrameStyle(cornerRadius: 0.03, shadow: 0.4, hasBorder: true, scale: 0.80),
        slots: slots(hook: "Gotowy przedmiot albo biurko z góry.", idea: "Proces krok po kroku, dłonie w kadrze.",
                     insert: "Specyfikacja, szkic lub detal narzędzia.", close: "Efekt końcowy i jedno zdanie, czego się nauczyłeś(-aś).",
                     automation: ["Etykieta mono pisana litera po literze", "Twarde cięcia co do klatki", "Ramka 1 px + szelest papieru", "Cisza i szum taśmy"]))

    static let igMinimal = EditingRecipePreset(
        id: "igMinimal", name: "IG Minimal (Gotowa Rolka)",
        summary: "Cztery sloty, strefy bezpieczne Reels i czytelne polskie napisy słowo po słowie.", isBuiltIn: true,
        look: LookPreset.warmMinimal.parameters,
        captionStyle: CaptionStyle(fontID: "Inter", accentFontID: "Instrument Serif", weight: 650, animation: .popWord,
                                   size: 0.060, verticalPosition: 0.66, accentColor: .sage, maxWordsPerCue: 5),
        titleStyle: CaptionStyle(fontID: "Inter", accentFontID: "Instrument Serif", weight: 700, animation: .fadeLift,
                                 size: 0.080, verticalPosition: 0.30),
        motion: MotionSettings(zoomMode: .punchIn, zoomAmount: 1.06, punchEvery: 2, spring: .velvetSettle,
                               defaultTransition: ClipTransition(kind: .lumaFade, duration: 0.35)),
        pauses: .dynamic,
        ambientSound: "room_tone", ambientVolume: 0.12, musicSound: nil, ducking: DuckingSettings(),
        sfx: AutoSFXSettings(isEnabled: true, overlaySound: "soft_pop", volume: 0.16),
        overlayFrame: OverlayFrameStyle(cornerRadius: 0.06, shadow: 0.45, scale: 0.84),
        slots: slots(hook: "Pierwsze zdanie bez wstępu. Twarz blisko obiektywu.", idea: "Teza i jeden argument.",
                     insert: "Zrzut ekranu, zdjęcie albo krótki filmik.", close: "Puenta w jednym zdaniu.",
                     opening: 3, body: 12, middle: 5, end: 5,
                     automation: ["Lekkie wyjście z cienia", "Aktywne słowo podświetlone", "Miękka ramka na sprężynie", "Delikatny zoom na puentę"]))

    /// Large words with a contour, a cut or a step closer in every sentence
    static let fastReel = EditingRecipePreset(
        id: "fastReel", name: "Szybka rolka",
        summary: "Duże słowa z konturem, krótkie pauzy, zbliżenie w co drugim ujęciu.", isBuiltIn: true,
        look: LookPreset.cleanWarm.parameters,
        captionStyle: CaptionStyle(fontID: "Plus Jakarta Sans", accentFontID: "Plus Jakarta Sans", weight: 800, animation: .popWord,
                                   size: 0.078, verticalPosition: 0.68, accentColor: .butter, maxWordsPerCue: 3, outline: 0.05),
        titleStyle: CaptionStyle(fontID: "Plus Jakarta Sans", accentFontID: "Plus Jakarta Sans", weight: 800, animation: .popWord,
                                 size: 0.088, verticalPosition: 0.28, accentColor: .butter, outline: 0.04),
        motion: MotionSettings(zoomMode: .punchIn, zoomAmount: 1.12, punchEvery: 2, spring: .microSnap),
        pauses: PauseSettings(threshold: 0.22, padding: 0.045),
        ambientSound: nil, ambientVolume: 0.12, musicSound: nil, ducking: DuckingSettings(),
        sfx: AutoSFXSettings(isEnabled: true, overlaySound: "bubble_pop", titleSound: "fast_whoosh", volume: 0.2),
        overlayFrame: OverlayFrameStyle(cornerRadius: 0.05, shadow: 0.45, scale: 0.88),
        slots: slots(hook: "Najmocniejsze zdanie od razu, bez powitania.", idea: "Jedna myśl, krótkie zdania.",
                     insert: "Coś, co zmienia obraz: ekran, zdjęcie, detal.", close: "Puenta albo pytanie do widza.",
                     opening: 2, body: 10, middle: 3, end: 3,
                     automation: ["Słowa wyskakują w rytmie mowy", "Pauzy powyżej 0,22 s znikają", "Wstawka z krótkim dźwiękiem", "Powrót do szerszego kadru"]))

    /// One or two capital words at a time
    static let bigWord = EditingRecipePreset(
        id: "bigWord", name: "Wielkie słowo",
        summary: "Jedno lub dwa słowa na ekranie, wersaliki, tytuł na etykiecie, mocne cięcia.", isBuiltIn: true,
        look: LookPreset.warmMinimal.parameters,
        captionStyle: CaptionStyle(fontID: "Inter", accentFontID: "Inter", weight: 850, animation: .popWord,
                                   size: 0.098, verticalPosition: 0.60, textColor: .white, accentColor: .amber, maxWordsPerCue: 2, outline: 0.045, isUppercase: true),
        titleStyle: CaptionStyle(fontID: "Inter", accentFontID: "Inter", weight: 850, animation: .popWord,
                                 size: 0.085, verticalPosition: 0.26, textColor: RGBAColor(hex: 0x151515), accentColor: RGBAColor(hex: 0x151515), shadowOpacity: 0, boxColor: .butter),
        motion: MotionSettings(zoomMode: .punchIn, zoomAmount: 1.16, punchEvery: 3, spring: .editorialCrisp,
                               defaultTransition: ClipTransition(kind: .whipPan, duration: 0.25)),
        pauses: PauseSettings(threshold: 0.26, padding: 0.05),
        ambientSound: nil, ambientVolume: 0.12, musicSound: nil, ducking: DuckingSettings(),
        sfx: AutoSFXSettings(isEnabled: true, overlaySound: "swipe", titleSound: "soft_hit", transitionSound: "fast_whoosh", volume: 0.2),
        overlayFrame: OverlayFrameStyle(cornerRadius: 0.02, shadow: 0.3, scale: 0.9),
        slots: slots(hook: "Trzy słowa, które zatrzymają palec.", idea: "Mów energicznie, po jednym zdaniu na ujęcie.",
                     insert: "Duże zdjęcie albo zbliżenie.", close: "Jedno zdanie do zapamiętania.",
                     opening: 2, body: 9, middle: 3, end: 3,
                     automation: ["Jedno lub dwa słowa naraz", "Kadr przybliża się co trzecie ujęcie", "Szybkie przejście z dźwiękiem", "Napis na żółtej etykiecie"]))

    static let nostalgia35 = EditingRecipePreset(
        id: "nostalgia35", name: "35mm Nostalgia",
        summary: "Ciepła halacja, wyraźne ziarno półtonów i rozbłyski filmu.", isBuiltIn: true,
        look: LookPreset.nostalgia35.parameters,
        captionStyle: CaptionStyle(fontID: "Fraunces", accentFontID: "Instrument Serif", weight: 500, animation: .editorialItalicSwap,
                                   emphasis: .keywords, size: 0.062, textColor: .cream, accentColor: .amber, maxWordsPerCue: 7),
        titleStyle: CaptionStyle(fontID: "Instrument Serif", accentFontID: "Fraunces", weight: 400, animation: .fadeLift,
                                 size: 0.120, verticalPosition: 0.45, textColor: .cream),
        motion: MotionSettings(zoomMode: .breathing, zoomAmount: 1.025, spring: .velvetSettle,
                               defaultTransition: ClipTransition(kind: .softFilmFlash, duration: 0.5)),
        pauses: .natural,
        ambientSound: "vinyl", ambientVolume: 0.26, musicSound: "soft_piano", musicVolume: 0.2, ducking: DuckingSettings(),
        sfx: AutoSFXSettings(isEnabled: true, overlaySound: "shutter", volume: 0.22),
        overlayFrame: OverlayFrameStyle(cornerRadius: 0.012, shadow: 0.4, hasBorder: true, scale: 0.78),
        slots: slots(hook: "Najcieplejszy kadr dnia.", idea: "Wspomnienie opowiedziane w czasie teraźniejszym.",
                     insert: "Stare zdjęcie lub odbitka.", close: "Ostatni kadr rolki filmu.", body: 15,
                     automation: ["Film Flash na wejściu", "Wyraz wyróżniony kursywą", "Odbitka z cienką ramką + migawka", "Rozbłysk i winyl"]))

    static let noirDocumentary = EditingRecipePreset(
        id: "noirDocumentary", name: "Noir / Dokument Europejski",
        summary: "Czerń i biel, głęboka krzywa S, oszczędne napisy, zero przejść.", isBuiltIn: true,
        look: LookPreset.noir.parameters,
        captionStyle: CaptionStyle(fontID: "Noto Serif", accentFontID: "EB Garamond", weight: 400, animation: .fadeLift,
                                   size: 0.042, tracking: 0, verticalPosition: 0.93, shadowOpacity: 0.5, maxWordsPerCue: 9),
        titleStyle: CaptionStyle(fontID: "Noto Serif", accentFontID: "EB Garamond", weight: 400, animation: .behindSpeakerChapter,
                                 size: 0.180, verticalPosition: 0.32),
        motion: MotionSettings(zoomMode: .none, zoomAmount: 1.02, spring: .slowBreath),
        pauses: .natural,
        ambientSound: "room_drone", ambientVolume: 0.24, musicSound: nil, ducking: DuckingSettings(ambientReductionDB: -6),
        sfx: AutoSFXSettings(), overlayFrame: OverlayFrameStyle(cornerRadius: 0, shadow: 0.2, scale: 0.9), overlayLayout: .fullscreen,
        slots: slots(hook: "Twarz w bocznym świetle, cisza przed zdaniem.", idea: "Fakty, bez ozdobników.",
                     insert: "Dokument, zdjęcie archiwalne, pusta ulica.", close: "Pytanie bez odpowiedzi.",
                     opening: 4, body: 18, middle: 6, end: 6,
                     automation: ["Tytuł za sylwetką", "Napisy nisko, jak w kinie", "Pełny kadr bez ramki", "Dron zostaje sam"]))

    static let morningVlog = EditingRecipePreset(
        id: "morningVlog", name: "Poranny Vlog",
        summary: "Jasne tony, cięcia w rytmie muzyki, częste wstawki i PiP.", isBuiltIn: true,
        look: LookPreset.morning.parameters,
        captionStyle: CaptionStyle(fontID: "DM Sans", accentFontID: "Caveat", weight: 650, animation: .handDrawnUnderline,
                                   emphasis: .keywords, size: 0.056, accentColor: .butter, maxWordsPerCue: 5),
        titleStyle: CaptionStyle(fontID: "Space Grotesk", accentFontID: "Caveat", weight: 600, animation: .fadeLift,
                                 size: 0.085, verticalPosition: 0.28),
        motion: MotionSettings(zoomMode: .punchIn, zoomAmount: 1.05, punchEvery: 2, spring: .microSnap,
                               defaultTransition: ClipTransition(kind: .gentleZoom, duration: 0.4)),
        pauses: PauseSettings(threshold: 0.40, padding: 0.070),
        ambientSound: "forest", ambientVolume: 0.18, musicSound: "soft_piano", musicVolume: 0.34, ducking: DuckingSettings(musicReductionDB: -10),
        sfx: AutoSFXSettings(isEnabled: true, overlaySound: "soft_pop", transitionSound: "soft_whoosh", volume: 0.18),
        overlayFrame: OverlayFrameStyle(cornerRadius: 0.12, shadow: 0.35, scale: 0.8), overlayLayout: .pipTopTrailing,
        syncsCutsToBeat: true,
        slots: slots(hook: "Pierwszy łyk kawy, otwarte okno.", idea: "Trzy małe momenty poranka.",
                     insert: "Zdjęcia lub krótkie ujęcia w PiP.", close: "Uśmiech i plan na dzień.", body: 10,
                     automation: ["Jasny start z miękkim zoomem", "Cięcia dopasowane do rytmu", "Zaokrąglone PiP", "Odręczne podkreślenie"]))

    static let nightDiary = EditingRecipePreset(
        id: "nightDiary", name: "Nocny Pamiętnik",
        summary: "Ciemne wnętrze, światło lampy, ciche kremowe napisy i przestrzenny ambient.", isBuiltIn: true,
        look: LookPreset.nightLamp.parameters,
        captionStyle: CaptionStyle(fontID: "EB Garamond", accentFontID: "Cormorant Garamond", weight: 400, italic: true,
                                   animation: .fadeLift, size: 0.052, tracking: 0.01, textColor: .cream, accentColor: .amber,
                                   shadowOpacity: 0.45, maxWordsPerCue: 7),
        titleStyle: CaptionStyle(fontID: "IBM Plex Mono", accentFontID: "EB Garamond", weight: 500, animation: .typewriterSoft,
                                 size: 0.034, tracking: 0.06, verticalPosition: 0.22, textColor: .cream),
        motion: MotionSettings(zoomMode: .breathing, zoomAmount: 1.02, spring: .slowBreath,
                               defaultTransition: ClipTransition(kind: .lumaFade, duration: 0.9)),
        pauses: PauseSettings(threshold: 0.90, padding: 0.220),
        ambientSound: "night_crickets", ambientVolume: 0.32, musicSound: nil,
        ducking: DuckingSettings(attackMs: 200, releaseMs: 1000, ambientReductionDB: -6), sfx: AutoSFXSettings(),
        overlayFrame: OverlayFrameStyle(cornerRadius: 0.03, shadow: 0.5, scale: 0.76),
        slots: slots(hook: "Lampka, data, jedno zdanie szeptem.", idea: "Co dziś było ważne?",
                     insert: "Strona z notesu albo widok z okna.", close: "Zgaś światło.",
                     opening: 4, body: 18, middle: 7, end: 6,
                     automation: ["Datownik mono", "Długi oddech między zdaniami", "Luma Fade z cienia 0,9 s", "Świerszcze zostają po obrazie"]))
}
