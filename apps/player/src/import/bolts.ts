import type { Pixels } from './picture'

export interface Spot {
  file: string
  x: number
  y: number
}
interface Mark {
  x: number
  y: number
  strength: number
  top: number
  bottom: number
}
type Square = ArrayLike<number>
type Point = [number, number]

const side = 4
const least = 10
const radius = 1.15
const lamp: Point = [0.45, 0.5]
const total = (values: Square) => Array.prototype.reduce.call(values, (sum, value) => sum + value, 0) as number
const dot = (a: Square, b: Square) => {
  let sum = 0
  for (let i = 0; i < a.length; i++) sum += a[i] * b[i]
  return sum
}
const brightest = (values: Square) => {
  let [a, b, c, d] = [-Infinity, -Infinity, -Infinity, -Infinity]
  for (let i = 0; i < values.length; i++) {
    const value = values[i]
    if (value > a) [a, b, c, d] = [value, a, b, c]
    else if (value > b) [b, c, d] = [value, b, c]
    else if (value > c) [c, d] = [value, c]
    else if (value > d) d = value
  }
  return (a + b + c + d) / 4
}
const middle = (values: number[]) => values.sort((a, b) => a - b)[values.length >> 1]

class Window {
  private constructor(
    readonly x: number,
    readonly y: number,
    readonly values: Float32Array,
    readonly size: number,
    readonly plate: number,
    readonly drop: number,
  ) {}
  static of(gray: Square, x = 0, y = 0) {
    const mean = total(gray) / 16
    const level = new Float32Array(16)
    for (let i = 0; i < 16; i++) level[i] = gray[i] - mean
    const size = Math.sqrt(dot(level, level))
    if (!(size > 0.03)) return null
    const plate = brightest(gray)
    const drop = 1 - Math.min(...Array.from(gray)) / Math.max(0.01, plate)
    return new Window(x, y, level.map(value => value / size), size, plate, drop)
  }
  get isIsland() {
    const deep = depth(this.values)
    const peak = Math.max(...deep)
    if (peak * this.size <= 0.03 || Math.max(deep[5], deep[6], deep[9], deep[10]) !== peak) return false
    return [[0, 1, 2, 3], [12, 13, 14, 15], [0, 4, 8, 12], [3, 7, 11, 15]].every(edge => {
      const values = edge.map(i => deep[i])
      return total(values) < peak * 1.44 && values.every(value => value < peak * 0.7)
    })
  }
}

function flat(values: Square) {
  let [mean, across, down] = [0, 0, 0]
  for (let i = 0; i < 16; i++) {
    mean += values[i] / 16
    across += (values[i] * ((i & 3) - 1.5)) / 20
    down += (values[i] * ((i >> 2) - 1.5)) / 20
  }
  const result = new Float32Array(16)
  for (let i = 0; i < 16; i++) result[i] = values[i] - mean - across * ((i & 3) - 1.5) - down * ((i >> 2) - 1.5)
  return result
}
function depth(values: Float32Array) {
  const plate = brightest(values)
  return values.map(value => Math.max(0, plate - value))
}

function* windows({ width, height, values }: Pixels) {
  if (width <= side || height <= side) return
  const gray = new Float32Array(width * height)
  for (let i = 0; i < gray.length; i++) {
    gray[i] = values[i * 4] * 0.3 + values[i * 4 + 1] * 0.59 + values[i * 4 + 2] * 0.11
  }
  const square = new Float32Array(16)
  for (let y = 0; y <= height - side; y++) {
    for (let x = 0; x <= width - side; x++) {
      for (let i = 0; i < 16; i++) square[i] = gray[(y + (i >> 2)) * width + x + (i & 3)]
      const window = Window.of(square, x, y)
      if (window) yield window
    }
  }
}

function findCenter(deep: Float32Array): Point {
  const disk = ([cx, cy]: Point, reach: number) =>
    Array.from({ length: 16 }, (_, i) => {
      let inside = 0
      for (let n = 0; n < 64; n++) {
        const x = (i & 3) + ((n & 7) + 0.5) / 8
        const y = (i >> 2) + ((n >> 3) + 0.5) / 8
        if (Math.hypot(x - cx, y - cy) < reach) inside += 1 / 64
      }
      return inside
    })
  let best = Infinity
  let center: Point = [2, 2]
  for (let y = 1.5; y <= 2.5; y += 0.25) {
    for (let x = 1.5; x <= 2.5; x += 0.25) {
      const head = disk([x, y], radius)
      const shade = disk([x + lamp[0], y + lamp[1]], radius + 0.35).map((value, i) => Math.max(0, value - head[i]))
      const [hh, ss, hs] = [dot(head, head), dot(shade, shade), dot(head, shade)]
      const [hd, sd] = [dot(head, deep), dot(shade, deep)]
      const whole = Math.max(1e-6, hh * ss - hs * hs)
      const h = Math.max(0, (hd * ss - sd * hs) / whole)
      const s = Math.max(0, (sd * hh - hd * hs) / whole)
      const miss = head.reduce((sum, value, i) => sum + (deep[i] - value * h - shade[i] * s) ** 2, 0)
      if (miss < best) {
        best = miss
        center = [x, y]
      }
    }
  }
  return center
}

export class Bolts {
  private readonly center: Point
  private readonly marks = new Map<string, Mark[]>()

  private constructor(private readonly shape: Float32Array) {
    this.center = findCenter(shape)
  }

  static find(pictures: Map<string, Pixels>, backdrops: Map<string, Spot>, frames: Map<string, number>) {
    const own = [...pictures].filter(([file]) => !backdrops.has(file))
    const islands: Window[] = []
    for (const [, picture] of own) {
      for (const window of windows(picture)) if (window.isIsland) islands.push(window)
      if (islands.length >= 6000) return null
    }
    const alike = (window: Window) =>
      islands.filter(
        other =>
          other.size > window.size * 0.5 && other.size < window.size * 2 && dot(other.values, window.values) > 0.9,
      )
    let model: Window | null = null
    let most = 0
    for (const island of islands) {
      const count = alike(island).length
      if (count > most) [model, most] = [island, count]
    }
    if (!model) return null
    for (let round = 0; round < 3; round++) {
      const group = alike(model)
      if (group.length < least) return null
      const plate = middle(group.map(window => window.plate))
      const next: Window | null = Window.of(
        Array.from({ length: 16 }, (_, i) =>
          (middle(group.map(({ values, size, plate }) => (values[i] * size) / plate)) + 1) * plate,
        ),
      )
      if (!next) return null
      model = next
    }
    const { size } = model
    const bolts = new Bolts(depth(model.values.map(value => value * size)))
    for (const [file, picture] of own) bolts.match(file, picture, model)
    bolts.carry(pictures, backdrops, frames)
    return bolts
  }

  private match(file: string, picture: Pixels, model: Window) {
    const ideal = flat(this.shape)
    const power = dot(ideal, ideal)
    const usual = 1 / model.plate
    const fits: { window: Window; fit: number; strength: number }[] = []
    for (const window of windows(picture)) {
      const level = flat(window.values).map(value => value * window.size)
      const shared = -dot(level, ideal)
      const whole = dot(level, level)
      if (!(whole > 0 && shared > 0)) continue
      const strength = shared / power / window.plate / usual
      const fit = shared / Math.sqrt(whole * power)
      if (strength <= 0.4 || strength >= 1.7) continue
      if (Math.max(fit, dot(window.values, model.values)) > 0.6) fits.push({ window, fit, strength })
    }
    fits.sort((a, b) => b.fit - a.fit)
    const taken: typeof fits = []
    for (const [least, lines] of [[0.865, 0], [0.82, 1], [0.6, 2]]) {
      const columns = new Set(taken.map(({ window }) => window.x))
      const rows = new Set(taken.map(({ window }) => window.y))
      for (const next of fits) {
        const { x, y, plate, drop, values } = next.window
        const like = dot(values, model.values)
        const isShaded = plate < model.plate * 0.95
        const isAlike =
          lines === 2
            ? Math.max(next.fit, like) > least && drop < model.drop * 2
            : next.fit > least && drop < model.drop * 1.5 && (isShaded || like > 0.75)
        if (!isAlike || Number(columns.has(x)) + Number(rows.has(y)) < lines) continue
        if (taken.every(({ window }) => Math.max(Math.abs(window.x - x), Math.abs(window.y - y)) > 2)) {
          taken.push(next)
        }
      }
    }
    this.marks.set(file, taken.map(({ window: { x, y }, strength }) => (
      { x, y, strength: Math.min(1.3, Math.max(0.7, strength)), top: 0, bottom: picture.height }
    )))
  }

  private carry(pictures: Map<string, Pixels>, backdrops: Map<string, Spot>, frames: Map<string, number>) {
    for (const [file, spot] of backdrops) {
      const picture = pictures.get(file)
      const under = pictures.get(spot.file)
      if (!picture || !under) continue
      const height = frames.get(file) ?? picture.height
      const found: Mark[] = []
      for (let top = 0; top + height <= picture.height; top += height) {
        for (const mark of this.marks.get(spot.file) ?? []) {
          const x = mark.x - spot.x
          const y = mark.y - spot.y
          let [difference, count] = [0, 0]
          for (let py = Math.max(0, y); py < Math.min(height, y + side); py++) {
            for (let px = Math.max(0, x); px < Math.min(picture.width, x + side); px++) {
              const a = ((py + top) * picture.width + px) * 4
              const b = ((py + spot.y) * under.width + px + spot.x) * 4
              for (let c = 0; c < 3; c++) difference += Math.abs(picture.values[a + c] - under.values[b + c])
              count += 3
            }
          }
          if (count > 0 && difference / count < 0.03) {
            found.push({ x, y: y + top, strength: mark.strength, top, bottom: top + height })
          }
        }
      }
      this.marks.set(file, found)
    }
  }

  erase({ width, values }: Pixels, file: string) {
    const ideal = flat(this.shape)
    const power = dot(ideal, ideal)
    for (const mark of this.marks.get(file) ?? []) {
      const places: [number, number][] = []
      this.shape.forEach((deep, i) => {
        const x = mark.x + (i & 3)
        const y = mark.y + (i >> 2)
        if (x >= 0 && x < width && y >= mark.top && y < mark.bottom) places.push([(y * width + x) * 4, deep])
      })
      for (let c = 0; c < 3; c++) {
        let amount = mark.strength
        if (places.length === 16) {
          const shared = places.reduce((sum, [at], i) => sum - values[at + c] * ideal[i], 0)
          amount = Math.max(0, shared / power)
        }
        for (const [at, deep] of places) values[at + c] = Math.min(1, values[at + c] + deep * amount)
      }
    }
  }

  draw({ width, values }: Pixels, file: string, factor: number) {
    const [rim, wall, samples] = [0.6, 0.28, 8]
    const reach = side + 2
    for (const mark of this.marks.get(file) ?? []) {
      for (let row = 0; row < reach * factor; row++) {
        for (let column = 0; column < reach * factor; column++) {
          const px = (mark.x - 1) * factor + column
          const py = (mark.y - 1) * factor + row
          if (px < 0 || px >= width || py < mark.top * factor || py >= mark.bottom * factor) continue
          let [tone, glint] = [0, 0]
          for (let n = 0; n < samples * samples; n++) {
            const x = (column + ((n % samples) + 0.5) / samples) / factor - 1 - this.center[0]
            const y = (row + (Math.floor(n / samples) + 0.5) / samples) / factor - 1 - this.center[1]
            const far = Math.hypot(x, y)
            if (far > radius) {
              const shade = (radius + 0.35 - Math.hypot(x - lamp[0], y - lamp[1])) / 0.9 + 0.5
              tone += 1 - Math.min(1, Math.max(0, shade)) * 0.35 * mark.strength
            } else if (far > radius - wall) {
              tone += 1 - Math.min(0.8, rim * mark.strength)
            } else {
              tone += 0.8 - ((x + y) / radius) * 0.173
              if (Math.hypot(x + radius * 0.3, y + radius * 0.3) < 0.2) glint += 0.6
            }
          }
          tone /= samples * samples
          glint /= samples * samples
          const at = (py * width + px) * 4
          for (let c = 0; c < 3; c++) {
            const plate = values[at + c]
            values[at + c] = Math.min(1, plate * tone) * (1 - glint) + (plate + (1 - plate) * 0.75) * glint
          }
        }
      }
    }
  }
}
