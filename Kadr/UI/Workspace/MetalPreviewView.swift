import AVFoundation
import MetalKit
import SwiftUI

/// Shows the frames of the compositor in an MTKView, tagged as Rec.709 like the exported file.
struct MetalPreviewView: UIViewRepresentable {
    let engine: PreviewEngine

    func makeCoordinator() -> Coordinator { Coordinator(engine: engine) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MetalContext.shared?.device)
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 60
        view.framebufferOnly = true
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        view.isOpaque = true
        view.isUserInteractionEnabled = false
        (view.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.itur_709)
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, MTKViewDelegate {
        private let engine: PreviewEngine
        private var pipeline: (any MTLRenderPipelineState)?
        private var frame: CVPixelBuffer?
        /// What the view shows now
        private var drawn: CVPixelBuffer?
        private var needsRedraw = true

        init(engine: PreviewEngine) {
            self.engine = engine
            // Turning the iPad makes a new view; a film that stands still sends it nothing.
            frame = engine.lastFrame
            super.init()
            guard let context = MetalContext.shared else { return }
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = context.library.makeFunction(name: "previewVertex")
            descriptor.fragmentFunction = context.library.makeFunction(name: "previewFragment")
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            pipeline = try? context.device.makeRenderPipelineState(descriptor: descriptor)
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { needsRedraw = true }

        func draw(in view: MTKView) {
            // New tracks begin with a picture nobody asked for: the old one stays until the right one is there.
            if let output = engine.videoOutput, !engine.isArriving {
                let time = output.itemTime(forHostTime: CACurrentMediaTime())
                if output.hasNewPixelBuffer(forItemTime: time), let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) {
                    frame = buffer
                    engine.filmArrived(buffer)
                    engine.scope.offer(buffer)
                }
            }
            let frame = engine.edgeFrame ?? frame
            if frame !== drawn { needsRedraw = true }
            // An idle preview costs nothing.
            guard needsRedraw, let context = MetalContext.shared, let pipeline, let frame,
                  let reference = context.texture(from: frame, format: .bgra8Unorm), let texture = CVMetalTextureGetTexture(reference),
                  let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
                  let commands = context.queue.makeCommandBuffer(), let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
            let viewAspect = Float(view.drawableSize.width / max(view.drawableSize.height, 1))
            let filmAspect = Float(texture.width) / Float(texture.height)
            var scale = filmAspect > viewAspect ? SIMD2<Float>(1, viewAspect / filmAspect) : SIMD2<Float>(filmAspect / viewAspect, 1)
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBytes(&scale, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
            encoder.setFragmentTexture(texture, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.endEncoding()
            commands.present(drawable)
            let kept = Unchecked((reference, frame))
            commands.addCompletedHandler { _ in withExtendedLifetime(kept) {} }
            commands.commit()
            (drawn, needsRedraw) = (frame, false)
        }
    }
}
