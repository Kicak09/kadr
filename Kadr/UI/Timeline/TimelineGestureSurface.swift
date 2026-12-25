import SwiftUI
import UIKit

/// Transparent layer that receives all touches of the timeline. UIKit recognisers are used, because
/// they tell a finger from an Apple Pencil: the Pencil scrubs four times slower and frame by frame.
struct TimelineGestureSurface: UIViewRepresentable {
    enum Phase { case began(CGPoint), moved(CGFloat), ended }

    var onTap: (CGPoint) -> Void
    var onPan: (Phase, _ isPencil: Bool) -> Void
    var onPinch: (_ scale: CGFloat, _ isStart: Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        let finger = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.fingerPan))
        finger.allowedTouchTypes = [UITouch.TouchType.direct, .indirectPointer].map { NSNumber(value: $0.rawValue) }
        finger.maximumNumberOfTouches = 1
        finger.allowedScrollTypesMask = .all
        let pencil = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pencilPan))
        pencil.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        view.addGestureRecognizer(finger)
        view.addGestureRecognizer(pencil)
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap)))
        view.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch)))
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.surface = self }

    @MainActor
    final class Coordinator: NSObject {
        var surface: TimelineGestureSurface
        init(_ surface: TimelineGestureSurface) { self.surface = surface }

        @objc func tap(_ recognizer: UITapGestureRecognizer) { surface.onTap(recognizer.location(in: recognizer.view)) }
        @objc func fingerPan(_ recognizer: UIPanGestureRecognizer) { pan(recognizer, isPencil: false) }
        @objc func pencilPan(_ recognizer: UIPanGestureRecognizer) { pan(recognizer, isPencil: true) }

        private func pan(_ recognizer: UIPanGestureRecognizer, isPencil: Bool) {
            let translation = recognizer.translation(in: recognizer.view)
            switch recognizer.state {
            case .began:
                // The recogniser starts a few points late; hit testing needs the first touch.
                let location = recognizer.location(in: recognizer.view)
                surface.onPan(.began(CGPoint(x: location.x - translation.x, y: location.y - translation.y)), isPencil)
            case .changed: surface.onPan(.moved(translation.x), isPencil)
            case .ended, .cancelled, .failed: surface.onPan(.ended, isPencil)
            default: break
            }
        }

        @objc func pinch(_ recognizer: UIPinchGestureRecognizer) {
            if recognizer.state == .began { surface.onPinch(1, true) }
            if recognizer.state == .changed { surface.onPinch(recognizer.scale, false) }
        }
    }
}
