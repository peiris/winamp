import { brush, cover, type Brush, type Loop } from './picture'

export interface Box {
  x0: number
  y0: number
  x1: number
  y1: number
}
export interface Patch {
  w: number
  h: number
  colors: Float32Array
}
export interface Task {
  word: string
  style: number
}
export interface Search {
  patches: Patch[]
  start: Box
  isGiven: boolean
  slack: number
}
export interface Fit extends Task {
  box: Box
  miss: number
  plates: Float64Array[][]
  inks: [number, number, number][]
}
interface Style {
  font: string
  stretch: CanvasFontStretch
  tracking: number
}

const size = 60
let ruler: Brush | null = null
let known: Style[] | null = null

function use(context: Brush, { font, stretch }: Style) {
  context.font = font
  if ('fontStretch' in context) context.fontStretch = stretch
}

export function styles() {
  if (known) return known
  ruler ??= brush(1, 1)
  const faces: [string, CanvasFontStretch][] = [
    [`600 ${size}px system-ui, sans-serif`, 'normal'], [`860 ${size}px system-ui, sans-serif`, 'normal'],
    [`600 ${size}px system-ui, sans-serif`, 'expanded'], [`860 ${size}px system-ui, sans-serif`, 'expanded'],
    [`900 ${size}px "Arial Black", sans-serif`, 'normal'], [`700 ${size}px Verdana, sans-serif`, 'normal'],
    [`400 ${size}px Verdana, sans-serif`, 'normal'], [`700 ${size}px Copperplate, sans-serif`, 'normal'],
  ]
  const seen = new Set<number>()
  known = []
  for (const [font, stretch] of faces) {
    use(ruler, { font, stretch, tracking: 0 })
    const width = ruler.measureText('SHUFFLE KBPS mw').width
    if (seen.has(width)) continue
    seen.add(width)
    for (const tracking of [0.02, 0.12]) known.push({ font, stretch, tracking })
  }
  return known
}

const square = (x: number, width: number): Loop => [x, 0, x + width, 0, x + width, 60, x, 60]
const icons: Record<string, Loop[]> = {
  '⏮': [square(0, 16), [60, 0, 60, 60, 18, 30]],
  '⏭': [square(44, 16), [0, 0, 0, 60, 42, 30]],
  '⏸': [square(0, 22), square(38, 22)],
  '⏹': [square(0, 60)],
  '▶': [[0, 0, 0, 60, 60, 30]],
  '▲': [[0, 60, 60, 60, 30, 0]],
  '⏏': [[0, 46, 60, 46, 60, 60, 0, 60], [0, 38, 60, 38, 30, 0]],
}

export class Shape {
  private readonly sums: Float32Array
  private constructor(
    readonly width: number,
    readonly height: number,
    shares: ArrayLike<number>,
    step: number,
  ) {
    this.sums = new Float32Array((width + 1) * (height + 1))
    for (let y = 0; y < height; y++) {
      let row = 0
      for (let x = 0; x < width; x++) {
        row += shares[(y * width + x) * step] / 255
        this.sums[(y + 1) * (width + 1) + x + 1] = this.sums[y * (width + 1) + x + 1] + row
      }
    }
  }
  static of(word: string, style: Style): Shape | null {
    if (Object.hasOwn(icons, word)) return new Shape(60, 60, cover(icons[word], 60, 60, 1, true), 1)
    ruler ??= brush(1, 1)
    use(ruler, style)
    let [left, right, top, bottom] = [Infinity, -Infinity, -Infinity, -Infinity]
    const letters = [...word]
    const places = letters.map((letter, i) => {
      const before = letters.slice(0, i + 1).join('')
      const x = ruler!.measureText(before).width - ruler!.measureText(letter).width + i * style.tracking * size
      const facts = ruler!.measureText(letter)
      if (letter !== ' ') {
        left = Math.min(left, x - facts.actualBoundingBoxLeft)
        right = Math.max(right, x + facts.actualBoundingBoxRight)
        top = Math.max(top, facts.actualBoundingBoxAscent)
        bottom = Math.max(bottom, facts.actualBoundingBoxDescent)
      }
      return x
    })
    if (!(right - left > 1 && top + bottom > 1)) return null
    const width = Math.ceil(right - left)
    const height = Math.ceil(top + bottom)
    const context = brush(width, height)
    use(context, style)
    context.fillStyle = '#fff'
    letters.forEach((letter, i) => context.fillText(letter, places[i] - left, height - bottom))
    return new Shape(width, height, context.getImageData(0, 0, width, height).data.subarray(3), 4)
  }
  cover(box: Box, w: number, h: number, factor = 1) {
    const across = this.width / (box.x1 - box.x0)
    const down = this.height / (box.y1 - box.y0)
    const area = (across * down) / (factor * factor)
    const columns = w * factor
    const rows = h * factor
    const corners = new Float64Array((columns + 1) * (rows + 1))
    const { width, height, sums } = this
    const steps = new Int32Array(columns + 1)
    const shares = new Float64Array(columns + 1)
    for (let x = 0; x <= columns; x++) {
      const at = Math.min(width, Math.max(0, (x / factor - box.x0) * across))
      steps[x] = Math.min(width - 1, Math.floor(at))
      shares[x] = at - steps[x]
    }
    for (let y = 0; y <= rows; y++) {
      const at = Math.min(height, Math.max(0, (y / factor - box.y0) * down))
      const row = Math.min(height - 1, Math.floor(at))
      for (let x = 0; x <= columns; x++) {
        const i = row * (width + 1) + steps[x]
        const top = sums[i] + (sums[i + 1] - sums[i]) * shares[x]
        const low = sums[i + width + 1] + (sums[i + width + 2] - sums[i + width + 1]) * shares[x]
        corners[y * (columns + 1) + x] = top + (low - top) * (at - row)
      }
    }
    const result = new Float32Array(columns * rows)
    for (let y = 0; y < rows; y++) {
      for (let x = 0; x < columns; x++) {
        const i = y * (columns + 1) + x
        const inside = corners[i + columns + 2] - corners[i + columns + 1] - corners[i + 1] + corners[i]
        result[y * columns + x] = Math.min(1, Math.max(0, inside / area))
      }
    }
    return result
  }
}

const stiff = 0.12
interface Seen {
  w: number
  h: number
  colors: Float64Array[]
}
const framed = ({ w, h, colors }: Patch): Seen => ({
  w, h,
  colors: [0, 1, 2].map(c => {
    const plane = new Float64Array((w + 2) * (h + 2))
    for (let i = 0; i < w * h; i++) plane[(Math.floor(i / w) + 1) * (w + 2) + (i % w) + 1] = colors[i * 3 + c]
    return plane
  }),
})

interface Veil {
  weight: number
  ink: Float64Array
  open: Float64Array
  mixed: Float64Array
  share: Float64Array
}
const veils = new Map<number, Veil>()
function veiled(cover: Float32Array, w: number, h: number): Veil {
  const wide = w + 2
  const count = wide * (h + 2)
  const list = () => new Float64Array(count)
  const veil = veils.get(w * 4096 + h) ?? { weight: 0, ink: list(), open: list(), mixed: list(), share: list() }
  veils.set(w * 4096 + h, veil)
  veil.weight = 0
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const a = cover[y * w + x]
      const i = (y + 1) * wide + x + 1
      const near = (x > 0 ? 1 : 0) + (x < w - 1 ? 1 : 0) + (y > 0 ? 1 : 0) + (y < h - 1 ? 1 : 0)
      veil.ink[i] = a
      veil.open[i] = 1 - a
      veil.mixed[i] = a * (1 - a)
      veil.share[i] = 1 / ((1 - a) * (1 - a) + near * stiff)
      veil.weight += a * a
    }
  }
  return veil
}

type Plates = [Float64Array, Float64Array, Float64Array]
const copied = (plates: Float64Array[]) => plates.map(plate => plate.slice()) as Plates

function split({ w, h, colors }: Seen, { weight, ink, open, mixed, share }: Veil, rounds: number, plates: Plates) {
  const wide = w + 2
  const seen = [0, 0, 0]
  const hidden = [0, 0, 0]
  for (let c = 0; c < 3; c++) {
    const color = colors[c]
    const plate = plates[c]
    let [a, b] = [0, 0]
    for (let i = 0; i < ink.length; i++) {
      a += color[i] * ink[i]
      b += plate[i] * mixed[i]
    }
    seen[c] = a
    hidden[c] = b
  }
  const tones: [number, number, number] = [0, 0, 0]
  const [red, green, blue] = colors
  const [r, g, b] = plates
  // Each pixel waits for the one before it, so a processor gets through three colors in the time of one.
  for (let round = 0; round < rounds; round++) {
    if (weight > 0.01) for (let c = 0; c < 3; c++) tones[c] = Math.min(1, Math.max(0, (seen[c] - hidden[c]) / weight))
    const [tr, tg, tb] = tones
    let [hr, hg, hb] = [0, 0, 0]
    for (let y = 1; y <= h; y++) {
      const end = y * wide + w
      for (let i = y * wide + 1; i <= end; i++) {
        const o = open[i]
        const m = mixed[i]
        const s = share[i]
        const vr = (red[i] * o - tr * m + (r[i - 1] + r[i + 1] + r[i - wide] + r[i + wide]) * stiff) * s
        const vg = (green[i] * o - tg * m + (g[i - 1] + g[i + 1] + g[i - wide] + g[i + wide]) * stiff) * s
        const vb = (blue[i] * o - tb * m + (b[i - 1] + b[i + 1] + b[i - wide] + b[i + wide]) * stiff) * s
        r[i] = vr
        g[i] = vg
        b[i] = vb
        hr += vr * m
        hg += vg * m
        hb += vb * m
      }
    }
    hidden[0] = hr
    hidden[1] = hg
    hidden[2] = hb
  }
  let cost = 0
  for (let c = 0; c < 3; c++) {
    const color = colors[c]
    const plate = plates[c]
    for (let y = 1; y <= h; y++) {
      for (let x = 1; x <= w; x++) {
        const i = y * wide + x
        const miss = color[i] - plate[i] * open[i] - tones[c] * ink[i]
        const right = x < w ? plate[i] - plate[i + 1] : 0
        const below = y < h ? plate[i] - plate[i + wide] : 0
        cost += miss * miss + stiff * (right * right + below * below)
      }
    }
  }
  return { cost, ink: tones }
}

const moves = [[1, 0, 1, 0], [0, 1, 0, 1], [1, 0, 0, 0], [0, 0, 1, 0], [0, 1, 0, 0], [0, 0, 0, 1]]

export function solve({ patches, start, isGiven, slack }: Search, tasks: Task[]): Fit[] {
  const { w, h } = patches[0]
  const seen = patches.map(framed)
  const bare = seen.map(({ colors }) => copied(colors))
  const empty = veiled(new Float32Array(w * h), w, h)
  const whole = Math.max(1e-6, seen.reduce((sum, patch, i) => sum + split(patch, empty, 30, bare[i]).cost, 0))
  const spare = bare.map(copied)
  const fits: Fit[] = []
  for (const { word, style } of tasks) {
    const shape = Shape.of(word, styles()[style])
    if (!shape) continue
    const measure = (box: Box, rounds: number, plates: Plates[]) => {
      const veil = veiled(shape.cover(box, w, h), w, h)
      return seen.map((patch, i) => {
        plates[i].forEach((plate, c) => plate.set(bare[i][c]))
        return split(patch, veil, rounds, plates[i])
      })
    }
    const cost = (box: Box, rounds: number) =>
      measure(box, rounds, spare).reduce((sum, { cost }) => sum + cost, 0)
    const isAllowed = ({ x0, y0, x1, y1 }: Box) =>
      x0 >= 0 && y0 >= 0 && x1 <= w && y1 <= h && y1 - y0 >= 2 && x1 - x0 >= [...word].length * 1.8
    let box = start
    let best = Infinity
    const shifts = slack === 0 ? [0] : [-slack, 0, slack]
    for (const left of shifts) {
      for (const right of shifts) {
        for (const low of isGiven ? [0] : [0, 1]) {
          const next = {
            x0: Math.max(0, start.x0 + left), y0: start.y0, x1: Math.min(w, start.x1 + right),
            y1: Math.min(h, start.y1 + low),
          }
          if (!isAllowed(next)) continue
          const value = cost(next, 6)
          if (value < best) [best, box] = [value, next]
        }
      }
    }
    if (best === Infinity) continue
    best = cost(box, 8)
    for (const step of [1, 0.5, 0.25, 0.125]) {
      for (let round = 0; round < 4; round++) {
        let moved = false
        for (const [a, b, c, d] of moves) {
          for (const way of [-step, step]) {
            const next = { x0: box.x0 + a * way, y0: box.y0 + b * way, x1: box.x1 + c * way, y1: box.y1 + d * way }
            if (!isAllowed(next)) continue
            const value = cost(next, 8)
            if (value < best - 1e-6) [best, box, moved] = [value, next, true]
          }
        }
        if (!moved) break
      }
    }
    const plates = bare.map(copied)
    const parts = measure(box, 40, plates)
    fits.push({
      word, style, box, miss: parts.reduce((sum, { cost }) => sum + cost, 0) / whole,
      plates, inks: parts.map(({ ink }) => ink),
    })
  }
  return fits
}
