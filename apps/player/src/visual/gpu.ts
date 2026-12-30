export interface Canvas {
  texture: WebGLTexture
  frame: WebGLFramebuffer
  depth: WebGLRenderbuffer | null
  width: number
  height: number
}

export class Pipeline {
  private readonly program: WebGLProgram
  private readonly shaders: WebGLShader[]
  private readonly places = new Map<string, WebGLUniformLocation | null>()
  private isReady = false
  private hasWaited = false

  constructor(
    private readonly gpu: Gpu,
    vertex: string,
    fragment: string,
  ) {
    const { gl } = gpu
    this.program = gl.createProgram()!
    this.shaders = [[gl.VERTEX_SHADER, vertex] as const, [gl.FRAGMENT_SHADER, fragment] as const].map(
      ([kind, code]) => {
        const shader = gl.createShader(kind)!
        gl.shaderSource(shader, code)
        gl.compileShader(shader)
        gl.attachShader(this.program, shader)
        return shader
      },
    )
    gl.linkProgram(this.program)
  }

  // Asking for the result too early makes the page wait for the compiler.
  check(explain: (log: string, isVertex: boolean) => string) {
    if (this.isReady) return true
    const { gl, parallel } = this.gpu
    if (parallel) {
      if (!gl.getProgramParameter(this.program, parallel.COMPLETION_STATUS_KHR)) return false
    } else if (!this.hasWaited) {
      this.hasWaited = true
      return false
    }
    if (!gl.getProgramParameter(this.program, gl.LINK_STATUS)) {
      if (gl.isContextLost()) return false
      const failed = this.shaders.findIndex(shader => !gl.getShaderParameter(shader, gl.COMPILE_STATUS))
      const log = failed < 0 ? gl.getProgramInfoLog(this.program) : gl.getShaderInfoLog(this.shaders[failed])
      throw new Error(explain(log ?? '', failed === 0))
    }
    for (const shader of this.shaders) gl.deleteShader(shader)
    this.isReady = true
    gl.useProgram(this.program)
    for (let i = 0; i < 7; i++) gl.uniform1i(this.place(`skinT${i}`), i)
    return true
  }

  use() {
    this.gpu.gl.useProgram(this.program)
  }
  place(name: string) {
    let place = this.places.get(name)
    if (place === undefined) this.places.set(name, (place = this.gpu.gl.getUniformLocation(this.program, name)))
    return place
  }
  dispose() {
    this.gpu.gl.deleteProgram(this.program)
  }
}

export class Gpu {
  readonly parallel: KHR_parallel_shader_compile | null
  readonly hasFloats: boolean

  constructor(readonly gl: WebGL2RenderingContext) {
    this.parallel = gl.getExtension('KHR_parallel_shader_compile')
    // Safari on iPhone may have only the second one.
    const allowed = gl.getExtension('EXT_color_buffer_float') ?? gl.getExtension('EXT_color_buffer_half_float')
    this.hasFloats = allowed !== null && this.canDrawFloats()
    gl.disable(gl.DITHER)
    gl.bindVertexArray(gl.createVertexArray())
  }

  private canDrawFloats() {
    const { gl } = this
    const texture = this.texture(gl.CLAMP_TO_EDGE, gl.CLAMP_TO_EDGE)
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, 4, 4, 0, gl.RGBA, gl.HALF_FLOAT, null)
    const frame = gl.createFramebuffer()
    gl.bindFramebuffer(gl.FRAMEBUFFER, frame)
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texture, 0)
    const works = gl.checkFramebufferStatus(gl.FRAMEBUFFER) === gl.FRAMEBUFFER_COMPLETE
    gl.bindFramebuffer(gl.FRAMEBUFFER, null)
    gl.deleteFramebuffer(frame)
    gl.deleteTexture(texture)
    return works
  }

  texture(across: number, down: number) {
    const { gl } = this
    const texture = gl.createTexture()!
    gl.activeTexture(gl.TEXTURE0)
    gl.bindTexture(gl.TEXTURE_2D, texture)
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, across)
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, down)
    return texture
  }

  canvas(width: number, height: number, hasDepth = false): Canvas {
    const { gl } = this
    const texture = this.texture(gl.MIRRORED_REPEAT, gl.MIRRORED_REPEAT)
    if (this.hasFloats) gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, width, height, 0, gl.RGBA, gl.HALF_FLOAT, null)
    else gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, width, height, 0, gl.RGBA, gl.UNSIGNED_BYTE, null)
    const frame = gl.createFramebuffer()!
    gl.bindFramebuffer(gl.FRAMEBUFFER, frame)
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texture, 0)
    const depth = hasDepth ? gl.createRenderbuffer() : null
    if (depth) {
      gl.bindRenderbuffer(gl.RENDERBUFFER, depth)
      gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT24, width, height)
      gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, depth)
    }
    gl.clearColor(0, 0, 0, 0)
    gl.clear(gl.COLOR_BUFFER_BIT)
    return { texture, frame, depth, width, height }
  }
  free(canvases: Canvas[]) {
    for (const { texture, frame, depth } of canvases) {
      this.gl.deleteFramebuffer(frame)
      this.gl.deleteTexture(texture)
      this.gl.deleteRenderbuffer(depth)
    }
  }
}
