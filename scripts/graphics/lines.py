"""The quiet set: 49 subjects of a spoken essay in one line, in the language of the thin arrows (fine_marks).

One stroke of 15 on a canvas of 800, round ends, no fill. Cream carries the drawing, the accent only the one thing it is about."""
import re
from math import cos, pi, radians, sin

from .kit import path, svg

WIDTH = 15
CREAM, HONEY, INK, OCHRE = "#F5EBD9", "#E8C15A", "#1B1C1F", "#9A6A14"  # for a dark film and for a bright one
DRAW = {"entrance": "drawRight", "loop": "none", "exit": "fade", "length": .8, "strength": 1}
SUBJECTS = []


def subject(id, name, category, tags, entrance="drawRight"):
    """The function gives two paths: main line and accent."""
    def add(function):
        SUBJECTS.append((id, name, category, tags, entrance, function))
        return function
    return add


def ring(x, y, r): return f"M{x - r} {y}A{r} {r} 0 1 1 {x + r} {y}A{r} {r} 0 1 1 {x - r} {y}Z"
def dot(x, y): return ring(x, y, 3) + f"M{x} {y}h.1"


def turned(d, angle):
    """The same path of M, L and A with numbers in pairs, turned around the middle of the canvas"""
    c, n = cos(radians(angle)), sin(radians(angle))
    def move(m): x, y = float(m[1]) - 400, float(m[2]) - 400; return f"{400 + x * c - y * n:.1f} {400 + x * n + y * c:.1f}"
    return "".join((part[0] + (re.sub(r"(\S+ \S+ \S+ \S+ \S+) (\S+) (\S+)", lambda m: m[1] + " " + move(re.match(r"(.*) (.*)", f"{m[2]} {m[3]}")), part[1:]) if part[0] == "A" else re.sub(r"(\S+) (\S+)", move, part[1:])))
                   if part != "Z" else part for part in re.findall(r"[MLAZ][^MLAZ]*", d))


def picture(function, dark=False):
    main, accent = function()
    first, second = (INK, OCHRE) if dark else (CREAM, HONEY)
    return svg(800, 800, path(main, None, first, WIDTH) + path(accent, None, second, WIDTH))


def register(graphic):
    """Adds the set to the catalogue of a pack."""
    for id, name, category, tags, entrance, function in SUBJECTS:
        # On a phone the drawing stands above the middle, in a wide film beside the speaker.
        forms = [{"ratio": 9 / 16, "scale": .46, "x": 0.0, "y": -.12}, {"ratio": 16 / 9, "isDark": True, "draw": lambda t, f=function: picture(f, True), "suffix": "dark"},
                 {"ratio": 9 / 16, "isDark": True, "scale": .46, "x": 0.0, "y": -.12, "draw": lambda t, f=function: picture(f, True), "suffix": "dark"}]
        graphic(id, name, category, animation={**DRAW, "entrance": entrance}, look="spokojne linie", tags=f"{tags} linia cienkie spokojne esej", scale=.24, x=.28, y=0.0, forms=forms)(lambda t, f=function: picture(f))


# MARK: Thinking

@subject("line_idea", "Pomysł", "objects", "pomysł żarówka idea olśnienie rozwiązanie", "drawUp")
def idea():
    return ("M318 556C318 470 206 436 206 304A194 194 0 0 1 594 304C594 436 482 470 482 556ZM330 628H470M368 700H432",
            "M400 556V398M322 312C322 366 356 398 400 398C444 398 478 366 478 312")


@subject("line_question", "Pytanie", "objects", "pytanie znak zapytania wątpliwość dlaczego", "drawAround")
def question(): return "M480 658A272 272 0 1 1 562 619", "M312 330C312 270 350 236 402 236C456 236 492 272 492 320C492 392 402 388 402 470" + ring(402, 556, 7) + dot(402, 556)


@subject("line_brain", "Umysł", "people", "mózg umysł myślenie rozum pamięć psychologia", "drawUp")
def brain():
    half = "M400 190C384 130 296 116 262 172C202 170 164 226 184 284C124 316 116 400 164 442C146 508 192 566 254 564C274 632 372 648 400 582"
    folds = "M262 172C262 208 286 232 318 234M184 284C222 278 258 298 266 334M164 442C196 456 232 446 250 418M254 564C250 522 276 494 314 496"
    turned = "M400 190C416 130 504 116 538 172C598 170 636 226 616 284C676 316 684 400 636 442C654 508 608 566 546 564C526 632 428 648 400 582"
    other = "M538 172C538 208 514 232 482 234M616 284C578 278 542 298 534 334M636 442C604 456 568 446 550 418M546 564C550 522 524 494 486 496"
    return half + folds + turned + other, "M400 190V582"


@subject("line_book", "Książka", "paper", "książka czytanie nauka lektura wiedza")
def book(): return ("M400 236C334 176 226 160 104 186V606C226 580 334 596 400 656C466 596 574 580 696 606V186C574 160 466 176 400 236V656",
                    "M478 306C520 286 568 278 620 280M478 398C520 378 568 370 620 372M478 490C506 476 536 468 566 465")


# MARK: Time

@subject("line_time", "Upływ czasu", "time", "klepsydra czas mija przemijanie cierpliwość", "drawUp")
def time(): return ("M216 116H584M216 684H584M264 116V196C264 312 372 330 372 400C372 470 264 488 264 604V684M536 116V196C536 312 428 330 428 400C428 470 536 488 536 604V684",
                    "M326 236H474M400 420V520M326 624C338 572 366 548 400 548C434 548 462 572 474 624Z")


@subject("line_clock", "Godzina", "time", "zegar godzina pora czas punktualność", "drawAround")
def clock(): return "M524 158A272 272 0 1 1 400 128M400 400L512 466M400 606V624M176 400H194M606 400H624", "M400 400V214"


@subject("line_calendar", "Dzień w kalendarzu", "time", "kalendarz data termin plan dzień")
def calendar():
    days = "".join(dot(x, y) for y in (408, 494, 580) for x in (238, 346, 454, 562) if (x, y) != (454, 494))
    return "M190 188H610Q658 188 658 236V612Q658 660 610 660H190Q142 660 142 612V236Q142 188 190 188ZM142 318H658M270 134V236M530 134V236" + days, ring(454, 494, 44)


# MARK: People

@subject("line_person", "Człowiek", "people", "osoba człowiek postać ktoś sylwetka", "drawUp")
def person(): return "M508 258A108 108 0 1 1 400 150A108 108 0 0 1 508 258M144 668C144 520 262 450 400 450C538 450 656 520 656 668", "M328 458L400 548L472 458"


@subject("line_two_people", "Dwoje ludzi", "people", "dwie osoby para relacja razem przyjaźń ludzie")
def two_people(): return ("M386 292A92 92 0 1 1 294 200A92 92 0 0 1 386 292M88 640C88 516 180 456 294 456C408 456 500 516 500 640",
                          "M470 214A92 92 0 1 1 478 374M514 456C628 452 712 516 712 640")


@subject("line_talk", "Wymiana zdań", "people", "rozmowa dialog dymki dyskusja porozumienie")
def talk(): return ("M168 140H468Q528 140 528 200V332Q528 392 468 392H290L186 482V392H168Q108 392 108 332V200Q108 140 168 140Z",
                    "M604 292H632Q692 292 692 352V484Q692 544 632 544H614V634L510 544H384Q324 544 324 484V472")


@subject("line_answer", "Pytanie z odpowiedzią", "people", "pytanie odpowiedź wyjaśnienie rozmowa wywiad dymki")
def answer(): return ("M148 96H396Q444 96 444 144V310Q444 358 396 358H262L176 432V358H148Q100 358 100 310V144Q100 96 148 96ZM404 442H652Q700 442 700 490V612Q700 660 652 660H624V730L542 660H404Q356 660 356 612V490Q356 442 404 442Z",
                      "M230 190C230 160 250 146 274 146C300 146 318 164 318 188C318 220 274 222 274 260" + ring(274, 306, 5) + dot(274, 306) + "M436 522H620M436 582H552")


@subject("line_thought", "Myśl w dymku", "people", "myśl myślenie dymek chmurka zastanowienie marzenie", "drawUp")
def thought(): return "M262 498A104 104 0 0 1 176 322A108 108 0 0 1 300 176A126 126 0 0 1 526 168A110 110 0 0 1 640 312A98 98 0 0 1 574 492A112 112 0 0 1 418 520A100 100 0 0 1 262 498Z", ring(268, 612, 32) + ring(184, 696, 16)


@subject("line_eye", "Spojrzenie", "people", "oko patrzenie wzrok uwaga obserwacja")
def eye(): return "M88 400C172 276 280 214 400 214C520 214 628 276 712 400C628 524 520 586 400 586C280 586 172 524 88 400Z" + ring(400, 400, 112), "M400 348A52 52 0 1 0 452 400"


@subject("line_ear", "Słuchanie", "people", "ucho słuchanie słuch uwaga cisza", "drawLeft")
def ear(): return ("M330 330C326 208 402 128 506 128C612 128 684 208 684 314C684 442 566 470 552 572C542 648 480 690 420 668C378 652 356 616 358 574M424 336C420 266 456 222 508 222C562 222 594 264 590 318C584 392 508 396 498 462C494 492 470 508 442 500",
                   "M226 266C194 354 194 446 226 534M132 212C82 336 82 464 132 588")


@subject("line_heart", "Uczucie", "people", "serce miłość uczucie dobroć troska", "drawAround")
def heart(): return "M400 672C232 552 112 444 112 312C112 212 186 144 272 144C330 144 376 176 400 228C424 176 470 144 528 144C614 144 688 212 688 312C688 444 568 552 400 672Z", "M196 318C196 266 228 232 276 226"


@subject("line_hand", "Otwarta dłoń", "people", "dłoń ręka pomoc gest otwartość", "drawUp")
def hand(): return ("M282 520V236A42 42 0 0 1 366 236V404M366 236V168A42 42 0 0 1 450 168V404M450 200A42 42 0 0 1 534 200V404M534 288A42 42 0 0 1 618 288V486C618 610 546 690 440 690C356 690 306 658 264 598L160 450A41 41 0 0 1 228 404L282 474",
                    "M366 540C410 500 476 494 534 520")


# MARK: Way and change

@subject("line_path", "Kręta droga", "travel", "droga ścieżka podróż kierunek życie", "drawUp")
def way():
    """The farther, the narrower: both edges follow one winding middle up to the horizon."""
    def edge(side):
        points = []
        for i in range(41):
            near = 1 - i / 40
            points.append((400 - 124 * near ** .8 * sin(2 * pi * .95 * (1 - near) + .1) + side * (12 + 132 * near ** 1.5), 384 + 292 * near ** 1.35))
        return "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in points)
    return "M92 384H330M470 384H708" + edge(-1) + edge(1), "M292 300A108 108 0 0 1 508 300M400 104V130M242 168L261 187M558 168L539 187"


@subject("line_stairs", "Kolejne stopnie", "travel", "schody stopnie krok rozwój wysiłek postęp")
def stairs(): return "M96 676H216V572H336V468H456V364H576V260H704", "M632 260V104L724 140L632 176"


@subject("line_growth", "Coraz więcej", "objects", "wzrost rozwój rośnie wykres postęp")
def growth(): return "M132 132V668H684", "M220 568C340 552 392 474 436 404C480 334 540 240 662 214M566 166L664 213L604 304"


@subject("line_fall", "Coraz mniej", "objects", "spadek maleje kryzys strata wykres")
def fall(): return "M132 132V668H684", "M220 206C340 222 392 296 436 366C480 436 540 530 662 556M604 466L664 557L566 604"


@subject("line_balance", "Równowaga", "objects", "waga równowaga sprawiedliwość wybór decyzja", "drawUp")
def balance(): return ("M400 172V668M286 668H514M208 232L112 456M208 232L304 456M96 456H320A112 84 0 0 1 96 456M592 232L496 456M592 232L688 456M480 456H704A112 84 0 0 1 480 456", "M160 232H640")


@subject("line_cycle", "Cykl", "objects", "cykl obieg powtarzanie nawyk pętla", "drawAround")
def cycle(): return "M452 155A250 250 0 0 1 638 477M623 386L638 477L718 433M162 477A250 250 0 0 1 348 155M277 213L348 155L269 108", "M586 567A250 250 0 0 1 214 567M300 600L214 567L213 659"


@subject("line_puzzle", "Dopasowanie", "objects", "puzzle układanka część całość rozwiązanie")
def puzzle():
    """Two pieces just before they meet"""
    def side(x): return f"V414C{x} 432 {x + 14} 431 {x + 26} 423A46 46 0 1 1 {x + 26} 471C{x + 14} 463 {x} 462 {x} 480"
    return (f"M84 326H168C188 326 186 312 178 300A46 46 0 1 1 226 300C218 312 216 326 236 326H320{side(320)}V568H84Z",
            f"M716 326H480{side(480)}V568H564C584 568 582 582 574 594A46 46 0 1 0 622 594C614 582 612 568 632 568H716Z")


@subject("line_key", "Klucz", "objects", "klucz rozwiązanie dostęp tajemnica odpowiedź")
def key(): return "M388 388L690 690M556 556L632 480M640 640L716 564" + ring(276, 276, 158), ring(232, 232, 38)


@subject("line_home", "Dom", "objects", "dom mieszkanie rodzina schronienie", "drawUp")
def home(): return "M92 392L400 124L708 392M176 320V672H624V320M544 249V152H604V302", "M326 672V520A74 74 0 0 1 474 520V672"


# MARK: Work and tools

@subject("line_microphone", "Głos do mikrofonu", "music", "mikrofon podcast nagranie głos rozmowa", "drawUp")
def microphone(): return "M306 204A94 94 0 0 1 494 204V346A94 94 0 0 1 306 346ZM214 330V346A186 186 0 0 0 586 346V330M400 532V680M286 680H514", "M362 214H438M362 276H438M362 338H438"


@subject("line_camera", "Kadr z aparatu", "objects", "aparat zdjęcie fotografia kamera kadr")
def camera(): return "M152 258H258L304 184H496L542 258H648Q692 258 692 302V592Q692 636 648 636H152Q108 636 108 592V302Q108 258 152 258Z" + ring(400, 440, 124), "M400 380A60 60 0 0 0 340 440M588 344H612"


@subject("line_phone", "Telefon", "screens", "telefon smartfon ekran wiadomość aplikacja", "drawUp")
def phone(): return "M286 104H514Q562 104 562 152V648Q562 696 514 696H286Q238 696 238 648V152Q238 104 286 104ZM368 176H432", "M314 334H486M314 404H486M314 474H408"


@subject("line_laptop", "Praca na laptopie", "screens", "laptop komputer praca ekran internet")
def laptop(): return "M200 180H600Q636 180 636 216V548H164V216Q164 180 200 180ZM80 548H720Q704 624 652 624H148Q96 624 80 548Z", "M256 288H436M256 360H544M256 432H372"


@subject("line_money", "Pieniądze", "objects", "pieniądze banknot koszt cena oszczędzanie finanse")
def money(): return "M132 224H668Q700 224 700 256V544Q700 576 668 576H132Q100 576 100 544V256Q100 224 132 224ZM196 400H212M588 400H604", ring(400, 400, 92)


@subject("line_target", "Prosto w cel", "objects", "cel tarcza strzała skupienie skuteczność", "drawAround")
def target(): return "M480 156A264 264 0 1 0 624 300M436 262A156 156 0 1 0 526 352", "M380 420L618 182M618 182L624 102L684 48L696 104L752 116L698 176Z"


@subject("line_search", "Szukanie", "objects", "lupa szukanie badanie szczegół analiza")
def search(): return ring(344, 344, 224) + "M506 506L692 692", "M224 344A120 120 0 0 1 344 224"


@subject("line_pen", "Pisanie", "paper", "ołówek pisanie notatka szkic nauka")
def pen(): return turned("M350 92L450 92L450 536L400 640L350 536ZM350 176L450 176M350 536L450 536", 42), "M150 676H580"


@subject("line_document", "Dokument", "paper", "dokument plik umowa tekst strona", "drawUp")
def document(): return "M232 104H476L608 236V656Q608 696 568 696H232Q192 696 192 656V144Q192 104 232 104ZM476 104V236H608", "M280 352H520M280 440H520M280 528H424"


@subject("line_letter", "Wiadomość", "paper", "list wiadomość koperta e-mail kontakt")
def letter(): return "M136 188H664Q700 188 700 224V576Q700 612 664 612H136Q100 612 100 576V224Q100 188 136 188Z", "M118 210L400 432L682 210"


@subject("line_link", "Powiązanie", "objects", "link łańcuch połączenie związek odnośnik")
def link(): return turned("M352 500L196 500A100 100 0 0 1 196 300L352 300M448 300L604 300A100 100 0 0 1 604 500L448 500", -40), turned("M282 400L518 400", -40)


@subject("line_tool", "Narzędzie", "objects", "klucz narzędzie naprawa warsztat ustawienia")
def tool():
    return turned("M346 96L346 206L400 240L454 206L454 96A124 124 0 0 1 450 326L450 640A50 50 0 0 1 350 640L350 326A124 124 0 0 1 346 96Z", 42), turned("M400 612L400 636", 42)


@subject("line_lock", "Prywatność", "objects", "kłódka bezpieczeństwo hasło prywatność zamek", "drawUp")
def lock(): return "M216 352H584Q620 352 620 388V648Q620 684 584 684H216Q180 684 180 648V388Q180 352 216 352ZM264 352V244A136 136 0 0 1 536 244V352", ring(400, 484, 36) + "M400 520V588"


@subject("line_play", "Odtwarzanie", "screens", "film odtwarzanie start wideo nagranie", "drawAround")
def play(): return "M562 619A272 272 0 1 1 640 526", "M338 276L534 400L338 524Z"


@subject("line_warning", "Ostrożnie", "objects", "uwaga ostrzeżenie ryzyko błąd ważne", "drawUp")
def warning(): return "M358 160Q400 90 442 160L696 604Q728 676 652 676H148Q72 676 104 604Z", "M400 304V464" + ring(400, 562, 7) + dot(400, 562)


# MARK: Sound, rest and nature

@subject("line_headphones", "Słuchawki na uszy", "music", "słuchawki muzyka dźwięk słuchanie skupienie", "drawUp")
def headphones(): return ("M140 490V396A260 260 0 0 1 660 396V490M140 470H200Q236 470 236 506V640Q236 676 200 676H176Q140 676 140 640ZM660 470H600Q564 470 564 506V640Q564 676 600 676H624Q660 676 660 640Z",
                          "M330 536V608M400 488V656M470 536V608")


@subject("line_music", "Melodia", "music", "muzyka nuta melodia piosenka dźwięk")
def music(): return "M312 596V184L644 116V528M312 596A80 62 0 1 1 152 596A80 62 0 1 1 312 596M644 528A80 62 0 1 1 484 528A80 62 0 1 1 644 528", "M312 284L644 216"


@subject("line_coffee", "Przerwa na kawę", "objects", "kawa herbata przerwa odpoczynek poranek", "drawUp")
def coffee(): return "M156 312H556V506A142 142 0 0 1 414 648H298A142 142 0 0 1 156 506ZM556 360H600A82 82 0 0 1 600 524H554M120 716H592", "M292 224C264 184 320 152 292 104M420 224C392 184 448 152 420 104"


@subject("line_lamp", "Światło lampy", "objects", "lampa światło wieczór oświetlenie", "drawUp")
def lamp(): return "M400 88V220M400 220C284 220 204 306 188 440H612C596 306 516 220 400 220M330 440A70 70 0 0 0 470 440", "M400 584V676M268 556L222 636M532 556L578 636"


@subject("line_tree", "Drzewo", "nature", "drzewo natura las spokój korzenie", "drawUp")
def tree(): return "M310 536C206 552 132 480 154 392C106 306 164 208 262 212C296 112 440 84 508 166C612 152 684 238 652 336C704 430 628 548 490 536M400 696V372M286 696H514", "M400 500L306 410M400 446L484 364"


@subject("line_plant", "Kiełkowanie", "nature", "roślina kiełek wzrost troska początek", "drawUp")
def plant(): return "M252 508H548L512 700H288ZM400 508V288", "M400 380C400 280 322 220 196 220C196 320 276 380 400 380ZM400 288C400 178 480 108 612 108C612 218 524 288 400 288Z"


@subject("line_mountain", "Szczyt", "nature", "góry szczyt cel wyzwanie wyprawa", "drawUp")
def mountain(): return "M64 636L320 196L576 636M476 464L560 332L736 636M64 636H736", "M236 340L288 392L322 344L356 392L404 340"


@subject("line_pin", "Miejsce", "travel", "miejsce mapa pinezka lokalizacja adres", "drawUp")
def pin(): return "M400 704L219 437A220 220 0 1 1 581 437Z", ring(400, 312, 82)


@subject("line_globe", "Świat", "travel", "świat ziemia globus kraje internet", "drawAround")
def globe(): return ring(400, 400, 272) + "M128 400H672M164 264H636M164 536H636", "M400 128C250 268 250 532 400 672C550 532 550 268 400 128"
