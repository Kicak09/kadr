import Observation
import SwiftUI
import UIKit

/// A sentence that is being corrected
struct SentenceEdit: Equatable {
    /// Other for every text that is opened, and for every word that is chosen in it
    var turn = UUID()
    var sentence: UUID
    /// The words the text stands for
    var words: [TranscriptWord]
    /// The word that is typed over
    var word: UUID?
    var chosen: NSRange?

    var text: String { words.map(\.text).joined(separator: " ") }

    /// Place of a word in the text
    static func range(of word: UUID, in words: [TranscriptWord]) -> NSRange? {
        var place = 0
        for entry in words {
            let length = (entry.text as NSString).length
            if entry.id == word { return NSRange(location: place, length: length) }
            place += length + 1
        }
        return nil
    }
}

/// What fingers do with the text: choosing words by holding and dragging, correcting sentence after sentence, single pauses.
@MainActor @Observable
final class TextDesk {
    /// Spoken now. Both change word by word, not with every tick of the playhead.
    private(set) var sentence: UUID?
    private(set) var word: UUID?
    private(set) var isSelecting = false
    private(set) var pause: SpokenPause?
    private(set) var editing: SentenceEdit?
    var editedText = ""
    /// What has been chosen, on the visible part of the text; `nil` = scrolled away
    private(set) var chosenPlace: CGRect?
    /// The sentence that was just touched stays where it is.
    @ObservationIgnored private(set) var touched: UUID?
    @ObservationIgnored weak var state: AppState?
    @ObservationIgnored private let rows = NSHashTable<SentenceTextView>.weakObjects()
    @ObservationIgnored private var anchor: UUID?
    @ObservationIgnored private var finger = CGPoint.zero
    @ObservationIgnored private var edgeScroll: Task<Void, Never>?
    @ObservationIgnored private var haptics = UISelectionFeedbackGenerator()

    func add(_ row: SentenceTextView) { rows.add(row) }

    func read(_ place: (sentence: UUID, word: UUID?)?) {
        if sentence != place?.sentence { sentence = place?.sentence }
        if word != place?.word { word = place?.word }
        if touched != sentence { touched = nil }
    }

    // MARK: Tap

    func tap(_ part: SentenceTextView.Part) {
        guard let state else { return }
        switch part {
        case .pause(let tapped):
            state.textSelection = []
            pause = pause == tapped ? nil : tapped
            placeTools()
        case .word(let word):
            pause = nil
            if !state.textSelection.isEmpty { return extend(to: word) }
            touched = state.textPage.sentence(with: word.id)?.id
            switch state.shownNarration == nil ? state.panels.textTool : .fix {
            case .fix: open(word.id)
            case .cut:
                if !state.preview.isPlaying { state.seek(toWord: word) }
                state.cutWords([word.id], !word.isCut)
            case .seek: state.seek(toWord: word)
            }
        }
    }

    private func extend(to word: TranscriptWord) {
        guard let state, let from = anchor ?? state.chosenWords.first?.id else { return }
        // A word inside makes the choice shorter, one outside longer.
        state.textSelection = Set(state.textPage.words(from: from, to: word.id).map(\.id))
        placeTools()
    }

    func drop() {
        state?.textSelection = []
        (pause, anchor, chosenPlace) = (nil, nil, nil)
    }

    func choose(_ words: [TranscriptWord]) {
        close()
        pause = nil
        anchor = words.first?.id
        state?.textSelection = Set(words.map(\.id))
        placeTools()
    }

    // MARK: Hold and drag

    func lift(_ phase: UIGestureRecognizer.State, at point: CGPoint) {
        finger = point
        switch phase {
        case .began:
            guard let word = word(near: point) else { return }
            close()
            (pause, anchor, isSelecting) = (nil, word.id, true)
            touched = state?.textPage.sentence(with: word.id)?.id
            state?.textSelection = [word.id]
            UserDefaults.standard.set(true, forKey: Self.knowsKey)
            haptics.selectionChanged()
        case .changed:
            guard isSelecting else { return }
            follow()
            scrollAtEdge()
        case .ended, .cancelled, .failed:
            guard isSelecting else { return }
            edgeScroll?.cancel()
            edgeScroll = nil
            isSelecting = false
            if let state, !state.preview.isPlaying, let first = state.chosenWords.first { state.seek(toWord: first) }
            placeTools()
        default: break
        }
    }

    static let knowsKey = "text.knowsHolding"

    private func follow() {
        guard let state, let anchor, let word = word(near: finger) else { return }
        let chosen = Set(state.textPage.words(from: anchor, to: word.id).map(\.id))
        guard chosen != state.textSelection else { return }
        state.textSelection = chosen
        haptics.selectionChanged()
    }

    private func word(near point: CGPoint) -> TranscriptWord? {
        let visible = rows.allObjects.filter { $0.window != nil }
        func distance(_ row: SentenceTextView) -> CGFloat { let frame = row.convert(row.bounds, to: nil); return max(0, frame.minY - point.y, point.y - frame.maxY) }
        guard let row = visible.min(by: { distance($0) < distance($1) }) else { return nil }
        return row.word(near: row.convert(point, from: nil))
    }

    /// At the upper and lower edge the text moves on below the finger.
    private func scrollAtEdge() {
        guard edgeScroll == nil else { return }
        edgeScroll = Task { [weak self] in
            while !Task.isCancelled, let self, self.isSelecting, let scroll = self.scrollView {
                let page = scroll.convert(scroll.bounds, to: nil)
                let speed = self.finger.y < page.minY + 36 ? self.finger.y - page.minY - 36 : self.finger.y > page.maxY - 36 ? self.finger.y - page.maxY + 36 : 0
                guard speed != 0 else { break }
                let lowest = max(0, scroll.contentSize.height - scroll.bounds.height)
                let y = min(max(0, scroll.contentOffset.y + max(-14, min(14, speed / 3))), lowest)
                if y == scroll.contentOffset.y { break }
                scroll.contentOffset.y = y
                self.follow()
                try? await Task.sleep(for: .milliseconds(16))
            }
            if !Task.isCancelled { self?.edgeScroll = nil }
        }
    }

    private var scrollView: UIScrollView? {
        var view: UIView? = rows.allObjects.first { $0.window != nil }
        while let next = view?.superview { if let scroll = next as? UIScrollView { return scroll }; view = next }
        return nil
    }

    /// The tools stand beside what they work on, also while the text is scrolled.
    func placeTools() {
        guard let state, !isSelecting, pause != nil || !state.textSelection.isEmpty else { return }
        guard let scroll = scrollView else { chosenPlace = nil; return }
        var place: CGRect?
        for row in rows.allObjects where row.window != nil {
            guard let part = row.place(of: state.textSelection, or: pause) else { continue }
            let frame = row.convert(part, to: scroll).offsetBy(dx: -scroll.contentOffset.x, dy: -scroll.contentOffset.y)
            place = place.map { $0.union(frame) } ?? frame
        }
        if place != chosenPlace { chosenPlace = place }
    }

    // MARK: Correcting

    /// Opens the sentence of a word. What was written in the one before is kept.
    func open(_ id: UUID, typesOver: Bool = true) {
        guard let state else { return }
        close()
        guard let sentence = state.textPage.sentence(with: id), let word = sentence.words.first(where: { $0.id == id }) else { return }
        let shown = sentence.shown
        // A word that is not in the captions cannot be written there: the tools offer to bring it back.
        guard shown.contains(where: { $0.id == id }) else { return choose([word]) }
        if state.preview.isPlaying { state.preview.pause() }
        state.seek(toWord: word)
        editing = SentenceEdit(sentence: sentence.id, words: shown, word: typesOver ? id : nil, chosen: typesOver ? SentenceEdit.range(of: id, in: shown) : nil)
        editedText = editing?.text ?? ""
    }

    /// Return: this sentence is right, the next one is opened. The keyboard stays.
    func next() {
        guard let state, let last = editing?.words.last?.id else { return }
        let following = state.textPage.nextShown(after: last)
        close()
        if let following { open(following, typesOver: false) } else { editing = nil }
    }

    /// Goes to the next word the recogniser was not sure of.
    func nextDoubt() {
        guard let state else { return }
        if var edit = editing, let word = edit.word, let place = edit.words.firstIndex(where: { $0.id == word }), let next = edit.words[(place + 1)...].first(where: \.isDoubtful) {
            // In the same sentence, behind what may have been typed already
            let text = editedText as NSString
            let from = min((edit.chosen?.location ?? 0) + 1, text.length)
            let found = text.range(of: next.text, options: [], range: NSRange(location: from, length: text.length - from))
            if found.location != NSNotFound {
                (edit.turn, edit.word, edit.chosen) = (UUID(), next.id, found)
                editing = edit
                state.seek(toWord: next)
                return
            }
        }
        let from = editing?.words.last?.id ?? sentence
        close()
        if let next = state.textPage.nextDoubt(after: from) { open(next) } else { editing = nil }
    }

    /// Hands over what was typed. The sentence stays open until another one takes its place.
    func close() {
        guard let state, let edit = editing else { return }
        editing = nil
        state.rewrite(edit.words, as: editedText)
    }

    /// A word that was exchanged and stands in other places too
    var exchanged: (old: String, new: String, count: Int)? {
        guard let state, let edit = editing, editedText != edit.text, let pair = WordRewrite.exchanged(edit.words.map(\.text), by: editedText),
              let count = state.occurrences(of: pair.old), count > 1 else { return nil }
        return (pair.old, pair.new, count)
    }

    func correctEverywhere() {
        guard let state, let pair = exchanged, var edit = editing else { return }
        state.replaceEverywhere(pair.old, with: pair.new)
        let ids = Set(edit.words.map(\.id))
        edit.words = state.textPage.words.filter { ids.contains($0.id) }
        editing = edit
    }
}

// MARK: - Words of one sentence

/// Draws the words of one sentence and knows where each of them stands. One view instead of one for every word: long films scroll smoothly.
final class SentenceTextView: UIView {
    enum Part: Equatable { case word(TranscriptWord), pause(SpokenPause) }

    struct Face: Equatable {
        var sentence: TranscriptPage.Sentence
        var active: UUID?
        var found: UUID?
        var chosen: Set<UUID> = []
        var pause: SpokenPause?
    }

    private(set) var face: Face?
    private var parts: [Part] = []
    private var widths: [CGFloat] = []
    private var lines = WordLines(widths: [], width: 0, line: 0)
    private var linesWidth: CGFloat = -1
    private var spoken: [UIAccessibilityElement]?
    weak var desk: TextDesk?

    private static let font = UIFont.systemFont(ofSize: StudioTheme.scaled(18))
    private static let small = UIFont.monospacedDigitSystemFont(ofSize: StudioTheme.scaled(11), weight: .medium)
    private static let line = max(44, ceil(font.lineHeight) + 18)
    /// Widths of words are asked for again and again.
    private static var known: [String: CGFloat] = [:]
    private static let (text, secondary, danger, accent, raised) = (UIColor(StudioTheme.text), UIColor(StudioTheme.secondary), UIColor(StudioTheme.danger), UIColor(StudioTheme.accent), UIColor(StudioTheme.raised))
    private static let chosenFill = UIColor(StudioTheme.accent.opacity(0.35))

    func show(_ new: Face) {
        guard new != face else { return }
        if new.sentence != face?.sentence {
            parts = new.sentence.words.enumerated().flatMap { index, word in (new.sentence.pauses[index] ?? []).map(Part.pause) + [.word(word)] }
            widths = parts.map(Self.width)
            linesWidth = -1
            spoken = nil
            invalidateIntrinsicContentSize()
        }
        face = new
        setNeedsDisplay()
    }

    private static func width(_ part: Part) -> CGFloat {
        switch part {
        case .pause(let pause): return max(44, 26 + (length(pause) as NSString).size(withAttributes: [.font: small]).width)
        case .word(let word):
            if let width = known[word.text] { return width }
            let width = max(26, ceil((word.text as NSString).size(withAttributes: [.font: font]).width) + 10)
            known[word.text] = width
            return width
        }
    }

    private static func length(_ pause: SpokenPause) -> String { TimeFormat.decimal(pause.span.duration) }

    @discardableResult
    func arrange(_ width: CGFloat) -> CGFloat {
        if width != linesWidth { (lines, linesWidth, spoken) = (WordLines(widths: widths, width: width, line: Self.line), width, nil) }
        return lines.height
    }

    func part(at point: CGPoint) -> Part? {
        arrange(bounds.width)
        return lines.hit(point).map { parts[$0] }
    }

    func word(near point: CGPoint) -> TranscriptWord? {
        arrange(bounds.width)
        guard let near = lines.nearest(to: point) else { return nil }
        if case .word(let word) = parts[near] { return word }
        // A pause always stands in front of its word.
        return parts[near...].lazy.compactMap { part -> TranscriptWord? in if case .word(let word) = part { word } else { nil } }.first
    }

    /// Around everything that is chosen here
    func place(of words: Set<UUID>, or pause: SpokenPause?) -> CGRect? {
        arrange(bounds.width)
        var place: CGRect?
        for (part, frame) in zip(parts, lines.frames) {
            switch part {
            case .word(let word): guard words.contains(word.id) else { continue }
            case .pause(let own): guard own == pause else { continue }
            }
            place = place.map { $0.union(frame) } ?? frame
        }
        return place
    }

    override func draw(_ rect: CGRect) {
        guard let face else { return }
        arrange(bounds.width)
        for index in parts.indices where lines.frames[index].intersects(rect) {
            let frame = lines.frames[index]
            switch parts[index] {
            case .word(let word): draw(word, number(of: index), frame, face, index)
            case .pause(let pause): draw(pause, frame, face, index)
            }
        }
    }

    private func isChosen(_ index: Int, _ face: Face) -> Bool {
        guard parts.indices.contains(index) else { return false }
        switch parts[index] {
        case .word(let word): return face.chosen.contains(word.id)
        case .pause: return index > 0 && isChosen(index - 1, face) && isChosen(index + 1, face)
        }
    }

    /// Place of a word in its sentence
    private func number(of index: Int) -> Int { parts[..<index].reduce(0) { if case .word = $1 { $0 + 1 } else { $0 } } }

    private func fill(_ frame: CGRect, _ color: UIColor) {
        color.setFill()
        UIBezierPath(roundedRect: frame, cornerRadius: 2).fill()
    }

    private func chosenGround(_ frame: CGRect, _ index: Int, _ face: Face) {
        // One band through the whole choice, without gaps between its words
        let joins = index > 0 && isChosen(index - 1, face) && lines.frames[index - 1].minY == frame.minY
        fill(joins ? CGRect(x: frame.minX - WordLines.spacing, y: frame.minY + 5, width: frame.width + WordLines.spacing, height: frame.height - 10) : frame.insetBy(dx: 0, dy: 5), Self.chosenFill)
    }

    private func draw(_ word: TranscriptWord, _ number: Int, _ frame: CGRect, _ face: Face, _ index: Int) {
        let isHidden = word.isHidden == true && !word.isCut
        if isChosen(index, face) { chosenGround(frame, index, face) } else if word.id == face.found { fill(frame.insetBy(dx: 0, dy: 5), Self.chosenFill) } else if word.id == face.active { fill(frame.insetBy(dx: 0, dy: 5), Self.raised) }
        let color = word.isCut ? Self.danger : isHidden || face.sentence.outside.contains(number) ? Self.secondary : word.isEmphasized ? Self.accent : Self.text
        var look: [NSAttributedString.Key: Any] = [.font: Self.font, .foregroundColor: color]
        if word.isCut || isHidden { (look[.strikethroughStyle], look[.strikethroughColor]) = (NSUnderlineStyle.single.rawValue, color) }
        if word.isDoubtful { (look[.underlineStyle], look[.underlineColor]) = (NSUnderlineStyle.thick.rawValue | NSUnderlineStyle.patternDot.rawValue, Self.secondary) }
        (word.text as NSString).draw(at: CGPoint(x: frame.minX + 5, y: frame.midY - Self.font.lineHeight / 2), withAttributes: look)
    }

    /// Two small bars and the seconds: grey when the pause is cut out, amber when it was brought back
    private func draw(_ pause: SpokenPause, _ frame: CGRect, _ face: Face, _ index: Int) {
        let box = frame.insetBy(dx: 3, dy: (frame.height - 24) / 2)
        if isChosen(index, face) { chosenGround(frame, index, face) }
        fill(box, pause == face.pause ? Self.chosenFill : Self.raised)
        let color = pause.isCut ? Self.secondary : Self.accent
        for x in [CGFloat(5), 9] { fill(CGRect(x: box.minX + x, y: box.midY - 4, width: 2, height: 8), color) }
        (Self.length(pause) as NSString).draw(at: CGPoint(x: box.minX + 15, y: box.midY - Self.small.lineHeight / 2), withAttributes: [.font: Self.small, .foregroundColor: color])
    }

    // MARK: Touch

    @objc func tapped(_ recognizer: UITapGestureRecognizer) { if let part = part(at: recognizer.location(in: self)) { desk?.tap(part) } }
    @objc func held(_ recognizer: UILongPressGestureRecognizer) { desk?.lift(recognizer.state, at: recognizer.location(in: nil)) }

    // MARK: VoiceOver

    override var accessibilityElements: [Any]? {
        get {
            arrange(bounds.width)
            if let spoken { return spoken }
            let made = zip(parts, lines.frames).map { part, frame -> UIAccessibilityElement in
                let element = UIAccessibilityElement(accessibilityContainer: self)
                element.accessibilityFrameInContainerSpace = frame
                element.accessibilityTraits = .button
                switch part {
                case .word(let word):
                    element.accessibilityLabel = word.text
                    element.accessibilityValue = word.isCut ? L.Transcript.isCut : word.isHidden == true ? L.Transcript.isHidden : word.isDoubtful ? L.Transcript.isDoubtful : nil
                case .pause(let pause): element.accessibilityLabel = L.Transcript.pause(Self.length(pause), isCut: pause.isCut)
                }
                return element
            }
            spoken = made
            return made
        }
        set {}
    }
}

struct SentenceText: UIViewRepresentable {
    let face: SentenceTextView.Face
    let desk: TextDesk

    func makeUIView(context: Context) -> SentenceTextView {
        let view = SentenceTextView(frame: .zero)
        view.backgroundColor = .clear
        view.contentMode = .redraw
        view.desk = desk
        view.addGestureRecognizer(UITapGestureRecognizer(target: view, action: #selector(SentenceTextView.tapped)))
        let hold = UILongPressGestureRecognizer(target: view, action: #selector(SentenceTextView.held))
        hold.minimumPressDuration = 0.3
        view.addGestureRecognizer(hold)
        desk.add(view)
        return view
    }

    func updateUIView(_ view: SentenceTextView, context: Context) { view.show(face) }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SentenceTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        return CGSize(width: width, height: uiView.arrange(width))
    }
}

// MARK: - Writing

/// One field for text after text: Return hands it over and the keyboard never leaves. A word can be chosen from the start, so that typing replaces it.
struct RunningField: UIViewRepresentable {
    @Binding var text: String
    /// Another value opens another text.
    let turn: UUID
    var chosen: NSRange?
    /// Takes the keyboard as soon as it is there
    var isEager = false
    var onFocus: (Bool) -> Void = { _ in }
    let onReturn: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = EagerTextView()
        view.isEager = isEager
        view.delegate = context.coordinator
        view.font = .systemFont(ofSize: StudioTheme.scaled(17))
        view.textColor = UIColor(StudioTheme.text)
        view.tintColor = UIColor(StudioTheme.accent)
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(top: 10, left: 4, bottom: 10, right: 4)
        view.autocorrectionType = .no
        view.autocapitalizationType = .none
        view.returnKeyType = .next
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.field = self
        if coordinator.turn != turn {
            coordinator.turn = turn
            view.text = text
            view.selectedRange = chosen ?? NSRange(location: (text as NSString).length, length: 0)
            view.scrollRangeToVisible(view.selectedRange)
        } else if view.text != text, view.markedTextRange == nil { view.text = text }
    }

    /// As high as its text, up to three lines
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let line = uiView.font?.lineHeight ?? 20
        return CGSize(width: width, height: min(max(44, ceil(uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)), ceil(line * 3) + 20))
    }

    private final class EagerTextView: UITextView {
        var isEager = false
        override func didMoveToWindow() {
            super.didMoveToWindow()
            // Not in the middle of the update that brings it on the screen
            if window != nil, isEager { Task { becomeFirstResponder() } }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var field: RunningField
        var turn: UUID?
        init(_ field: RunningField) { self.field = field }

        // Known before the keyboard comes, which asks where to make room.
        func textViewShouldBeginEditing(_ view: UITextView) -> Bool { field.onFocus(true); return true }
        func textViewDidEndEditing(_ view: UITextView) { field.onFocus(false) }

        func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard text == "\n" else { return true }
            field.onReturn()
            return false
        }

        func textViewDidChange(_ view: UITextView) { 
            field.text = view.text.replacingOccurrences(of: "\n", with: " ")
            view.invalidateIntrinsicContentSize()
        }
    }
}
