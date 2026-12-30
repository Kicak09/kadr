// Plays the tape of the shared renderer on the graphics processor. The steps are listed in Shims/Metal.swift.

const KERNELS = ['decodeFrame', 'gaussianBlur', 'encodeOutput', 'motionBlur', 'transitionBlend', 'extractGlow', 'filmGrade', 'cutoutMatte', 'compositeBackdrop', 'matteTemporal', 'compositeText', 'compositeOverlay', 'filmEffect'];
const FORMATS = { 1: ['bgra8unorm', 4], 2: ['rgba16float', 8], 3: ['r16float', 2], 4: ['r8unorm', 1], 5: ['rg8unorm', 2], 6: ['r16unorm', 2], 7: ['rg16unorm', 4] };
/** Sizes of the structures in the shaders, in the order of the kernels; a shorter buffer is filled with zeros. */
const SIZES = [[256], [16], [16, 16, 16], [16], [32], [176], [176, 128], [64], [32], [16], [64], [96, 272], [96]];
const SAMPLED = 4 | 2 | 16 | 1; // sampled, copied to, drawn to, copied from

export class GPU {
  static async open(source, onLoss = () => {}) {
    const adapter = await navigator.gpu?.requestAdapter({ powerPreference: 'high-performance' });
    if (!adapter) throw new Error('Karta graficzna tego komputera nie obsługuje WebGPU. Zaktualizuj jej sterownik.');
    // The models that look at pictures work on the same device and need more than the least every card has to offer.
    const requiredLimits = { maxBufferSize: Math.min(adapter.limits.maxBufferSize, 1 << 30) };
    for (const name of ['maxTextureDimension2D', 'maxStorageBufferBindingSize', 'maxComputeWorkgroupStorageSize', 'maxComputeInvocationsPerWorkgroup', 'maxComputeWorkgroupSizeX', 'maxComputeWorkgroupSizeY', 'maxComputeWorkgroupSizeZ', 'maxStorageBuffersPerShaderStage']) requiredLimits[name] = adapter.limits[name];
    const device = await adapter.requestDevice({ requiredLimits, requiredFeatures: ['shader-f16', 'subgroups'].filter((name) => adapter.features.has(name)) });
    const gpu = new GPU();
    Object.assign(gpu, { device, name: [adapter.info?.vendor, adapter.info?.description || adapter.info?.architecture].filter(Boolean).join(' '), textures: new Map(), frames: new Map(), pool: new Map(), errors: [] });
    device.lost.then((info) => { onLoss(info.message); });
    device.onuncapturederror = ({ error }) => { if (gpu.errors.length < 20) { gpu.errors.push(error.message); console.error('GPU: ' + error.message); } };
    const module = device.createShaderModule({ code: source });
    const problems = (await module.getCompilationInfo()).messages.filter((message) => message.type === 'error');
    if (problems.length) throw new Error(problems.map((message) => `shaders.wgsl:${message.lineNum}: ${message.message}`).join('\n'));
    gpu.kernels = await Promise.all(KERNELS.map((entryPoint) => device.createComputePipelineAsync({ layout: 'auto', compute: { module, entryPoint } })));
    gpu.shows = await Promise.all(['bgra8unorm', 'rgba8unorm'].map((format) => device.createRenderPipelineAsync({ layout: 'auto', vertex: { module, entryPoint: 'previewVertex' }, fragment: { module, entryPoint: 'previewFragment', targets: [{ format }] }, primitive: { topology: 'triangle-strip' } })));
    gpu.smooth = device.createSampler({ magFilter: 'linear', minFilter: 'linear' });
    gpu.empty = device.createTexture({ size: [1, 1], format: 'rgba16float', usage: 4 | 8 });
    gpu.emptyCube = device.createTexture({ size: [1, 1, 1], dimension: '3d', format: 'rgba16float', usage: 4 });
    // Which places of a kernel hold what
    gpu.places = [[0, 1, 5, 8], [0, 5, 8], [0, 5, 6, 7], [0, 5, 8], [0, 1, 5, 8], [0, 5, 8], [0, 1, 2, 3, 5, 6, 8], [0, 1, 5, 8], [0, 1, 5, 8], [0, 1, 5, 8], [0, 1, 2, 5, 8], [0, 1, 3, 5, 6, 8], [0, 1, 2, 5, 8]];
    gpu.outputs = [[2], [1], [1], [1], [2], [1, 2], [4], [2], [2], [2], [3], [2], [3]];
    return gpu;
  }

  // MARK: Textures

  make(width, height, format, usage, depth = 1) {
    const key = [width, height, depth, format, usage].join();
    const texture = this.pool.get(key)?.pop() ?? this.device.createTexture({ size: [width, height, depth], dimension: depth > 1 ? '3d' : '2d', format, usage });
    texture.key = key;
    return texture;
  }
  /** Keeps a few of every kind for the next frame. */
  recycle(texture) {
    const list = this.pool.get(texture.key) ?? [];
    this.pool.set(texture.key, list);
    if (list.length < 6) list.push(texture); else texture.destroy();
  }
  purge() { for (const list of this.pool.values()) for (const texture of list) texture.destroy(); this.pool.clear(); }

  /** A decoded frame or picture; the shared code asks for it by its number. */
  addFrame(id, source, width, height) {
    const texture = this.make(width, height, 'rgba8unorm', SAMPLED);
    if (source instanceof Uint8Array) this.device.queue.writeTexture({ texture }, source, { bytesPerRow: width * 4 }, [width, height]);
    else this.device.queue.copyExternalImageToTexture({ source }, { texture, premultipliedAlpha: true, colorSpace: 'srgb' }, [width, height]);
    this.frames.set(id, texture);
  }
  /** The shared code writes into this one. */
  addOutput(id, width, height) {
    const texture = this.make(width, height, 'rgba8unorm', 4 | 8 | 1);
    this.frames.set(id, texture);
    return texture;
  }
  dropFrame(id) { const texture = this.frames.get(id); if (texture) { this.frames.delete(id); this.recycle(texture); } }

  // MARK: Tape

  play({ words, bytes }) {
    const { device } = this, { queue } = device;
    // Every structure gets a place of its own at a step of 256 bytes.
    const jobs = [];
    let length = 0;
    for (let at = 0; at < words.length;) {
      const kind = words[at];
      if (kind === 4) {
        const kernel = words[at + 1], places = [];
        SIZES[kernel].forEach((size, index) => { places.push(length); length += Math.ceil(size / 256) * 256; });
        jobs.push(places);
      }
      at += [0, 7, 3, 10, 15, 4, 2][kind];
    }
    let buffer = null;
    if (length) {
      const data = new Uint8Array(length);
      let job = 0;
      for (let at = 0; at < words.length;) {
        const kind = words[at];
        if (kind === 4) {
          const kernel = words[at + 1], places = jobs[job++];
          SIZES[kernel].forEach((size, index) => { const from = words[at + 9 + index * 2], count = words[at + 10 + index * 2]; data.set(bytes.subarray(from, from + Math.min(size, count)), places[index]); });
        }
        at += [0, 7, 3, 10, 15, 4, 2][kind];
      }
      buffer = this.space(length);
      queue.writeBuffer(buffer, 0, data);
    }
    let encoder = null, pass = null, job = 0;
    const submit = () => { if (encoder) { pass.end(); queue.submit([encoder.finish()]); encoder = pass = null; } };
    const old = [];
    for (let at = 0; at < words.length;) {
      const kind = words[at];
      if (kind === 1) {
        const [id, width, height, depth, format] = words.subarray(at + 1, at + 6);
        const isStorage = format === 2 && depth === 1;
        // Half numbers of one channel cannot be written by a kernel.
        const name = format === 3 ? 'rgba16float' : FORMATS[format][0];
        this.textures.set(id, { texture: this.make(width, height, name, 4 | 2 | 1 | (isStorage || format === 3 ? 8 : 0), depth), format });
      } else if (kind === 2) {
        const entry = this.textures.get(words[at + 1]);
        this.textures.delete(words[at + 1]);
        if (entry && words[at + 2]) old.push(entry.texture);
      } else if (kind === 3) {
        const [id, x, y, z, width, height, depth, row, from] = words.subarray(at + 1, at + 10), entry = this.textures.get(id);
        submit();
        if (entry) queue.writeTexture({ texture: entry.texture, origin: [x, y, z] }, bytes.subarray(from, from + row * height * depth), { bytesPerRow: row, rowsPerImage: height }, [width, height, depth]);
      } else if (kind === 4) {
        const kernel = words[at + 1], places = jobs[job++];
        encoder ??= device.createCommandEncoder();
        pass ??= encoder.beginComputePass();
        const entries = [];
        for (const place of this.places[kernel]) {
          if (place === 8) entries.push({ binding: 8, resource: this.smooth });
          else if (place >= 5) entries.push({ binding: place, resource: { buffer, offset: places[place - 5], size: SIZES[kernel][place - 5] } });
          else entries.push({ binding: place, resource: this.view(this.textures.get(words[at + 4 + place])?.texture ?? (kernel === 6 && place === 3 ? this.emptyCube : this.empty)) });
        }
        for (const place of this.outputs[kernel]) entries.push({ binding: place, resource: this.view(this.textures.get(words[at + 4 + place])?.texture ?? this.empty) });
        pass.setPipeline(this.kernels[kernel]);
        pass.setBindGroup(0, device.createBindGroup({ layout: this.kernels[kernel].getBindGroupLayout(0), entries }));
        pass.dispatchWorkgroups(Math.ceil(words[at + 2] / 8), Math.ceil(words[at + 3] / 8));
      } else if (kind === 5) {
        const texture = this.frames.get(words[at + 2]);
        if (texture) this.textures.set(words[at + 1], { texture, format: 1 });
      } else if (kind === 6) {
        const texture = this.frames.get(words[at + 1]);
        if (texture) { this.frames.delete(words[at + 1]); old.push(texture); }
      } else throw new Error(`Unknown step ${kind} on the tape`);
      at += [0, 7, 3, 10, 15, 4, 2][kind];
    }
    submit();
    // Only now: a picture that was dropped may still have been used further up on the same tape.
    for (const texture of old) this.recycle(texture);
  }

  view(texture) { return (texture.whole ??= texture.createView()); }

  /** Room for the structures of one tape. It is used again as soon as the processor is done with it: writes are queued in order. */
  space(length) {
    if (!this.uniforms || this.uniforms.size < length) {
      this.uniforms?.destroy();
      this.uniforms = this.device.createBuffer({ size: Math.max(65_536, length * 2), usage: 64 | 8 });
    }
    return this.uniforms;
  }

  // MARK: Results

  /** Shows a finished picture on a canvas. */
  show(texture, context, format) {
    const { device } = this, pipeline = this.shows[format === 'bgra8unorm' ? 0 : 1];
    if (!this.whole) { this.whole = device.createBuffer({ size: 16, usage: 64 | 8 }); device.queue.writeBuffer(this.whole, 0, new Float32Array([1, 1, 0, 0])); }
    const encoder = device.createCommandEncoder(), pass = encoder.beginRenderPass({ colorAttachments: [{ view: context.getCurrentTexture().createView(), loadOp: 'clear', storeOp: 'store', clearValue: [0, 0, 0, 1] }] });
    pass.setPipeline(pipeline);
    pass.setBindGroup(0, device.createBindGroup({ layout: pipeline.getBindGroupLayout(0), entries: [{ binding: 0, resource: this.view(texture) }, { binding: 5, resource: { buffer: this.whole } }, { binding: 8, resource: this.smooth }] }));
    pass.draw(4);
    pass.end();
    device.queue.submit([encoder.finish()]);
  }

  /** Pixels of a finished picture as RGBA */
  async read(texture) {
    const { device } = this, { width, height } = texture, row = Math.ceil(width * 4 / 256) * 256;
    const buffer = device.createBuffer({ size: row * height, usage: 1 | 8 }), encoder = device.createCommandEncoder();
    encoder.copyTextureToBuffer({ texture }, { buffer, bytesPerRow: row }, [width, height]);
    device.queue.submit([encoder.finish()]);
    await buffer.mapAsync(1);
    const data = new Uint8Array(buffer.getMappedRange()), result = row === width * 4 ? data.slice(0, row * height) : new Uint8Array(width * height * 4);
    if (row !== width * 4) for (let y = 0; y < height; y++) result.set(data.subarray(y * row, y * row + width * 4), y * width * 4);
    buffer.destroy();
    return result;
  }
}
