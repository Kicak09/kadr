import AVFoundation
import CoreGraphics
import MetalKit

/// Pictures that the graphics processor is still drawing. What the processor writes to a texture has to wait for them.
private final class FramesInFlight: @unchecked Sendable {
    private let lock = NSCondition()
    private var numbers: Set<Int> = []

    func begin(_ number: Int) { lock.withLock { _ = numbers.insert(number) } }

    func end(_ number: Int) {
        lock.withLock {
            numbers.remove(number)
            lock.broadcast()
        }
    }

    /// Until this frame and all before it are finished
    func wait(for number: Int) {
        lock.withLock { while numbers.contains(where: { $0 <= number }) { lock.wait() } }
    }
}

/// Encodes one finished frame: decode, transition, film look, inserts, text, output.
/// Used by the preview and by the export, each on its own serial queue.
final class RenderPipeline {
    enum RenderError: Error { case pipeline, resource }

    private let context: MetalContext
    private let pool: TexturePool
    private let store: RenderStore
    private let captionRenderer = CaptionRenderer()
    private let segmenter = PersonSegmenter()
    private let hasNonUniformGroups: Bool
    private var files: [URL: RenderStore.File] = [:]
    private var prepared: [RenderStore.Key] = []
    private struct Sheet: Equatable {
        var ink: InkDrawing
        var width: Int
        var height: Int
    }
    /// Handwriting that was asked for ahead of time
    private var sheets: [UUID: Sheet] = [:]
    /// What a text adds to the picture: its letters or the soft patch behind them
    private enum Ink: Equatable {
        case letters(TextScene)
        case patch(TextPatch)
    }
    /// Texts that rest are not drawn again. The ones used last stand at the end.
    private var written: [(ink: Ink, id: UUID, texture: any MTLTexture, frame: Int)] = []
    private var frameNumber = 0
    private let flight = FramesInFlight()
    private let live: LiveTextures
    /// Last frame per track: covers the rare moment when the decoder delivers nothing at a cut.
    private var lastFrames: [Int32: CVPixelBuffer] = [:]
    /// Smoothed person masks per track, and which of them belong to the current frame.
    private var mattes: [Int32: (texture: any MTLTexture, segment: Int, time: Double)] = [:]
    /// - map: texture position of the frame to that of the mask
    private struct PersonMask {
        var texture: any MTLTexture
        var map: Affine2D
    }
    private var freshMattes: Set<Int32> = []

    init(context: MetalContext) throws {
        self.context = context
        store = try context.store()
        pool = TexturePool(device: context.device)
        live = LiveTextures(device: context.device)
        hasNonUniformGroups = context.device.supportsFamily(.apple4)
    }

    /// Drops everything of its own that can be created again.
    func releaseCaches() {
        files.removeAll()
        prepared.removeAll()
        sheets.removeAll()
        written.removeAll()
        live.removeAll()
        lastFrames.removeAll()
        mattes.removeAll()
        segmenter.reset()
        pool.purge()
        context.flushTextureCache()
    }

    // MARK: Frame

    /// One frame may still be drawn by the graphics processor while the next one is prepared, never more.
    /// - Parameter completion: called once the picture is finished, on any thread; not called when this function throws. Without it the function waits.
    func render(snapshot: RenderSnapshot, time: Double, frameIndex: UInt32, output: CVPixelBuffer,
                sourceFrame: (Int32) -> CVPixelBuffer?, completion: (@Sendable ((any Error)?) -> Void)? = nil) throws {
        defer { pool.recycle() }
        freshMattes.removeAll()
        frameNumber += 1
        let number = frameNumber
        flight.wait(for: number - 2)
        let width = CVPixelBufferGetWidth(output)
        let height = CVPixelBufferGetHeight(output)
        prepare(snapshot, at: time, for: CGSize(width: width, height: height))
        // The master is written with more than 8 bits.
        let isFine = CVPixelBufferGetPixelFormatType(output) == kCVPixelFormatType_64RGBAHalf
        guard let commands = context.queue.makeCommandBuffer(),
              let encoder = commands.makeComputeCommandEncoder(dispatchType: .serial),
              let outputReference = context.texture(from: output, format: isFine ? .rgba16Float : .bgra8Unorm),
              let outputTexture = CVMetalTextureGetTexture(outputReference) else { throw RenderError.resource }
        var isEncoding = true
        defer { if isEncoding { encoder.endEncoding() } }
        // Zero-copy textures must outlive the command buffer.
        var retained: [CVMetalTexture] = [outputReference]
        let aspect = Double(width) / Double(height)

        let active = snapshot.activeSegments(at: time)
        let overlays = snapshot.showsOriginal ? [] : snapshot.overlays.filter { time >= $0.clip.start && time < $0.clip.end }
        let split = splitRegion(overlays: overlays, time: time, snapshot: snapshot)

        // 1. Main track
        var layers: [any MTLTexture] = []
        var incomingUV = Affine2D.identity
        var incomingFrame: CVPixelBuffer?
        // A shot with a look of its own is finished before it meets its neighbour.
        let gradesShots = !snapshot.showsOriginal && active.contains { $0.look != nil }
        for segment in active {
            let target = try makeTexture(width, height)
            guard let frame = sourceFrame(segment.trackID) ?? lastFrames[segment.trackID] else {
                try decodeBlack(into: target, encoder: encoder)
                layers.append(target)
                continue
            }
            lastFrames[segment.trackID] = frame
            let place = segment.placement(at: time, aspect: aspect, region: split, motion: snapshot.motion, showsOriginal: snapshot.showsOriginal)
            let placement = place.frame
            let uv = place.texture
            try decode(frame, uv: place.uv, steady: place.steady, limits: segment.geometry.textureLimits, mirror: !segment.fitsWholeFrame && !placement.movesPicture, opacity: placement.opacity, color: snapshot.showsOriginal ? nil : segment.color, isLog: segment.isLog, into: target, encoder: encoder, retained: &retained)
            var layer = target
            if !snapshot.showsOriginal {
                if segment.cutout.isActive {
                    let mask = segment.cutout.mode == .person
                        ? try personMask(frame: frame, geometry: segment.geometry, track: segment.trackID, segment: segment.timeline.index, time: time, isFinal: snapshot.isFinal, encoder: encoder, retained: &retained) : nil
                    layer = try cutOut(layer, segment.cutout, mask: mask?.texture, maskUV: uv.then(mask?.map ?? .identity), encoder: encoder)
                }
                if segment.backdrop.style != .black, segment.cutout.isActive || segment.fitsWholeFrame || placement.movesPicture {
                    layer = try placed(layer, over: segment, frame: frame, uv: uv, aspect: aspect, encoder: encoder, retained: &retained)
                }
            }
            if gradesShots { layer = try grade(layer, snapshot: snapshot, own: segment, frameIndex: frameIndex, encoder: encoder, split: snapshot.compareSplit) }
            layers.append(layer)
            incomingUV = uv
            incomingFrame = frame
        }
        if layers.isEmpty {
            let target = try makeTexture(width, height)
            try decodeBlack(into: target, encoder: encoder)
            layers.append(target)
        }

        // 2. Transition
        var image = layers[layers.count - 1]
        if active.count == 2, layers.count == 2 {
            image = try transition(from: layers[0], to: layers[1], segment: active[1].timeline, time: time,
                                   aspect: aspect, curve: snapshot.motion.settings.curve, isGraded: gradesShots, encoder: encoder)
        }

        // 3. Film look
        if !snapshot.showsOriginal, !gradesShots {
            image = try grade(image, snapshot: snapshot, frameIndex: frameIndex, encoder: encoder,
                              split: snapshot.compareSplit)
        }

        // 4. Text behind the speaker, inserts, text in front
        let texts = snapshot.showsOriginal ? [] : snapshot.texts(at: time)
        let behind = texts.filter { $0.style.animation == .behindSpeakerChapter }
        let inFront = texts.filter { $0.style.animation != .behindSpeakerChapter }
        // Effects change the film and what covers it whole. Drawings, small inserts and words stay as they are.
        let effects = overlays.filter { $0.clip.effect != nil }
        let others = overlays.filter { $0.clip.effect == nil }
        let covered = others.lastIndex { $0.clip.isInsert && $0.clip.layout == .fullscreen }.map { $0 + 1 } ?? 0
        func apply(sparing: Bool) throws {
            for effect in effects {
                var mask: PersonMask?
                if sparing, effect.clip.effect?.sparesPerson == true {
                    mask = try personMask(frame: incomingFrame, geometry: active.last?.geometry, track: active.last?.trackID ?? 0, segment: active.last?.timeline.index ?? 0, time: time, isFinal: snapshot.isFinal,
                                          encoder: encoder, retained: &retained)
                }
                image = try self.apply(effect.clip, to: image, time: time, mask: mask?.texture, maskUV: incomingUV.then(mask?.map ?? .identity), insets: snapshot.aspect.safeInsets, encoder: encoder)
            }
        }
        if covered == 0 { try apply(sparing: true) }
        if !behind.isEmpty {
            let mask = try personMask(frame: incomingFrame, geometry: active.last?.geometry, track: active.last?.trackID ?? 0, segment: active.last?.timeline.index ?? 0, time: time, isFinal: snapshot.isFinal,
                                      encoder: encoder, retained: &retained)
            for text in behind {
                image = try composite(text, over: image, time: time, snapshot: snapshot, mask: mask?.texture, maskUV: incomingUV.then(mask?.map ?? .identity), encoder: encoder)
            }
        }
        for (index, overlay) in others.enumerated() {
            // The person of the shot is not in the insert that covers it.
            if index == covered, covered > 0 { try apply(sparing: false) }
            image = try composite(overlay, over: image, time: time, snapshot: snapshot, frameIndex: frameIndex,
                                  encoder: encoder, sourceFrame: sourceFrame, retained: &retained)
            // Words belong to their card: what covers the card covers them too.
            for text in inFront where text.card == overlay.clip.id {
                image = try composite(text, over: image, time: time, snapshot: snapshot, mask: nil, maskUV: .identity, encoder: encoder)
            }
        }
        if covered > 0, covered == others.count { try apply(sparing: false) }
        for text in inFront where !others.contains(where: { $0.clip.id == text.card }) {
            image = try composite(text, over: image, time: time, snapshot: snapshot, mask: nil, maskUV: .identity, encoder: encoder)
        }

        // 5. Output
        var index = frameIndex
        encoder.setBytes(&index, length: MemoryLayout<UInt32>.stride, index: 0)
        var codeValue: Float = isFine ? 1 / 1023 : 1 / 255
        encoder.setBytes(&codeValue, length: MemoryLayout<Float>.stride, index: 1)
        // Linear for the eye: the film does not jump out of the black.
        var level = snapshot.showsOriginal ? 1 : Float(snapshot.ends.level(at: time, of: snapshot.duration))
        encoder.setBytes(&level, length: MemoryLayout<Float>.stride, index: 2)
        dispatch(.encodeOutput, [image, outputTexture], size: outputTexture, encoder: encoder)
        encoder.endEncoding()
        isEncoding = false
        // Masks of a person come out of a system that may write the next one to the same place.
        if let completion, freshMattes.isEmpty {
            let (kept, running) = (Unchecked(retained), flight)
            running.begin(number)
            commands.addCompletedHandler { commands in
                withExtendedLifetime(kept) {}
                running.end(number)
                completion(commands.error)
            }
            commands.commit()
            return
        }
        commands.commit()
        commands.waitUntilCompleted()
        withExtendedLifetime(retained) {}
        if let error = commands.error { throw error }
        completion?(nil)
    }

    // MARK: Helpers

    private func makeTexture(_ width: Int, _ height: Int, format: MTLPixelFormat = .rgba16Float) throws -> any MTLTexture {
        guard let texture = pool.texture(width: width, height: height, format: format) else { throw RenderError.resource }
        return texture
    }

    private func dispatch(_ kernel: RenderStore.Kernel, _ textures: [(any MTLTexture)?], size: any MTLTexture, encoder: any MTLComputeCommandEncoder) {
        guard let state = store.kernels[kernel] else { return }
        encoder.setComputePipelineState(state)
        for (index, texture) in textures.enumerated() { encoder.setTexture(texture, index: index) }
        let w = state.threadExecutionWidth
        let h = max(1, state.maxTotalThreadsPerThreadgroup / w)
        let group = MTLSize(width: w, height: h, depth: 1)
        if hasNonUniformGroups {
            encoder.dispatchThreads(MTLSize(width: size.width, height: size.height, depth: 1), threadsPerThreadgroup: group)
        } else {
            // Older GPU families and some simulators: whole groups, writes outside of the texture are ignored.
            encoder.dispatchThreadgroups(MTLSize(width: (size.width + w - 1) / w, height: (size.height + h - 1) / h, depth: 1), threadsPerThreadgroup: group)
        }
    }

    /// Part of the canvas left for the main track while a split-screen insert is on.
    private func splitRegion(overlays: [RenderSnapshot.Overlay], time: Double, snapshot: RenderSnapshot) -> CGRect {
        guard let overlay = overlays.last(where: { $0.clip.layout.isSplit }) else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let share = splitProgress(overlay.clip, time: time, snapshot: snapshot) * 0.5
        return overlay.clip.layout == .splitSide ? CGRect(x: 0, y: 0, width: 1 - share, height: 1)
                                                 : CGRect(x: 0, y: 0, width: 1, height: 1 - share)
    }

    private func splitProgress(_ clip: OverlayClip, time: Double, snapshot: RenderSnapshot) -> Double {
        let curve = CubicBezierCurve.cinematic
        return min(curve.value(at: (time - clip.start) / 0.5), curve.value(at: (clip.end - time) / 0.4))
    }

    // MARK: Decode

    private func decodeBlack(into target: any MTLTexture, encoder: any MTLComputeCommandEncoder) throws {
        var uniforms = FrameColor.rgb.uniforms(uv: .translation(-9, -9), mirror: false)
        encoder.setBytes(&uniforms, length: MemoryLayout<KadrDecodeUniforms>.stride, index: 0)
        // Every coordinate is outside the source, so the placeholder textures are never visible.
        let placeholder = try makeTexture(1, 1)
        dispatch(.decodeFrame, [placeholder, placeholder, target], size: target, encoder: encoder)
    }

    private func decode(_ buffer: CVPixelBuffer, uv: Affine2D, steady: Affine2D = .identity, limits: (left: Double, top: Double, right: Double, bottom: Double) = (0, 0, 1, 1), mirror: Bool, opacity: Double = 1, color correction: ClipColor? = nil, isLog: Bool = false, into target: any MTLTexture,
                        encoder: any MTLComputeCommandEncoder, retained: inout [CVMetalTexture]) throws {
        let color = FrameColor(buffer: buffer, isLog: isLog)
        let formats = color.planeFormats
        var planes: [any MTLTexture] = []
        for (plane, format) in formats.enumerated() {
            guard let reference = context.texture(from: buffer, plane: plane, format: format),
                  let texture = CVMetalTextureGetTexture(reference) else { throw RenderError.resource }
            retained.append(reference)
            planes.append(texture)
        }
        var uniforms = color.uniforms(uv: uv, mirror: mirror)
        uniforms.opacity = Float(opacity)
        uniforms.correct(correction)
        uniforms.steadyMatrix = SIMD4(Float(steady.a), Float(steady.b), Float(steady.c), Float(steady.d))
        uniforms.steadyOffset = SIMD2(Float(steady.tx), Float(steady.ty))
        uniforms.limits = SIMD4(Float(limits.left), Float(limits.top), Float(limits.right), Float(limits.bottom))
        encoder.setBytes(&uniforms, length: MemoryLayout<KadrDecodeUniforms>.stride, index: 0)
        dispatch(.decodeFrame, [planes[0], planes.count > 1 ? planes[1] : planes[0], target], size: target, encoder: encoder)
    }

    // MARK: Transition

    private func transition(from outgoing: any MTLTexture, to incoming: any MTLTexture, segment: TimelineSegment, time: Double,
                            aspect: Double, curve: CubicBezierCurve, isGraded: Bool, encoder: any MTLComputeCommandEncoder) throws -> any MTLTexture {
        let linear = min(max((time - segment.start) / max(segment.transition.duration, 1e-6), 0), 1)
        let progress = curve.value(at: linear)
        var a = outgoing
        var b = incoming
        switch segment.transition.kind {
        case .gentleZoom:
            // One push into the picture; the next one settles. Never smaller than the frame, so no edge shows.
            let blur = Float(sin(.pi * linear) * 0.05)
            a = try blurred(a, KadrBlurUniforms(direction: .zero, radial: blur, zoom: Float(1 + 0.10 * progress)), encoder: encoder)
            b = try blurred(b, KadrBlurUniforms(direction: .zero, radial: blur, zoom: Float(1.08 - 0.08 * progress)), encoder: encoder)
        case .throughBlur:
            let strength = sin(.pi * linear) * 0.03 * Double(min(outgoing.width, outgoing.height))
            a = try softened(a, sigma: strength, encoder: encoder)
            b = try softened(b, sigma: strength, encoder: encoder)
        default:
            break
        }
        // Whip pan: the shots are blurred while they are joined, so the seam and the edges of the frame move like everything else.
        // 180 degree shutter: the streak covers half of the distance travelled during one 1/30 s frame.
        let blur = segment.transition.kind == .whipPan ? Float(min(curve.velocity(at: linear) / segment.transition.duration / 30 * 0.5, 0.35)) : 0
        let result = try makeTexture(outgoing.width, outgoing.height)
        var uniforms = KadrTransitionUniforms(kind: segment.transition.kind.shaderIndex, progress: Float(progress), aspect: Float(aspect), blur: blur, isGraded: isGraded ? 1 : 0)
        encoder.setBytes(&uniforms, length: MemoryLayout<KadrTransitionUniforms>.stride, index: 0)
        dispatch(.transitionBlend, [a, b, result], size: result, encoder: encoder)
        return result
    }

    private func blurred(_ texture: any MTLTexture, _ uniforms: KadrBlurUniforms, encoder: any MTLComputeCommandEncoder) throws -> any MTLTexture {
        let result = try makeTexture(texture.width, texture.height)
        var uniforms = uniforms
        encoder.setBytes(&uniforms, length: MemoryLayout<KadrBlurUniforms>.stride, index: 0)
        dispatch(.motionBlur, [texture, result], size: result, encoder: encoder)
        return result
    }

    // MARK: Look

    /// - Parameter own: its look counts instead of that of the film, if it has one
    private func grade(_ image: any MTLTexture, snapshot: RenderSnapshot, own: RenderSnapshot.Segment? = nil, frameIndex: UInt32,
                       encoder: any MTLComputeCommandEncoder, split: Double?) throws -> any MTLTexture {
        let look = own?.look ?? snapshot.look
        let table = own?.look == nil ? snapshot.lut : own?.lut
        let lut = table.flatMap { store.table(for: $0) }
        let low = table?.domainMin ?? SIMD3(0, 0, 0)
        let high = table?.domainMax ?? SIMD3(1, 1, 1)
        var uniforms = KadrLookUniforms()
        uniforms.exposureEV = Float(look.exposureEV)
        uniforms.temperature = Float(look.temperature)
        uniforms.tint = Float(look.tint)
        uniforms.highlights = Float(look.highlights)
        uniforms.shadows = Float(look.shadows)
        uniforms.contrast = Float(look.contrast)
        uniforms.saturation = Float(look.saturation)
        uniforms.vignette = Float(look.vignette)
        uniforms.halation = Float(look.halation)
        uniforms.bloom = Float(look.bloom)
        uniforms.grain = Float(look.grain)
        uniforms.grainChroma = Float(look.grainChroma)
        uniforms.acesMix = Float(look.acesMix)
        uniforms.shadowWarmth = Float(look.shadowWarmth)
        uniforms.highlightWarmth = Float(look.highlightWarmth)
        uniforms.lutMix = lut == nil ? 0 : Float(look.lutMix)
        uniforms.lutMin = low
        uniforms.lutMax = high
        func push(_ wheel: ColorWheel, color: Double, level: Double) -> SIMD3<Float> {
            let value = wheel.rgb * color + wheel.level * level
            return SIMD3(Float(value.x), Float(value.y), Float(value.z))
        }
        func stops(_ value: SIMD3<Float>) -> SIMD3<Float> { SIMD3(exp2(value.x), exp2(value.y), exp2(value.z)) }
        uniforms.lift = push(look.shadowWheel, color: 0.10, level: 0.14)
        uniforms.gamma = stops(push(look.midtoneWheel, color: 0.40, level: 0.70))
        uniforms.gain = stops(push(look.highlightWheel, color: 0.28, level: 0.45))
        uniforms.usesWheels = look.shadowWheel.isNeutral && look.midtoneWheel.isNeutral && look.highlightWheel.isNeutral ? 0 : 1
        uniforms.usesHues = look.hues == nil ? 0 : 1
        uniforms.frameIndex = frameIndex
        uniforms.compareSplit = Float(split ?? -1)
        uniforms.aspect = Float(image.width) / Float(image.height)
        uniforms.grainScale = max(1, Float(min(image.width, image.height)) / 1080 * 1.6)

        // Glow buffers in 1/4 resolution. Without bloom and halation they stay tiny and black.
        let usesGlow = look.bloom > 0 || look.halation > 0
        let glowWidth = usesGlow ? image.width / 4 : 1
        let glowHeight = usesGlow ? image.height / 4 : 1
        var bloom = try makeTexture(glowWidth, glowHeight)
        var halation = try makeTexture(glowWidth, glowHeight)
        if usesGlow {
            encoder.setBytes(&uniforms, length: MemoryLayout<KadrLookUniforms>.stride, index: 0)
            dispatch(.extractGlow, [image, bloom, halation], size: bloom, encoder: encoder)
            let unit = Float(min(image.width, image.height)) / 1080
            for radius in [1.0, 2.2] as [Float] { bloom = try gaussian(bloom, radius: radius * unit * 1.6, encoder: encoder) }
            halation = try gaussian(halation, radius: unit * 1.3, encoder: encoder)
        }
        let result = try makeTexture(image.width, image.height)
        encoder.setBytes(&uniforms, length: MemoryLayout<KadrLookUniforms>.stride, index: 0)
        // Middle of the range, then hue in degrees, saturation and brightness
        var hues = HueShift.centers.enumerated().map { index, center -> SIMD4<Float> in
            let shift = look.hues.flatMap { index < $0.count ? $0[index] : nil } ?? HueShift()
            return SIMD4(Float(center), Float(shift.hue * 25), Float(shift.saturation), Float(shift.brightness))
        }
        encoder.setBytes(&hues, length: MemoryLayout<SIMD4<Float>>.stride * hues.count, index: 1)
        dispatch(.filmGrade, [image, bloom, halation, lut ?? store.identityLUT, result], size: result, encoder: encoder)
        return result
    }

    private func gaussian(_ texture: any MTLTexture, radius: Float, encoder: any MTLComputeCommandEncoder) throws -> any MTLTexture {
        var current = texture
        for axis in [SIMD2<Float>(radius, 0), SIMD2<Float>(0, radius)] {
            let result = try makeTexture(texture.width, texture.height)
            var axis = axis
            encoder.setBytes(&axis, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
            dispatch(.gaussianBlur, [current, result], size: result, encoder: encoder)
            current = result
        }
        return current
    }

    /// A blur of any width. Wide ones are made from a reduced picture, which costs little and shimmers no more than the full one.
    /// - Parameter sigma: pixels
    private func softened(_ image: any MTLTexture, sigma: Double, encoder: any MTLComputeCommandEncoder) throws -> any MTLTexture {
        guard sigma > 0.3 else { return image }
        // Standard deviation of the kernel with the radius 1
        let kernel = 2.7
        var (part, small, done) = (1, image, 0.0)
        while sigma / Double(part) > 5, part < 16 {
            part *= 2
            for axis in [SIMD2<Float>(0.5, 0), SIMD2<Float>(0, 0.5)] {
                let next = try makeTexture(max(16, image.width / part), max(16, image.height / part))
                var axis = axis
                encoder.setBytes(&axis, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
                dispatch(.gaussianBlur, [small, next], size: next, encoder: encoder)
                small = next
            }
            done = (done * done / 4 + kernel * kernel / 4).squareRoot()
        }
        let wanted = sigma / Double(part)
        let rest = max(wanted * wanted - done * done, 0.01).squareRoot()
        // Two passes, the second one twice as wide: together exactly the rest
        for share in [0.447, 0.894] { small = try gaussian(small, radius: Float(rest * share / kernel), encoder: encoder) }
        return small
    }

    private func apply(_ clip: OverlayClip, to image: any MTLTexture, time: Double, mask: (any MTLTexture)?, maskUV: Affine2D, insets: SafeInsets, encoder: any MTLComputeCommandEncoder) throws -> any MTLTexture {
        guard let effect = clip.effect else { return image }
        let presence = effect.presence(at: time - clip.start, of: clip.duration)
        guard presence > 0.001 else { return image }
        let canvas = CGSize(width: image.width, height: image.height)
        let side = Double(min(image.width, image.height))
        let amount = effect.amount * presence
        let cell = max(4, side * (0.012 + 0.06 * effect.amount))
        let soft = switch effect.kind {
        case .blur: try softened(image, sigma: FilmEffect.sigma(amount, shorterSide: side), encoder: encoder)
        case .mosaic: try softened(image, sigma: cell / 2.5, encoder: encoder)
        default: image
        }
        let rect = Self.overlayRect(layout: clip.layout, scale: clip.frame.scale, sourceAspect: effect.proportion, canvas: canvas, insets: insets)
        let place = clip.transform.value(at: time - clip.start)
        let scaled = rect.insetBy(dx: rect.width * (1 - place.scale) / 2, dy: rect.height * (1 - place.scale) / 2).offsetBy(dx: place.x * canvas.width, dy: place.y * canvas.height)
        let angle = place.rotation * .pi / 180
        var uniforms = KadrEffectUniforms(
            rect: SIMD4(Float(scaled.minX), Float(scaled.minY), Float(scaled.width), Float(scaled.height)),
            maskMatrix: SIMD4(Float(maskUV.a), Float(maskUV.b), Float(maskUV.c), Float(maskUV.d)), maskOffset: SIMD2(Float(maskUV.tx), Float(maskUV.ty)),
            axis: SIMD2(Float(cos(angle)), Float(sin(angle))),
            kind: KadrUInt(FilmEffect.Kind.allCases.firstIndex(of: effect.kind) ?? 0), area: effect.area == .whole ? 0 : effect.area == .oval ? 1 : 2,
            isOutside: effect.isOutside && effect.area != .whole && effect.kind != .magnify ? 1 : 0, sparesPerson: mask == nil ? 0 : 1,
            amount: Float(amount), dim: Float(effect.dim * presence), softness: Float(effect.softness), cell: Float(cell),
            zoom: Float(1 + (effect.magnification - 1) * presence), presence: Float(presence))
        encoder.setBytes(&uniforms, length: MemoryLayout<KadrEffectUniforms>.stride, index: 0)
        let result = try makeTexture(image.width, image.height)
        dispatch(.filmEffect, [image, soft, mask ?? image, result], size: result, encoder: encoder)
        return result
    }

    // MARK: Person mask

    private func personMask(frame: CVPixelBuffer?, geometry: SourceGeometry?, track: Int32, segment: Int, time: Double, isFinal: Bool, encoder: any MTLComputeCommandEncoder,
                            retained: inout [CVMetalTexture]) throws -> PersonMask? {
        let turn = geometry?.quarterTurn ?? 0
        func placed(_ texture: any MTLTexture) -> PersonMask {
            // Whether the mask lies like the stored frame or stands like the film shows in its shape.
            let frameIsWide = frame.map { CVPixelBufferGetWidth($0) > CVPixelBufferGetHeight($0) } ?? true
            let isUpright = turn != 0 && (texture.width > texture.height) != frameIsWide
            return PersonMask(texture: texture, map: isUpright ? geometry?.textureToDisplayed ?? .identity : .identity)
        }
        // The cutout and the text behind the speaker share one mask.
        if freshMattes.contains(track), let ready = mattes[track] { return placed(ready.texture) }
        guard let frame, let mask = segmenter.mask(for: frame, track: track, quarterTurn: turn, isAccurate: isFinal),
              let reference = context.texture(from: mask, format: .r8Unorm),
              let current = CVMetalTextureGetTexture(reference) else { return nil }
        retained.append(reference)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r16Float, width: current.width, height: current.height, mipmapped: false)
        descriptor.usage = [.shaderRead, .shaderWrite]
        descriptor.storageMode = .private
        guard let result = context.device.makeTexture(descriptor: descriptor) else { return nil }
        // The history is only valid within one shot and without seeking.
        let previous = mattes[track]
        let isContinuous = previous.map { $0.segment == segment && time > $0.time && time - $0.time < 0.2 } ?? false
        var k: Float = isContinuous ? 0.62 : 1
        encoder.setBytes(&k, length: MemoryLayout<Float>.stride, index: 0)
        dispatch(.matteTemporal, [current, previous?.texture ?? current, result], size: result, encoder: encoder)
        mattes[track] = (result, segment, time)
        freshMattes.insert(track)
        return placed(result)
    }

    /// - Parameter maskUV: canvas or insert uv to source uv
    private func cutOut(_ image: any MTLTexture, _ cutout: Cutout, mask: (any MTLTexture)?, maskUV: Affine2D,
                        encoder: any MTLComputeCommandEncoder) throws -> any MTLTexture {
        // Nobody found: the whole picture stays instead of disappearing.
        if cutout.mode == .person, mask == nil { return image }
        let result = try makeTexture(image.width, image.height)
        var uniforms = KadrCutoutUniforms(
            maskMatrix: SIMD4(Float(maskUV.a), Float(maskUV.b), Float(maskUV.c), Float(maskUV.d)), maskOffset: SIMD2(Float(maskUV.tx), Float(maskUV.ty)),
            key: SIMD3(Float(cutout.key.red), Float(cutout.key.green), Float(cutout.key.blue)), tolerance: Float(cutout.tolerance),
            softness: Float(cutout.softness), edge: Float(cutout.edge), mode: cutout.mode == .person ? 1 : 2)
        encoder.setBytes(&uniforms, length: MemoryLayout<KadrCutoutUniforms>.stride, index: 0)
        dispatch(.cutoutMatte, [image, mask ?? image, result], size: result, encoder: encoder)
        return result
    }

    /// Fills everything the picture leaves open.
    private func placed(_ image: any MTLTexture, over segment: RenderSnapshot.Segment, frame: CVPixelBuffer, uv: Affine2D, aspect: Double,
                        encoder: any MTLComputeCommandEncoder, retained: inout [CVMetalTexture]) throws -> any MTLTexture {
        let backdrop = segment.backdrop
        var behind: (any MTLTexture)?
        var dim: Float = 1
        if backdrop.style == .blur {
            // An eighth of the size: the blur hides it, and wide radii cost little.
            var small = try makeTexture(max(16, image.width / 8), max(16, image.height / 8))
            // Behind a cut-out figure the room stays where it was; behind a small picture a copy fills the canvas.
            let isRoom = segment.cutout.isActive && !segment.fitsWholeFrame
            let fill = isRoom ? uv : segment.geometry.textureTransform(aspect: aspect, fits: false, zoom: 1.15)
            try decode(frame, uv: fill, mirror: true, color: segment.color, isLog: segment.isLog, into: small, encoder: encoder, retained: &retained)
            for pass in [0.6, 1.2, 2.0] { small = try gaussian(small, radius: Float(pass * (0.3 + backdrop.blur * 2)) * Float(small.width) / 135, encoder: encoder) }
            behind = small
            dim = isRoom ? 1 : 0.7
        } else if backdrop.style == .picture, let url = segment.backdropURL, let picture = still(url)?.texture {
            let full = try makeTexture(image.width, image.height)
            let geometry = SourceGeometry(naturalWidth: Double(picture.width), naturalHeight: Double(picture.height))
            var uniforms = FrameColor.rgb.uniforms(uv: geometry.textureTransform(aspect: aspect, fits: false), mirror: true)
            encoder.setBytes(&uniforms, length: MemoryLayout<KadrDecodeUniforms>.stride, index: 0)
            dispatch(.decodeFrame, [picture, picture, full], size: full, encoder: encoder)
            behind = full
        }
        let result = try makeTexture(image.width, image.height)
        let color = backdrop.color
        var uniforms = KadrBackdropUniforms(color: SIMD4(Float(color.red), Float(color.green), Float(color.blue), 1), dim: dim, usesTexture: behind == nil ? 0 : 1)
        encoder.setBytes(&uniforms, length: MemoryLayout<KadrBackdropUniforms>.stride, index: 0)
        dispatch(.compositeBackdrop, [image, behind ?? image, result], size: result, encoder: encoder)
        return result
    }

    // MARK: Text

    private func composite(_ text: RenderSnapshot.Text, over image: any MTLTexture, time: Double, snapshot: RenderSnapshot,
                           mask: (any MTLTexture)?, maskUV: Affine2D, encoder: any MTLComputeCommandEncoder) throws -> any MTLTexture {
        let local = time - text.cue.start
        var placement = text.transform.value(at: local)
        var pose = ElementPose()
        text.loop.apply(local: local, duration: text.cue.end - text.cue.start, strength: 1, to: &pose)
        placement.x += pose.x
        placement.y += pose.y
        placement.scale *= pose.scale
        placement.rotation += pose.rotation
        placement.opacity *= pose.opacity
        // Captions make room for a title at the same place, unless they were put somewhere by hand.
        if text.cue.isTitle != true, !snapshot.titles.isEmpty, text.transform.base == .identity {
            placement.y += captionRenderer.evasion(of: text.cue, style: text.style, titles: snapshot.titles, at: time, canvasWidth: image.width, canvasHeight: image.height, aspect: snapshot.aspect)
        }
        let cue = text.countsUp ? text.cue.counting(local / min(1.6, (text.cue.end - text.cue.start) * 0.6)) : text.cue
        let pivot = text.style.pivot(in: snapshot.aspect)
        let undone = placement.matrix(aspect: Double(image.width) / Double(image.height), pivot: pivot).inverse
        // The end of the line stays on its object while the text moves.
        let aim = text.style.leader.map { leader -> CGPoint in let point = undone.apply(leader.x, leader.y); return CGPoint(x: point.x, y: point.y) }
        // Enlarged text is drawn larger instead of being stretched. One size for the whole movement.
        let detail = min(max(text.transform.largestScale, 1), 2)
        let drawn = (width: Int((Double(image.width) * detail).rounded()), height: Int((Double(image.height) * detail).rounded()))
        let extent = CGSize(width: drawn.width, height: drawn.height)
        guard let scene = captionRenderer.scene(cue: cue, style: text.style, time: time, canvas: extent, aspect: snapshot.aspect, motion: snapshot.motion.settings,
                                                enlargement: text.transform.largestScale, leaderPoint: aim) else { return image }
        // Canvas pixel -> 0...1 -> before the movement -> pixel of the drawn canvas
        let place = Affine2D.scale(1 / Double(image.width), 1 / Double(image.height)).then(undone).then(.scale(Double(drawn.width), Double(drawn.height)))
        var result = image
        func lay(_ ink: Ink, _ inkPlace: Affine2D, opacity: Double, shade: Float = 0) throws {
            guard let texture = texture(of: ink, id: text.cue.id) else { return }
            let target = try makeTexture(image.width, image.height)
            var uniforms = KadrTextUniforms(
                textMatrix: SIMD4(Float(inkPlace.a), Float(inkPlace.b), Float(inkPlace.c), Float(inkPlace.d)), textOffset: SIMD2(Float(inkPlace.tx), Float(inkPlace.ty)),
                opacity: Float(opacity), isBehindSpeaker: mask == nil ? 0 : 1,
                maskMatrix: SIMD4(Float(maskUV.a), Float(maskUV.b), Float(maskUV.c), Float(maskUV.d)),
                maskOffset: SIMD2(Float(maskUV.tx), Float(maskUV.ty)), shade: shade)
            encoder.setBytes(&uniforms, length: MemoryLayout<KadrTextUniforms>.stride, index: 0)
            dispatch(.compositeText, [result, texture, mask ?? image, target], size: target, encoder: encoder)
            result = target
        }
        for (patch, strength) in captionRenderer.patches(for: scene, at: time, shade: snapshot.shade) {
            try lay(.patch(patch), place.then(.translation(-patch.x, -patch.y)).then(.scale(patch.scale, patch.scale)), opacity: strength * placement.opacity, shade: patch.isLight ? -1 : 1)
        }
        try lay(.letters(scene), place.then(.translation(-Double(scene.x), -Double(scene.y))), opacity: placement.opacity)
        return result
    }

    /// Drawn only when something in it has changed since it was drawn last.
    private func texture(of ink: Ink, id: UUID) -> (any MTLTexture)? {
        if let index = written.lastIndex(where: { $0.ink == ink }) {
            var known = written.remove(at: index)
            known.frame = frameNumber
            written.append(known)
            return known.texture
        }
        let (width, height, format): (Int, Int, MTLPixelFormat) = switch ink {
        case .letters(let scene): (scene.width, scene.height, .bgra8Unorm)
        case .patch(let patch): (patch.width, patch.height, .rgba16Float)
        }
        // A moving text writes over its last picture, unless this frame has used it already.
        let old = written.firstIndex { $0.id == id && $0.frame != frameNumber && $0.texture.width == width && $0.texture.height == height && $0.texture.pixelFormat == format }
        if let old { flight.wait(for: written[old].frame) }
        guard let texture = old.map({ written.remove(at: $0).texture }) ?? RenderStore.texture(context.device, width, height, format: format) else { return nil }
        let region = MTLRegionMake2D(0, 0, width, height)
        switch ink {
        case .letters(let scene):
            guard let bitmap = captionRenderer.draw(scene) else { return nil }
            RenderMeter.shared.drewText()
            bitmap.data.withUnsafeBytes { bytes in
                guard let base = bytes.baseAddress else { return }
                texture.replace(region: region, mipmapLevel: 0, withBytes: base, bytesPerRow: bitmap.bytesPerRow)
            }
        case .patch(let patch):
            texture.replace(region: region, mipmapLevel: 0, withBytes: patch.pixels().map { Float16($0) }, bytesPerRow: width * 8)
        }
        written.append((ink, id, texture, frameNumber))
        if written.count > 16, let last = written.firstIndex(where: { $0.frame != frameNumber }) { written.remove(at: last) }
        return texture
    }

    // MARK: Inserts

    /// Resting place of an element on the canvas, and the size in which its content is made
    private static func contentPlace(of overlay: RenderSnapshot.Overlay, canvas: CGSize, insets: SafeInsets) -> (rect: CGRect, geometry: SourceGeometry, width: Int, height: Int)? {
        let (clip, source) = (overlay.clip, overlay.geometry.displayedSize)
        guard source.width > 0, source.height > 0 else { return nil }
        let rect = overlayRect(layout: clip.layout, scale: clip.frame.scale, sourceAspect: source.width / source.height, canvas: canvas, insets: insets)
        // Content is decoded at one size for the whole movement, so it is not resampled every frame.
        // Smaller ones as well: a large picture reduced in one step would shimmer.
        let detail = min(max(clip.transform.largestScale, 0.05), 2)
        var geometry = overlay.geometry
        // A page has the shape of the film, whatever it was when somebody wrote on it.
        if clip.writing?.board != nil { (geometry.naturalWidth, geometry.naturalHeight) = (rect.width, rect.height) }
        return (rect, geometry, max(2, Int((rect.width * detail).rounded(.up))), max(2, Int((rect.height * detail).rounded(.up))))
    }

    private func composite(_ overlay: RenderSnapshot.Overlay, over image: any MTLTexture, time: Double, snapshot: RenderSnapshot,
                           frameIndex: UInt32, encoder: any MTLComputeCommandEncoder, sourceFrame: (Int32) -> CVPixelBuffer?,
                           retained: inout [CVMetalTexture]) throws -> any MTLTexture {
        let clip = overlay.clip
        let canvas = CGSize(width: image.width, height: image.height)
        guard let place = Self.contentPlace(of: overlay, canvas: canvas, insets: snapshot.aspect.safeInsets) else { return image }
        let geometry = place.geometry
        var rect = place.rect
        let placement = clip.transform.value(at: time - clip.start)
        let content = try makeTexture(place.width, place.height)
        let uv = geometry.textureTransform(aspect: rect.width / rect.height, fits: false)
        var mask: (any MTLTexture)?
        var maskMap = Affine2D.identity
        if let trackID = overlay.trackID {
            guard let frame = sourceFrame(trackID) ?? lastFrames[trackID] else { return image }
            lastFrames[trackID] = frame
            try decode(frame, uv: uv, mirror: true, color: clip.color, isLog: overlay.isLog, into: content, encoder: encoder, retained: &retained)
            if clip.cutout.mode == .person {
                let person = try personMask(frame: frame, geometry: overlay.geometry, track: trackID, segment: clip.id.hashValue, time: time, isFinal: snapshot.isFinal, encoder: encoder, retained: &retained)
                mask = person?.texture
                maskMap = person?.map ?? .identity
            }
        } else if let url = overlay.imageURL, let texture = live.texture(of: clip, at: time, source: geometry, for: content, frame: frameNumber, settle: flight.wait(for:)) ?? clip.objectPicture(at: time).flatMap({ moving(url, $0) }) ?? still(url)?.texture {
            var uniforms = FrameColor.rgb.uniforms(uv: uv, mirror: true)
            uniforms.correct(clip.color)
            encoder.setBytes(&uniforms, length: MemoryLayout<KadrDecodeUniforms>.stride, index: 0)
            dispatch(.decodeFrame, [texture, texture, content], size: content, encoder: encoder)
            if clip.cutout.mode == .person, let buffer = object(url), let reference = context.texture(from: buffer, format: .r8Unorm) {
                retained.append(reference)
                mask = CVMetalTextureGetTexture(reference)
            }
        } else {
            return image
        }
        let figure = clip.cutout.isActive ? try cutOut(content, clip.cutout, mask: mask, maskUV: uv.then(maskMap), encoder: encoder) : content
        let graded = overlay.appliesLook ? try grade(figure, snapshot: snapshot, frameIndex: frameIndex, encoder: encoder, split: nil) : figure

        let isSplit = clip.layout.isSplit
        let isFullscreen = clip.layout == .fullscreen
        var pose = clip.motion.pose(local: time - clip.start, duration: clip.duration, spring: snapshot.motion.settings.spring.solver)
        if isSplit {
            let hidden = 1 - splitProgress(clip, time: time, snapshot: snapshot)
            if clip.layout == .splitSide { rect.origin.x += canvas.width / 2 * hidden } else { rect.origin.y += canvas.height / 2 * hidden }
            pose = ElementPose()
        }
        let scale = max(pose.scale * placement.scale, 0.0005)
        let scaled = rect.insetBy(dx: rect.width * (1 - scale) / 2, dy: rect.height * (1 - scale) / 2)
            .offsetBy(dx: (placement.x + pose.x) * canvas.width, dy: (placement.y + pose.y) * canvas.height)
        let angle = (placement.rotation + pose.rotation) * .pi / 180
        // Half of a frame of 1/30 s, like the streaks of the shots. An element that waits or loops stays sharp.
        func spot(_ moment: Double) -> CGPoint {
            let (place, step) = (clip.transform.value(at: moment - clip.start), clip.motion.pose(local: moment - clip.start, duration: clip.duration, spring: snapshot.motion.settings.spring.solver))
            return CGPoint(x: (place.x + step.x) * canvas.width, y: (place.y + step.y) * canvas.height)
        }
        var smear = SIMD2<Float>.zero
        if clip.layout == .framed, pose.reveal == .none {
            let (before, after) = (spot(max(time - 1.0 / 120, clip.start)), spot(min(time + 1.0 / 120, clip.end)))
            smear = SIMD2(Float(after.x - before.x), Float(after.y - before.y))
        }
        // A cut-out figure has no rectangle to round or to throw a shadow.
        let isFramed = !isSplit && !isFullscreen && !(clip.cutout.mode == .screen || mask != nil)
        var uniforms = KadrOverlayUniforms(
            rect: SIMD4(Float(scaled.minX), Float(scaled.minY), Float(scaled.width), Float(scaled.height)),
            cornerRadius: isFramed ? Float(clip.frame.cornerRadius * min(scaled.width, scaled.height)) : 0,
            shadow: isFramed ? Float(clip.frame.shadow) : 0,
            borderWidth: isFramed && clip.frame.hasBorder ? max(1, Float(min(canvas.width, canvas.height)) / 1080) : 0,
            opacity: Float(pose.opacity * placement.opacity), axis: SIMD2(Float(cos(angle)), Float(sin(angle))),
            isScreen: clip.blend == .screen ? 1 : clip.blend == .multiply ? 2 : 0, reveal: pose.reveal.rawValue, tint: tint(of: overlay), drawn: Float(pose.drawn), smear: smear, isFrosted: clip.isFrosted == true ? 1 : 0)
        encoder.setBytes(&uniforms, length: MemoryLayout<KadrOverlayUniforms>.stride, index: 0)
        // Count, then the colours as drawn, then their shifts
        var swaps = [SIMD4<Float>](repeating: .zero, count: 1 + 2 * ElementColors.limit)
        if clip.tint == nil, let colors = clip.colors, !colors.isPlain {
            let shifts = colors.shifts.prefix(ElementColors.limit)
            swaps[0].x = Float(shifts.count)
            for (index, shift) in shifts.enumerated() {
                swaps[1 + index] = SIMD4(Float(shift.from.l), Float(shift.from.a), Float(shift.from.b), 0)
                swaps[1 + ElementColors.limit + index] = SIMD4(Float(shift.by.l), Float(shift.by.a), Float(shift.by.b), 0)
            }
        }
        encoder.setBytes(&swaps, length: MemoryLayout<SIMD4<Float>>.stride * swaps.count, index: 1)
        let result = try makeTexture(image.width, image.height)
        let behind = clip.isFrosted == true ? try frosted(image, encoder: encoder) : image
        dispatch(.compositeOverlay, [image, graded, result, behind], size: result, encoder: encoder)
        return result
    }

    /// The film as it is seen through frosted glass
    private func frosted(_ image: any MTLTexture, encoder: any MTLComputeCommandEncoder) throws -> any MTLTexture {
        // A half, a quarter and an eighth of the size, each softened on its way, so that nothing shimmers.
        var small = image
        for part in [2, 4, 8] {
            for axis in [SIMD2<Float>(0.5, 0), SIMD2<Float>(0, 0.5)] {
                let next = try makeTexture(max(16, image.width / part), max(16, image.height / part))
                var axis = axis
                encoder.setBytes(&axis, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
                dispatch(.gaussianBlur, [small, next], size: next, encoder: encoder)
                small = next
            }
        }
        for pass in [0.5, 1.0] { small = try gaussian(small, radius: Float(pass) * 5 * Float(min(small.width, small.height)) / 135, encoder: encoder) }
        return small
    }

    private func tint(of overlay: RenderSnapshot.Overlay) -> SIMD4<Float> {
        guard let color = overlay.clip.tint else { return .zero }
        func linear(_ v: Double) -> Float { Float(v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)) }
        // A drawing that moves shows its moving pictures; its still one says what its main tone is.
        let tone = (overlay.clip.live?.tone).map { Float($0) } ?? overlay.imageURL.flatMap { still($0)?.tone } ?? 0.5
        return SIMD4(linear(color.red), linear(color.green), linear(color.blue), tone)
    }

    static func overlayRect(layout: OverlayLayout, scale: Double, sourceAspect: Double, canvas: CGSize, insets: SafeInsets) -> CGRect {
        let bounds = CGRect(origin: .zero, size: canvas)
        switch layout {
        case .fullscreen: return bounds
        case .splitSide: return CGRect(x: canvas.width / 2, y: 0, width: canvas.width / 2, height: canvas.height)
        case .splitStack: return CGRect(x: 0, y: canvas.height / 2, width: canvas.width, height: canvas.height / 2)
        case .framed:
            // Slightly above the centre, which leaves room for captions.
            let limit = CGSize(width: canvas.width * scale, height: canvas.height * min(scale, 0.62))
            let width = min(limit.width, limit.height * sourceAspect)
            let height = width / sourceAspect
            return CGRect(x: (canvas.width - width) / 2, y: max(canvas.height * 0.42 - height / 2, canvas.height * 0.06), width: width, height: height)
        default:
            let area = canvas.width * canvas.height * 0.075 * scale / 0.82
            let width = min((area * sourceAspect).squareRoot(), canvas.width * 0.45)
            let height = width / sourceAspect
            let isLeading = layout == .pipTopLeading || layout == .pipBottomLeading
            let isTop = layout == .pipTopLeading || layout == .pipTopTrailing
            return CGRect(x: isLeading ? canvas.width * insets.leading : canvas.width * (1 - insets.trailing) - width,
                          y: isTop ? canvas.height * insets.top : canvas.height * (1 - insets.bottom) - height,
                          width: width, height: height)
        }
    }

    /// Brightness (display values) that covers most of the opaque part of a picture.
    static func mainTone(_ data: [UInt8]) -> Float {
        var counts = [Int](repeating: 0, count: 32)
        for index in stride(from: 0, to: data.count - 3, by: 28) where data[index + 3] > 230 {
            let light = (Int(data[index + 2]) * 30 + Int(data[index + 1]) * 59 + Int(data[index]) * 11) / 100
            counts[min(light / 8, 31)] += 1
        }
        guard let best = counts.indices.max(by: { counts[$0] < counts[$1] }), counts[best] > 0 else { return 0.5 }
        // Pure white is the main tone itself and not something lighter, otherwise a white card could not be coloured.
        return best == 31 ? 1 : max((Float(best) + 0.5) / 32, 0.08)
    }

    static func pixels(of image: CGImage) -> [UInt8]? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var data = [UInt8](repeating: 0, count: image.width * 4 * image.height)
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let isDrawn = data.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space, bitmapInfo: info) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return isDrawn ? data : nil
    }

    // MARK: Pictures

    private func file(_ url: URL) -> RenderStore.File? {
        if let known = files[url] { return known }
        files[url] = RenderStore.File(url)
        return files[url]
    }

    /// Remembers that a frame had to wait for this one.
    private func expected(_ key: RenderStore.Key) { if !store.isReady(key) { RenderMeter.shared.waited() } }

    private func still(_ url: URL) -> RenderStore.Still? {
        guard let file = file(url) else { return nil }
        expected(.still(file))
        return store.still(file)
    }

    private func moving(_ url: URL, _ number: Int) -> (any MTLTexture)? {
        guard let file = file(url) else { return nil }
        expected(.picture(file, number))
        return store.picture(file, number)
    }

    private func object(_ url: URL) -> CVPixelBuffer? {
        guard let file = file(url) else { return nil }
        expected(.object(file))
        return store.object(file)
    }

    /// Handwriting is written once in the background, in the size in which it will be shown.
    private func prepareInk(_ overlay: RenderSnapshot.Overlay, _ snapshot: RenderSnapshot, _ canvas: CGSize) {
        guard let ink = overlay.clip.writing, let place = Self.contentPlace(of: overlay, canvas: canvas, insets: snapshot.aspect.safeInsets) else { return }
        let size = LiveTextures.size(of: overlay.clip, source: place.geometry, for: (place.width, place.height))
        let sheet = Sheet(ink: ink, width: size.width, height: size.height)
        guard sheets[overlay.clip.id] != sheet else { return }
        sheets[overlay.clip.id] = sheet
        InkStops.shared.prepare(ink, size.width, size.height)
    }

    /// Has the pictures of the next three seconds read in the background, so that no frame waits for a file.
    private func prepare(_ snapshot: RenderSnapshot, at time: Double, for canvas: CGSize) {
        guard !snapshot.showsOriginal else { return }
        for overlay in snapshot.overlays where overlay.clip.writing != nil && overlay.clip.start < time + 3 && overlay.clip.end > time { prepareInk(overlay, snapshot, canvas) }
        var (keys, moving): ([RenderStore.Key], [RenderStore.Key]) = ([], [])
        let coming = snapshot.overlays.filter { $0.imageURL != nil && $0.clip.writing == nil && $0.clip.start < time + 3 && $0.clip.end > time }.sorted { $0.clip.start < $1.clip.start }
        for overlay in coming.prefix(8) {
            guard let file = overlay.imageURL.flatMap(file) else { continue }
            let clip = overlay.clip
            let first = max(time, clip.start)
            if clip.objectPicture(at: first) == nil || clip.tint != nil { keys.append(.still(file)) }
            if clip.cutout.mode == .person { keys.append(.object(file)) }
            for step in 0..<10 {
                guard moving.count < 24, let number = clip.objectPicture(at: first + Double(step) / 30) else { break }
                if !moving.contains(.picture(file, number)) { moving.append(.picture(file, number)) }
            }
        }
        for segment in snapshot.segments where segment.backdrop.style == .picture && segment.timeline.start < time + 3 && segment.timeline.end > time {
            if let file = segment.backdropURL.flatMap(file) { keys.append(.still(file)) }
        }
        keys += moving
        guard keys != prepared else { return }
        prepared = keys
        store.prepare(keys)
    }
}

/// Colour description of a decoded frame: iPhone 13 SDR (Rec.709 or P3) and Dolby Vision (HLG, Rec.2020).
struct FrameColor {
    private enum Layout { case rgb, video8, full8, video10, full10 }
    private var layout: Layout
    private var kr = 0.2126
    private var kb = 0.0722
    private var transfer: UInt32 = 0
    private var toRec709 = matrix_identity_float3x3

    static let rgb = FrameColor(layout: .rgb)
    private init(layout: Layout) { self.layout = layout }

    init(buffer: CVPixelBuffer, isLog: Bool = false) {
        switch CVPixelBufferGetPixelFormatType(buffer) {
        case kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange: layout = .video8
        case kCVPixelFormatType_420YpCbCr8BiPlanarFullRange: layout = .full8
        case kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange: layout = .video10
        case kCVPixelFormatType_420YpCbCr10BiPlanarFullRange: layout = .full10
        default: layout = .rgb
        }
        func attachment(_ key: CFString) -> String? { CVBufferCopyAttachment(buffer, key, nil) as? String }
        switch attachment(kCVImageBufferYCbCrMatrixKey) {
        case String(kCVImageBufferYCbCrMatrix_ITU_R_601_4): (kr, kb) = (0.299, 0.114)
        case String(kCVImageBufferYCbCrMatrix_ITU_R_2020): (kr, kb) = (0.2627, 0.0593)
        default: break
        }
        switch attachment(kCVImageBufferTransferFunctionKey) {
        case String(kCVImageBufferTransferFunction_ITU_R_2100_HLG): transfer = 1
        case String(kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ): transfer = 2
        default: break
        }
        if isLog { transfer = 3 }
        // Apple Log is always recorded in the colours of Rec.2020.
        switch isLog ? String(kCVImageBufferColorPrimaries_ITU_R_2020) : attachment(kCVImageBufferColorPrimariesKey) {
        case String(kCVImageBufferColorPrimaries_ITU_R_2020):
            toRec709 = simd_float3x3(rows: [SIMD3(1.660491, -0.587641, -0.072850), SIMD3(-0.124550, 1.132900, -0.008349),
                                            SIMD3(-0.018151, -0.100579, 1.118730)])
        case String(kCVImageBufferColorPrimaries_P3_D65):
            toRec709 = simd_float3x3(rows: [SIMD3(1.224940, -0.224940, 0), SIMD3(-0.042057, 1.042057, 0),
                                            SIMD3(-0.019638, -0.078636, 1.098274)])
        default: break
        }
    }

    var planeFormats: [MTLPixelFormat] {
        switch layout {
        case .rgb: [.bgra8Unorm]
        case .video8, .full8: [.r8Unorm, .rg8Unorm]
        case .video10, .full10: [.r16Unorm, .rg16Unorm]
        }
    }

    func uniforms(uv: Affine2D, mirror: Bool) -> KadrDecodeUniforms {
        // Code values as the texture unit returns them. 10-bit samples sit in the high bits of 16.
        let (black, white, center, chroma): (Double, Double, Double, Double) = switch layout {
        case .video8: (16.0 / 255, 235.0 / 255, 128.0 / 255, 224.0 / 255)
        case .full8: (0, 1, 128.0 / 255, 1)
        case .video10: (64 * 64 / 65535, 940 * 64 / 65535, 512 * 64 / 65535, 896 * 64 / 65535)
        case .full10: (0, 1023 * 64 / 65535, 512 * 64 / 65535, 1023 * 64 / 65535)
        case .rgb: (0, 1, 0, 1)
        }
        let y = 1 / (white - black)
        let c = 1 / chroma
        let kg = 1 - kr - kb
        let matrix = simd_float3x3(columns: (
            SIMD3(Float(y), Float(y), Float(y)),
            SIMD3(0, Float(-2 * kb * (1 - kb) / kg * c), Float(2 * (1 - kb) * c)),
            SIMD3(Float(2 * (1 - kr) * c), Float(-2 * kr * (1 - kr) / kg * c), 0)))
        var uniforms = KadrDecodeUniforms()
        uniforms.steadyMatrix = SIMD4(1, 0, 0, 1)
        uniforms.limits = SIMD4(0, 0, 1, 1)
        uniforms.uvMatrix = SIMD4(Float(uv.a), Float(uv.b), Float(uv.c), Float(uv.d))
        uniforms.uvOffset = SIMD2(Float(uv.tx), Float(uv.ty))
        uniforms.yuvToRGB = matrix
        uniforms.yuvOffset = SIMD3(Float(black), Float(center), Float(center))
        uniforms.toRec709 = toRec709
        uniforms.transfer = transfer
        uniforms.isRGB = layout == .rgb ? 1 : 0
        uniforms.mirrorEdges = mirror ? 1 : 0
        uniforms.opacity = 1
        return uniforms
    }
}

extension KadrDecodeUniforms {
    mutating func correct(_ color: ClipColor?) {
        guard let color, color != ClipColor() else { return }
        isCorrected = 1
        clipSaturation = Float(color.saturation)
        clipTones = SIMD2(Float(color.shadows), Float(color.highlights))
        correction = SIMD4(Float(color.exposure), Float(color.temperature), Float(color.tint), Float(color.contrast))
    }
}
