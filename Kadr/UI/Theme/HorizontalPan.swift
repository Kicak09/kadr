import SwiftUI
import UIKit

/// Sideways drag that lets the panel around it scroll: a vertical movement never touches the value.
struct HorizontalPan: UIViewRepresentable {
    /// Movement since the start as a share of the width.
    var onChange: (_ share: Double, _ isStart: Bool) -> Void
    var onReset: () -> Void
    /// The finger is gone.
    var onEnd: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan))
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        let reset = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.reset))
        reset.numberOfTapsRequired = 2
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(reset)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.surface = self }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var surface: HorizontalPan
        init(_ surface: HorizontalPan) { self.surface = surface }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y)
        }

        @objc func pan(_ recognizer: UIPanGestureRecognizer) {
            guard let view = recognizer.view, view.bounds.width > 0 else { return }
            if recognizer.state == .began { surface.onChange(0, true) }
            if recognizer.state == .changed { surface.onChange(Double(recognizer.translation(in: view).x / view.bounds.width), false) }
            if [.ended, .cancelled, .failed].contains(recognizer.state) { surface.onEnd() }
        }

        @objc func reset(_ recognizer: UITapGestureRecognizer) { surface.onReset() }
    }
}
