import { deviceRect, drawing } from './gfx'
import { pt, rect, type Edges, type P, type R } from './geometry'
import { painting } from './painting'

export interface Drawn {
  name: string
  width: number
  height: number
  state: string
  rect: R
}

export interface Press {
  p: P
  screen: P
  clicks: number
  shift: boolean
  ctrl: boolean
  alt: boolean
  meta: boolean
}

const noEdges: Edges = { top: 0, right: 0, bottom: 0, left: 0 }

// One canvas that redraws only what changed.
export abstract class View {
  readonly canvas = document.createElement('canvas')
  private readonly context = this.canvas.getContext('2d')!
  w = 0
  h = 0
  zoom = 1
  margins = noEdges
  drawings: Drawn[] = []
  private damage: R | null = null
  private isStale = true
  protected isWhole = true

  protected abstract render(): void

  get scale() {
    return this.zoom * devicePixelRatio
  }
  get bounds() {
    const m = this.margins
    return rect(-m.left, -m.top, this.w + m.left + m.right, this.h + m.top + m.bottom)
  }
  get content() {
    return rect(0, 0, this.w, this.h)
  }
  fit(w: number, h: number, zoom: number, margins = noEdges) {
    this.w = w
    this.h = h
    this.zoom = zoom
    this.margins = margins
    const { bounds, scale } = this
    const width = Math.max(1, Math.round(bounds.w * scale))
    const height = Math.max(1, Math.round(bounds.h * scale))
    if (this.canvas.width !== width || this.canvas.height !== height) {
      this.canvas.width = width
      this.canvas.height = height
    }
    this.canvas.style.width = width / devicePixelRatio + 'px'
    this.canvas.style.height = height / devicePixelRatio + 'px'
    this.invalidate()
  }
  get outer() {
    return { w: this.canvas.width / devicePixelRatio, h: this.canvas.height / devicePixelRatio }
  }
  point(x: number, y: number) {
    const box = this.canvas.getBoundingClientRect()
    return pt((x - box.left) / this.zoom - this.margins.left, (y - box.top) / this.zoom - this.margins.top)
  }
  invalidate(area?: R) {
    if (!area) this.isStale = true
    else if (!this.isStale) this.damage = this.damage ? this.damage.union(area) : area
  }
  get needsDrawing() {
    return this.isStale || this.damage !== null
  }
  placed(r: R) {
    const d = deviceRect(r)
    const k = this.scale
    return rect(d.x / k - this.margins.left, d.y / k - this.margins.top, d.w / k, d.h / k)
  }
  addDrawing(name: string, r: R, state: string) {
    const place = this.placed(r)
    const same = (other: R) => other.x === place.x && other.y === place.y && other.w === place.w && other.h === place.h
    this.drawings = this.drawings.filter(entry => entry.name !== name || !same(entry.rect))
    this.drawings.push({ name, width: r.w, height: r.h, state, rect: place })
  }
  draw() {
    if (!this.needsDrawing) return
    const { context, scale, margins, canvas } = this
    this.isWhole = this.isStale
    let area = rect(0, 0, canvas.width, canvas.height)
    if (!this.isStale && this.damage) {
      const d = this.damage
      const x = Math.floor((d.x + margins.left) * scale)
      const y = Math.floor((d.y + margins.top) * scale)
      const right = Math.ceil((d.maxX + margins.left) * scale)
      area = rect(x, y, right - x, Math.ceil((d.maxY + margins.top) * scale) - y).intersection(area)
    }
    this.isStale = false
    this.damage = null
    if (area.w <= 0 || area.h <= 0) return
    if (this.isWhole) this.drawings = []
    context.setTransform(1, 0, 0, 1, 0, 0)
    context.save()
    context.beginPath()
    context.rect(area.x, area.y, area.w, area.h)
    context.clip()
    context.clearRect(area.x, area.y, area.w, area.h)
    context.setTransform(scale, 0, 0, scale, margins.left * scale, margins.top * scale)
    const old = painting.host
    painting.host = this
    try {
      drawing(context, area, () => this.render())
    } finally {
      painting.host = old
      context.restore()
    }
  }
}

