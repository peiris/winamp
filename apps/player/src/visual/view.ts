import { Gpu, Pipeline, type Canvas } from './gpu'
import { sceneLines, sceneShow, sceneValues, sceneWarp, scenes, waveCorners, waveInk } from './scenes'
import { corners, explain, soundSize, translate, type SkinVisualizer } from './shader'
import { SkinStage } from './stage'

export interface VisualHost {
  // 20 bands, the stronger of the two channels, 0 to 1.
  levels: ArrayLike<number>
  peaks?: ArrayLike<number>
  // 256 thin bands, left and right, 0 to 1.
  fine: [ArrayLike<number>, ArrayLike<number>]
  // 256 waveform samples, left and right, -1 to 1.
  sides: [ArrayLike<number>, ArrayLike<number>]
  // 512 samples, -1 to 1.
  wave: ArrayLike<number>
  // The newest samples at the full rate, left and right, at least 768. Without them the scenes draw "sides".
  samples?: [ArrayLike<number>, ArrayLike<number>]
  isPlaying: boolean
  // Seconds into the song and its length.
  position?: number
  duration?: number
  // The skin's "spectrum" colors from top to bottom as 0xRRGGBB. White without them.
  colors?: readonly number[]
  cover: ImageBitmap | HTMLImageElement | HTMLCanvasElement | null
  icon: ImageBitmap | HTMLImageElement | null
}

export type Visual = { scene: number } | { visual: SkinVisualizer }

export const sceneNames: string[] = scenes.map(scene => scene.name)
export const classics = async (): Promise<SkinVisualizer[]> => (await import('./classics')).classics

const widestCanvas = 1600
const widestScreen = 2560
// Trails fade once a frame, so a 120 Hz screen draws every second one, as the Mac app does.
const shortestFrame = 13

const keyOf = ({ points, shape, blend, layer, source }: SkinVisualizer) =>
  [points > 0 ? 'points' : '', shape, blend, layer, source].join(' ')
const average = (values: ArrayLike<number>, from: number, to: number) => {
  let sum = 0
  for (let i = from; i < to; i++) sum += values[i]
  return sum / (to - from)
}

interface SkinShader {
  picture: Pipeline
  show: Pipeline
  dots: Pipeline | null
  check(): boolean
}

let available: boolean | undefined

export class VisualView {
  static get isAvailable() {
    if (available === undefined) {
      const gl = document.createElement('canvas').getContext('webgl2')
      available = gl !== null
      gl?.getExtension('WEBGL_lose_context')?.loseContext()
    }
    return available
  }

  readonly canvas = document.createElement('canvas')
  // Called when the view moves on to another scene by itself, on a beat after 22 seconds.
  onScene: ((scene: number) => void) | null = null

  private gpu: Gpu | null = null
  private stage: SkinStage | null = null
  private warp: Pipeline | null = null
  private ink: Pipeline | null = null
  private look: Pipeline | null = null
  private corners: WebGLBuffer | null = null
  private canvases: Canvas[] = []
  private readonly shaders = new Map<string, SkinShader | null>()
  private readonly failures = new Map<string, string>()
  private readonly data = new Float32Array(soundSize * 4)

  private width = 16
  private height = 16
  private visual: SkinVisualizer | null = null
  private key = ''
  private isTold = false
  private drawnFor = 0
  private last = 0
  private time = Math.random() * 100
  private from = -1
  private to = -1
  private blend = 1
  private sceneAge = 0
  private bass = 0
  private mid = 0
  private treble = 0
  private average = 0.3
  private beat = 0

  constructor(
    private readonly host: () => VisualHost,
    private readonly onProblem: (message: string) => void,
  ) {
    this.canvas.addEventListener('webglcontextlost', this.lost)
    this.canvas.addEventListener('webglcontextrestored', this.start)
    this.start()
  }

  resize(width: number, height: number, ratio: number) {
    const scale = Math.min(ratio, 2, widestScreen / Math.max(1, width))
    this.width = Math.max(16, Math.round(width * scale))
    this.height = Math.max(16, Math.round(height * scale))
  }

  show(what: Visual) {
    if ('visual' in what) {
      const key = keyOf(what.visual)
      if (key !== this.key) this.drawnFor = 0
      if (what.visual !== this.visual) this.isTold = false
      this.visual = what.visual
      this.key = key
      this.load()
      return
    }
    this.visual = null
    this.key = ''
    const scene = ((what.scene % scenes.length) + scenes.length) % scenes.length
    if (scene === this.to) return
    this.from = this.to < 0 ? scene : this.to
    this.to = scene
    this.blend = this.from === scene ? 1 : 0
    this.sceneAge = 0
  }

  draw(now: number) {
    if (now >= this.last && now - this.last < shortestFrame) return
    const step = Math.min(0.05, Math.max(0.001, (now - this.last) / 1000))
    this.last = now
    if (!this.gpu || this.gpu.gl.isContextLost()) return
    const host = this.host()
    this.time += step
    this.sceneAge += step
    this.blend = Math.min(1, this.blend + step / 2.5)
    this.listen(host, step)
    if (this.visual) this.drawVisual(this.gpu, this.visual, host, step)
    else if (this.to >= 0) this.drawScene(this.gpu, host, step)
  }

  dispose() {
    this.canvas.removeEventListener('webglcontextlost', this.lost)
    this.canvas.removeEventListener('webglcontextrestored', this.start)
    this.gpu?.gl.getExtension('WEBGL_lose_context')?.loseContext()
    this.gpu = null
  }

  private start = () => {
    const gl = this.canvas.getContext('webgl2', { antialias: false, depth: true, stencil: false })
    if (!gl) return
    const gpu = new Gpu(gl)
    this.gpu = gpu
    this.stage = new SkinStage(gpu)
    this.warp = new Pipeline(gpu, corners, sceneWarp)
    this.ink = new Pipeline(gpu, waveCorners, waveInk)
    this.look = new Pipeline(gpu, corners, sceneShow)
    this.corners = gl.createBuffer()
    this.load()
  }
  private lost = (event: Event) => {
    event.preventDefault()
    this.gpu = null
    this.canvases = []
    this.shaders.clear()
    // The system resets the graphics processor when a shader never ends. Leave that one off from then on.
    if (this.visual && this.drawnFor > 0 && this.drawnFor < 5)
      this.fail(this.key, `${this.visual.file} takes too long to draw`)
    this.drawnFor = 0
  }

  private fail(key: string, message: string) {
    this.shaders.set(key, null)
    this.failures.set(key, message)
    this.tell()
  }
  private tell() {
    const message = this.failures.get(this.key)
    if (!message || this.isTold) return
    this.isTold = true
    this.onProblem(message)
  }

  // Compiles a visualizer that may be shown soon.
  ready(visual: SkinVisualizer) {
    const key = keyOf(visual)
    if (this.gpu && !this.failures.has(key)) this.compile(this.gpu, visual, key)
  }
  private load() {
    const { gpu, visual, key } = this
    if (!visual || !gpu) return null
    if (this.failures.has(key)) {
      this.tell()
      return null
    }
    return this.compile(gpu, visual, key)
  }
  private compile(gpu: Gpu, visual: SkinVisualizer, key: string) {
    const known = this.shaders.get(key)
    if (known) return known
    if (this.shaders.size > 20) {
      for (const shader of this.shaders.values())
        for (const one of [shader?.picture, shader?.show, shader?.dots]) one?.dispose()
      this.shaders.clear()
    }
    try {
      const code = translate(visual)
      const { file } = visual
      const pair = ([vertex, fragment]: typeof code.picture) => {
        const pipeline = new Pipeline(gpu, vertex.code, fragment.code)
        const check = () => pipeline.check((log, isVertex) => explain(file, log, (isVertex ? vertex : fragment).lines))
        return { pipeline, check }
      }
      const [picture, show, dots] = [pair(code.picture), pair(code.show), code.dots && pair(code.dots)]
      const checks = [picture, show, dots].flatMap(one => one ?? [])
      const shader: SkinShader = {
        picture: picture.pipeline,
        show: show.pipeline,
        dots: dots?.pipeline ?? null,
        check: () => checks.map(one => one.check()).every(Boolean),
      }
      this.shaders.set(key, shader)
      return shader
    } catch (error) {
      this.fail(key, (error as Error).message)
      return null
    }
  }

  private listen(host: VisualHost, step: number) {
    const { levels } = host
    this.bass = average(levels, 0, 4)
    this.mid = average(levels, 6, 12)
    this.treble = average(levels, 13, 20)
    this.average += (this.bass - this.average) * Math.min(1, step * 1.5)
    this.beat = Math.max(0, this.beat - step * 3)
    if (this.bass <= this.average * 1.12 + 0.02 || this.beat >= 0.3) return
    this.beat = 1
    if (this.sceneAge > 22 && host.isPlaying && !this.visual && this.to >= 0) {
      const scene = (this.to + 1 + Math.floor(Math.random() * (scenes.length - 1))) % scenes.length
      this.show({ scene })
      this.onScene?.(scene)
    }
  }

  private fit() {
    const { canvas, width, height } = this
    if (canvas.width !== width) canvas.width = width
    if (canvas.height !== height) canvas.height = height
    const shrink = Math.min(1, widestCanvas / width)
    return [Math.trunc(width * shrink), Math.max(1, Math.trunc(height * shrink))]
  }
  private aim({ gl }: Gpu, pipeline: Pipeline, target: Canvas | null, input: Canvas) {
    gl.bindFramebuffer(gl.FRAMEBUFFER, target?.frame ?? null)
    gl.viewport(0, 0, target?.width ?? this.width, target?.height ?? this.height)
    pipeline.use()
    gl.activeTexture(gl.TEXTURE0)
    gl.bindTexture(gl.TEXTURE_2D, input.texture)
    gl.uniform1f(pipeline.place('skinFlip'), target ? -1 : 1)
    gl.uniform1f(pipeline.place('skinTall'), target?.height ?? this.height)
  }

  private drawScene(gpu: Gpu, host: VisualHost, step: number) {
    const { gl } = gpu
    const { warp, ink, look, time, bass, mid, beat } = this
    if (!warp || !ink || !look) return
    try {
      if (![warp, ink, look].map(pipeline => pipeline.check(log => log)).every(Boolean)) return
    } catch (error) {
      this.warp = null
      this.onProblem('Visualizers can’t run in this browser: ' + (error as Error).message)
      return
    }
    const [wide, tall] = this.fit()
    if (this.canvases[0]?.width !== wide || this.canvases[0].height !== tall) {
      gpu.free(this.canvases)
      this.canvases = [0, 1].map(() => gpu.canvas(wide, tall))
    }
    const [old, fresh] = this.canvases
    const aspect = wide / tall
    const ease = this.blend * this.blend * (3 - 2 * this.blend)
    const [from, to] = [scenes[this.from], scenes[this.to]]
    const frame = new Float32Array([
      this.time,
      aspect,
      this.bass,
      this.mid,
      this.treble,
      ease,
      this.beat,
      step,
      ...sceneValues(from),
      ...sceneValues(to),
    ])
    gl.disable(gl.BLEND)
    gl.disable(gl.DEPTH_TEST)
    this.aim(gpu, warp, fresh, old)
    gl.uniform4fv(warp.place('frame'), frame)
    gl.drawArrays(gl.TRIANGLES, 0, 3)

    this.aim(gpu, ink, fresh, old)
    gl.enable(gl.BLEND)
    gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE, gl.ONE, gl.ZERO)
    gl.colorMask(true, true, true, false)
    gl.bindBuffer(gl.ARRAY_BUFFER, this.corners)
    gl.enableVertexAttribArray(0)
    gl.enableVertexAttribArray(1)
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 28, 0)
    gl.vertexAttribPointer(1, 4, gl.FLOAT, false, 28, 12)
    const strengths = from === to ? [[to, 1] as const] : [[from, 1 - ease] as const, [to, ease] as const]
    for (const [scene, strength] of strengths) {
      if (strength <= 0.01) continue
      for (const line of sceneLines(scene, host, { time, bass, mid, beat }, aspect, strength, 2 / tall)) {
        gl.bufferData(gl.ARRAY_BUFFER, line, gl.STREAM_DRAW)
        gl.drawArrays(gl.TRIANGLE_STRIP, 0, line.length / 7)
      }
    }
    gl.disableVertexAttribArray(0)
    gl.disableVertexAttribArray(1)
    gl.disable(gl.BLEND)
    gl.colorMask(true, true, true, true)

    this.aim(gpu, look, null, fresh)
    gl.uniform4fv(look.place('frame'), frame)
    gl.drawArrays(gl.TRIANGLES, 0, 3)
    this.canvases.reverse()
  }

  private measure(host: VisualHost, step: number, stage: SkinStage, visual: SkinVisualizer) {
    const { data } = this
    const [{ width, height }] = stage.canvases
    const { levels, wave } = host
    data.set([
      this.time,
      step,
      width / height,
      this.beat,
      this.bass,
      this.mid,
      this.treble,
      Math.min(1, average(levels, 0, 20) * 1.6),
      width,
      height,
      host.position ?? 0,
      host.duration ?? 0,
    ])
    const peaks = host.peaks ?? levels
    for (let i = 0; i < 20; i++) {
      data[12 + i] = levels[i]
      data[32 + i] = peaks[i]
    }
    for (let i = 0; i < 256; i++) data[52 + i] = wave[i * 2]
    const ramp = host.colors?.length ? host.colors : [0xffffff]
    for (let i = 0; i < 6; i++) {
      const color = ramp[Math.trunc((i * (ramp.length - 1)) / 5)]
      data.set(
        [(color >> 16) & 255, (color >> 8) & 255, color & 255, 255].map(part => part / 255),
        308 + i * 4,
      )
    }
    data.set([stage.newest, stage.hasCover ? 1 : 0, visual.points, 0], 332)
  }

  private drawVisual(gpu: Gpu, visual: SkinVisualizer, host: VisualHost, step: number) {
    const { gl } = gpu
    const { stage } = this
    const shader = this.load()
    if (!shader || !stage) return
    try {
      if (!shader.check()) return
    } catch (error) {
      this.fail(this.key, (error as Error).message)
      return
    }
    const [wide, tall] = this.fit()
    stage.prepare(visual, this.key, wide, tall)
    stage.listen(step, host)
    stage.bind(visual, host)
    this.measure(host, step, stage, visual)
    const [old, fresh] = stage.canvases
    const aim = (pipeline: Pipeline, target: Canvas | null, input: Canvas) => {
      this.aim(gpu, pipeline, target, input)
      gl.uniform4fv(pipeline.place('skinData'), this.data)
    }
    const fill = (pipeline: Pipeline, target: Canvas | null, input: Canvas) => {
      aim(pipeline, target, input)
      gl.drawArrays(gl.TRIANGLES, 0, 3)
    }
    const scatter = (target: Canvas | null, input: Canvas) => {
      if (!shader.dots) return
      aim(shader.dots, target, input)
      gl.colorMask(true, true, true, target === null)
      if (visual.blend === 'solid') {
        gl.enable(gl.DEPTH_TEST)
        gl.depthFunc(gl.LESS)
        gl.clearDepth(1)
        gl.clear(gl.DEPTH_BUFFER_BIT)
      } else {
        gl.enable(gl.BLEND)
        const under = visual.blend === 'add' ? gl.ONE : gl.ONE_MINUS_SRC_ALPHA
        gl.blendFuncSeparate(gl.SRC_ALPHA, under, gl.ONE, gl.ONE_MINUS_SRC_ALPHA)
      }
      gl.drawArrays({ points: gl.POINTS, lines: gl.LINES, triangles: gl.TRIANGLES }[visual.shape], 0, visual.points)
      gl.disable(gl.DEPTH_TEST)
      gl.disable(gl.BLEND)
      gl.colorMask(true, true, true, true)
    }
    gl.disable(gl.BLEND)
    gl.disable(gl.DEPTH_TEST)
    fill(shader.picture, fresh, old)
    if (visual.layer === 'canvas') scatter(fresh, old)
    fill(shader.show, null, fresh)
    if (visual.layer === 'screen') scatter(null, fresh)
    stage.canvases.reverse()
    this.drawnFor += step
  }
}
