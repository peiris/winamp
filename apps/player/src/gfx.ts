import { R, type P } from './geometry'

export class Color {
  private text = ''
  private light = -1
  constructor(
    readonly r: number,
    readonly g: number,
    readonly b: number,
    readonly a = 1,
  ) {}
  static hex(rgb: number) {
    return new Color(rgb >> 16, (rgb >> 8) & 255, rgb & 255)
  }
  alpha(a: number) {
    return new Color(this.r, this.g, this.b, a)
  }
  get css() {
    return (this.text ||= `rgba(${this.r},${this.g},${this.b},${this.a})`)
  }
  get hex() {
    return '#' + [this.r, this.g, this.b].map(v => Math.round(v).toString(16).padStart(2, '0').toUpperCase()).join('')
  }
  get luminance() {
    if (this.light < 0) {
      const linear = (value: number) => {
        const v = value / 255
        return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4
      }
      this.light = 0.2126 * linear(this.r) + 0.7152 * linear(this.g) + 0.0722 * linear(this.b)
    }
    return this.light
  }
  mix(to: Color, t: number) {
    const at = (a: number, b: number) => a + (b - a) * t
    return new Color(at(this.r, to.r), at(this.g, to.g), at(this.b, to.b), at(this.a, to.a))
  }
}

export const white = new Color(255, 255, 255)
export const black = new Color(0, 0, 0)

export type Context = CanvasRenderingContext2D

export let cg: Context
export let dirty: R | null = null

export function drawing(context: Context, area: R | null, body: () => void) {
  const old = cg
  const region = dirty
  cg = context
  dirty = area
  try {
    body()
  } finally {
    cg = old
    dirty = region
  }
}

export function makeCanvas(width: number, height: number) {
  const canvas = document.createElement('canvas')
  canvas.width = Math.max(1, width)
  canvas.height = Math.max(1, height)
  return canvas
}

export function deviceRect(r: R, m = cg.getTransform()) {
  const xs = [r.x * m.a + r.y * m.c, r.maxX * m.a + r.y * m.c, r.x * m.a + r.maxY * m.c, r.maxX * m.a + r.maxY * m.c]
  const ys = [r.x * m.b + r.y * m.d, r.maxX * m.b + r.y * m.d, r.x * m.b + r.maxY * m.d, r.maxX * m.b + r.maxY * m.d]
  const x = Math.min(...xs) + m.e
  const y = Math.min(...ys) + m.f
  return new R(x, y, Math.max(...xs) + m.e - x, Math.max(...ys) + m.f - y)
}

export const isVisible = (r: R) => !dirty || deviceRect(r).intersects(dirty)

export function snapped(r: R) {
  const m = cg.getTransform()
  if (m.b !== 0 || m.c !== 0 || m.a === 0 || m.d === 0) return r
  const d = deviceRect(r, m)
  const x = Math.round(d.x)
  const y = Math.round(d.y)
  const w = Math.max(1, Math.round(d.maxX) - x)
  const h = Math.max(1, Math.round(d.maxY) - y)
  return new R((x - m.e) / m.a, (y - m.f) / m.d, w / m.a, h / m.d)
}

export function saved(body: () => void) {
  cg.save()
  try {
    body()
  } finally {
    cg.restore()
  }
}

export class Path {
  readonly shape = new Path2D()
  private low: P = { x: Infinity, y: Infinity }
  private high: P = { x: -Infinity, y: -Infinity }
  private at: P = { x: 0, y: 0 }
  evenOdd = false

  private reach(x: number, y: number) {
    this.low = { x: Math.min(this.low.x, x), y: Math.min(this.low.y, y) }
    this.high = { x: Math.max(this.high.x, x), y: Math.max(this.high.y, y) }
  }
  get isEmpty() {
    return this.low.x === Infinity
  }
  get bounds() {
    return this.isEmpty ? new R(0, 0, 0, 0) : new R(this.low.x, this.low.y, this.high.x - this.low.x, this.high.y - this.low.y)
  }
  move(x: number, y: number) {
    this.shape.moveTo(x, y)
    this.reach(x, y)
    this.at = { x, y }
    return this
  }
  line(x: number, y: number) {
    this.shape.lineTo(x, y)
    this.reach(x, y)
    this.at = { x, y }
    return this
  }
  curve(x: number, y: number, ax: number, ay: number, bx: number, by: number) {
    this.shape.bezierCurveTo(ax, ay, bx, by, x, y)
    const from = this.at
    for (let i = 1; i <= 12; i++) {
      const t = i / 12
      const u = 1 - t
      const at = (a: number, b: number, c: number, d: number) =>
        u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d
      this.reach(at(from.x, ax, bx, x), at(from.y, ay, by, y))
    }
    this.at = { x, y }
    return this
  }
  arc(x: number, y: number, radius: number, from: number, to: number) {
    const a = (from * Math.PI) / 180
    let b = (to * Math.PI) / 180
    while (b < a) b += 2 * Math.PI
    this.shape.arc(x, y, radius, a, b)
    for (let i = 0; i <= 16; i++) {
      const t = a + ((b - a) * i) / 16
      this.reach(x + Math.cos(t) * radius, y + Math.sin(t) * radius)
    }
    this.at = { x: x + Math.cos(b) * radius, y: y + Math.sin(b) * radius }
    return this
  }
  rect(r: R) {
    this.shape.rect(r.x, r.y, r.w, r.h)
    this.reach(r.x, r.y)
    this.reach(r.maxX, r.maxY)
    return this
  }
  round(r: R, radius: number) {
    this.shape.roundRect(r.x, r.y, r.w, r.h, radius)
    this.reach(r.x, r.y)
    this.reach(r.maxX, r.maxY)
    return this
  }
  add(path: Path, x = 0, y = 0) {
    if (path.isEmpty) return this
    this.shape.addPath(path.shape, new DOMMatrix([1, 0, 0, 1, x, y]))
    const b = path.bounds
    this.reach(b.x + x, b.y + y)
    this.reach(b.maxX + x, b.maxY + y)
    return this
  }
  close() {
    this.shape.closePath()
    return this
  }

  get rule(): CanvasFillRule {
    return this.evenOdd ? 'evenodd' : 'nonzero'
  }
  paint(color: Color) {
    cg.fillStyle = color.css
    cg.fill(this.shape, this.rule)
  }
  edge(color: Color, width = 1) {
    cg.lineWidth = width
    cg.lineJoin = 'round'
    cg.lineCap = 'round'
    cg.strokeStyle = color.css
    cg.stroke(this.shape)
  }
  gradient(colors: Color[], angle = 90, stops?: number[]) {
    cg.fillStyle = ramp(this.bounds, colors, angle, stops)
    cg.fill(this.shape, this.rule)
  }
  clipped(body: () => void) {
    saved(() => {
      cg.clip(this.shape, this.rule)
      body()
    })
  }
}

export function ramp(r: R, colors: Color[], angle = 90, stops?: number[]) {
  const turn = (angle * Math.PI) / 180
  const dx = Math.cos(turn)
  const dy = Math.sin(turn)
  const reach = (Math.abs(r.w * dx) + Math.abs(r.h * dy)) / 2
  return lineRamp(
    { x: r.midX - dx * reach, y: r.midY - dy * reach },
    { x: r.midX + dx * reach, y: r.midY + dy * reach },
    colors,
    stops,
  )
}

export function lineRamp(a: P, b: P, colors: Color[], stops?: number[]) {
  return stopped(cg.createLinearGradient(a.x, a.y, b.x, b.y), colors, stops)
}

export function stopped(gradient: CanvasGradient, colors: Color[], stops?: number[]) {
  colors.forEach((color, i) =>
    gradient.addColorStop(Math.min(1, Math.max(0, stops ? stops[i] : i / Math.max(1, colors.length - 1))), color.css),
  )
  return gradient
}

export function sample(colors: Color[], at: number) {
  const place = Math.min(1, Math.max(0, at)) * (colors.length - 1)
  const low = Math.min(colors.length - 1, Math.floor(place))
  return colors[low].mix(colors[Math.min(colors.length - 1, low + 1)], place - low)
}

export function rounded(r: R, radius: number) {
  return new Path().round(r, Math.max(0, Math.min(radius, r.w / 2, r.h / 2)))
}

export function oval(r: R) {
  const path = new Path().rect(new R(r.x, r.y, 0, 0))
  path.shape.ellipse(r.midX, r.midY, r.w / 2, r.h / 2, 0, 0, 2 * Math.PI)
  return path.rect(new R(r.maxX, r.maxY, 0, 0))
}

export function polygon(points: [number, number][]) {
  const path = new Path()
  points.forEach(([x, y], i) => (i === 0 ? path.move(x, y) : path.line(x, y)))
  return path.close()
}

export function clipped(r: R, body: () => void) {
  new Path().rect(r).clipped(body)
}

export function line(x: number, y: number, x2: number, y2: number, color: Color, width = 1) {
  cg.beginPath()
  cg.moveTo(x, y)
  cg.lineTo(x2, y2)
  cg.lineWidth = width
  cg.lineJoin = 'round'
  cg.lineCap = 'round'
  cg.strokeStyle = color.css
  cg.stroke()
}

export function fill(r: R, color: Color) {
  cg.fillStyle = color.css
  cg.fillRect(r.x, r.y, r.w, r.h)
}

export function outline(r: R, color: Color) {
  cg.strokeStyle = color.css
  cg.lineWidth = 1
  cg.lineJoin = 'miter'
  cg.lineCap = 'butt'
  cg.strokeRect(r.x + 0.5, r.y + 0.5, r.w - 1, r.h - 1)
}

export interface Font {
  family: string
  size: number
  weight?: string
}

const families = {
  arial: 'Arial, "Liberation Sans", Arimo, Helvetica, sans-serif',
  tahoma: 'Tahoma, "DejaVu Sans Condensed", Verdana, Geneva, sans-serif',
  black: '"Arial Black", "Archivo Black", Arial, sans-serif',
}
export const arial = (size: number): Font => ({ family: families.arial, size })
export const arialBold = (size: number): Font => ({ family: families.arial, size, weight: 'bold' })
export const arialBlack = (size: number): Font => ({ family: families.black, size, weight: '900' })
export const tahoma = (size: number): Font => ({ family: families.tahoma, size })
export const system = (size: number): Font => ({ family: 'system-ui, sans-serif', size })
export const css = (font: Font) => `${font.weight ?? 'normal'} ${font.size}px ${font.family}`

interface Metrics {
  ascent: number
  height: number
}
const ruler = makeCanvas(1, 1).getContext('2d')!
const metrics = new Map<string, Metrics>()
const widths = new Map<string, number>()

export function forgetText() {
  metrics.clear()
  widths.clear()
}

export function lineHeight(font: Font): Metrics {
  const key = css(font)
  let found = metrics.get(key)
  if (!found) {
    ruler.font = key
    const m = ruler.measureText('Hg')
    const ascent = Math.round(m.fontBoundingBoxAscent)
    found = { ascent, height: ascent + Math.round(m.fontBoundingBoxDescent) }
    metrics.set(key, found)
  }
  return found
}

export function textWidth(text: string, font: Font) {
  const key = css(font) + '|' + text
  let width = widths.get(key)
  if (width === undefined) {
    if (widths.size > 8000) widths.clear()
    ruler.font = css(font)
    width = ruler.measureText(text).width
    widths.set(key, width)
  }
  return width
}

function truncated(text: string, font: Font, room: number) {
  if (textWidth(text, font) <= room + 0.5) return text
  const letters = [...text]
  let low = 0
  let high = letters.length
  while (low < high) {
    const middle = (low + high + 1) >> 1
    if (textWidth(letters.slice(0, middle).join('').trimEnd() + '…', font) <= room) low = middle
    else high = middle - 1
  }
  return letters.slice(0, low).join('').trimEnd() + '…'
}

export function drawText(text: string, x: number, top: number, font: Font, color: Color) {
  cg.font = css(font)
  cg.textBaseline = 'alphabetic'
  cg.fillStyle = color.css
  cg.fillText(text, x, top + lineHeight(font).ascent)
}

export function drawSpaced(text: string, x: number, top: number, font: Font, color: Color, spacing: number) {
  for (const letter of text) {
    drawText(letter, x, top, font, color)
    x += textWidth(letter, font) + spacing
  }
}

export function drawLabel(text: string, r: R, font: Font, color: Color, center: boolean) {
  if (!text || r.w <= 0) return
  const shown = truncated(text, font, r.w)
  const { height } = lineHeight(font)
  const shift = Math.max(0, Math.floor((r.h - height) / 2))
  const x = center ? r.x + (r.w - textWidth(shown, font)) / 2 : r.x
  drawText(shown, x, r.y + shift, font, color)
}

// Fades a group of drawings as one picture.
export function layer(alpha: number, body: () => void) {
  if (alpha >= 1) {
    body()
    return
  }
  const { width, height } = cg.canvas
  const canvas = makeCanvas(width, height)
  const context = canvas.getContext('2d')!
  context.setTransform(cg.getTransform())
  drawing(context, dirty, body)
  saved(() => {
    cg.setTransform(1, 0, 0, 1, 0, 0)
    cg.globalAlpha *= alpha
    cg.drawImage(canvas, 0, 0)
  })
}

// Browsers spread each edge over several pixels when they shrink a picture. Averaging the
// area under each new pixel keeps an edge sharp wherever the two grids meet.
export function shrunk(source: CanvasImageSource, x: number, y: number, w: number, h: number, width: number, height: number) {
  const toWidth = Math.min(w, Math.max(1, Math.round(width)))
  const toHeight = Math.min(h, Math.max(1, Math.round(height)))
  const from = makeCanvas(w, h)
  const context = from.getContext('2d', { willReadFrequently: true })!
  context.drawImage(source, x, y, w, h, 0, 0, w, h)
  if (toWidth === w && toHeight === h) return from
  const input = context.getImageData(0, 0, w, h).data
  const across = spread(w, toWidth)
  const down = spread(h, toHeight)
  const line = new Float32Array(toWidth * 4)
  const sums = new Float32Array(toWidth * 4)
  const canvas = makeCanvas(toWidth, toHeight)
  const result = canvas.getContext('2d')!
  const image = result.createImageData(toWidth, toHeight)
  const output = image.data
  let known = -1
  for (let y = 0, share = 0; y < toHeight; y++) {
    sums.fill(0)
    for (let row = down.first[y]; row <= down.last[y]; row++) {
      if (row !== known) {
        squeeze(input, row * w * 4, across, line)
        known = row
      }
      const amount = down.shares[share++]
      for (let k = 0; k < sums.length; k++) sums[k] += line[k] * amount
    }
    for (let k = 0, o = y * toWidth * 4; k < sums.length; k += 4, o += 4) {
      const alpha = sums[k + 3]
      if (alpha < 0.5) continue
      for (let c = 0; c < 3; c++) output[o + c] = (sums[k + c] * 255) / alpha + 0.5
      output[o + 3] = alpha + 0.5
    }
  }
  result.putImageData(image, 0, 0)
  return canvas
}

interface Spread {
  first: Int32Array
  last: Int32Array
  shares: Float32Array
}

function squeeze(input: Uint8ClampedArray, start: number, { first, last, shares }: Spread, line: Float32Array) {
  let share = 0
  for (let x = 0; x < first.length; x++) {
    let [red, green, blue, all] = [0, 0, 0, 0]
    for (let i = start + first[x] * 4; i <= start + last[x] * 4; i += 4) {
      const alpha = input[i + 3] * shares[share++]
      if (!alpha) continue
      red += input[i] * alpha
      green += input[i + 1] * alpha
      blue += input[i + 2] * alpha
      all += alpha
    }
    const o = x * 4
    line[o] = red / 255
    line[o + 1] = green / 255
    line[o + 2] = blue / 255
    line[o + 3] = all
  }
}

function spread(from: number, to: number): Spread {
  const first = new Int32Array(to)
  const last = new Int32Array(to)
  const shares = new Float32Array(from + to)
  let count = 0
  for (let i = 0; i < to; i++) {
    const start = i * from
    const end = start + from
    first[i] = Math.floor(start / to)
    last[i] = Math.floor((end - 1) / to)
    for (let j = first[i]; j <= last[i]; j++) {
      shares[count++] = (Math.min(end, (j + 1) * to) - Math.max(start, j * to)) / from
    }
  }
  return { first, last, shares }
}
