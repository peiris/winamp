import type { Canvas, Gpu } from './gpu'
import { historyRate, historyRows, type SkinVisualizer } from './shader'
import type { VisualHost } from './view'

const detail = 256
const largest = 2048

type Picture = ImageBitmap | HTMLImageElement | HTMLCanvasElement

const sizeOf = (picture: Picture) =>
  'naturalWidth' in picture ? [picture.naturalWidth, picture.naturalHeight] : [picture.width, picture.height]

// What a skin's visualizer remembers and reads: the last frame, the sound so far and the pictures.
export class SkinStage {
  canvases: Canvas[] = []
  hasCover = false
  private readonly history: WebGLTexture
  private readonly blank: WebGLTexture
  private readonly pictures = new Map<Picture, WebGLTexture | null>()
  private readonly values = new Float32Array(detail * 4)
  private cover: Picture | null = null
  private icon: Picture | null = null
  private shown = ''
  private row = 0
  private wait = 0

  constructor(private readonly gpu: Gpu) {
    const { gl } = gpu
    this.blank = gpu.texture(gl.CLAMP_TO_EDGE, gl.CLAMP_TO_EDGE)
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(4))
    this.history = gpu.texture(gl.MIRRORED_REPEAT, gl.REPEAT)
    gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA16F, detail, historyRows)
  }

  get newest() {
    return this.row + this.wait * historyRate
  }

  prepare(visual: SkinVisualizer, key: string, width: number, height: number) {
    const [first] = this.canvases
    if (first?.width === width && first.height === height && this.shown === key) return
    this.gpu.free(this.canvases)
    this.canvases = [0, 1].map(() => this.gpu.canvas(width, height, visual.points > 0))
    this.shown = key
  }

  listen(step: number, host: VisualHost) {
    const { gl } = this.gpu
    this.wait += step
    while (this.wait >= 1 / historyRate) {
      this.wait -= 1 / historyRate
      this.row = (this.row + 1) % historyRows
      const { fine, sides } = host
      for (let i = 0; i < detail; i++) {
        this.values[i * 4] = fine[0][i]
        this.values[i * 4 + 1] = fine[1][i]
        this.values[i * 4 + 2] = sides[0][i]
        this.values[i * 4 + 3] = sides[1][i]
      }
      gl.activeTexture(gl.TEXTURE0)
      gl.bindTexture(gl.TEXTURE_2D, this.history)
      gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, this.row, detail, 1, gl.RGBA, gl.FLOAT, this.values)
    }
  }

  bind(visual: SkinVisualizer, host: VisualHost) {
    const { gl } = this.gpu
    if (host.cover !== this.cover) this.forget(this.cover)
    if (host.icon !== this.icon) this.forget(this.icon)
    this.cover = host.cover
    this.icon = host.icon
    const cover = this.cover && this.picture(this.cover)
    this.hasCover = Boolean(cover)
    const textures = [
      this.history,
      cover ?? (this.icon && this.picture(this.icon)) ?? this.blank,
      ...[0, 1, 2, 3].map(i => (visual.images[i] && this.picture(visual.images[i])) ?? this.blank),
    ]
    textures.forEach((texture, i) => {
      gl.activeTexture(gl.TEXTURE1 + i)
      gl.bindTexture(gl.TEXTURE_2D, texture)
    })
    for (const picture of this.pictures.keys()) {
      if (picture !== this.cover && picture !== this.icon && !visual.images.includes(picture as ImageBitmap))
        this.forget(picture)
    }
  }
  private forget(picture: Picture | null) {
    if (!picture) return
    const texture = this.pictures.get(picture)
    if (texture) this.gpu.gl.deleteTexture(texture)
    this.pictures.delete(picture)
  }

  private picture(picture: Picture) {
    const known = this.pictures.get(picture)
    if (known !== undefined) return known
    const [wide, tall] = sizeOf(picture)
    if (!wide || !tall) return null
    const { gl } = this.gpu
    const shrink = Math.min(1, largest / Math.max(wide, tall))
    const canvas = document.createElement('canvas')
    canvas.width = Math.max(1, Math.trunc(wide * shrink))
    canvas.height = Math.max(1, Math.trunc(tall * shrink))
    const texture = this.gpu.texture(gl.MIRRORED_REPEAT, gl.MIRRORED_REPEAT)
    let made: WebGLTexture | null = texture
    try {
      const context = canvas.getContext('2d')!
      context.imageSmoothingQuality = 'high'
      context.drawImage(picture, 0, 0, canvas.width, canvas.height)
      gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true)
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, canvas)
    } catch {
      gl.deleteTexture(texture)
      made = null
    }
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false)
    this.pictures.set(picture, made)
    return made
  }
}
