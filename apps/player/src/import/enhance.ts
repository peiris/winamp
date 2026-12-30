import type { Size } from '../geometry'
import { Network, side } from './network'
import { Pixels } from './picture'

export const factor = 4
const margin = 16
const same = 0.06
const patience = 45_000

// Tiles never fill up completely.
export const tilesFor = ({ w, h }: Size) => (1.4 * (w + 2 * margin) * (h + 2 * margin)) / side ** 2

export interface Piece {
  pixels: Pixels
  wraps: boolean
  letters: boolean
}
interface Chunk {
  piece: number
  alpha: boolean
  x: number
  y: number
  width: number
  height: number
  pixels: Float32Array
  column: number
  row: number
}

const unit = (value: number) => Math.min(1, Math.max(0, value))
const clamped = (i: number, length: number) => Math.min(length - 1, Math.max(0, i))

export class Enhancer {
  private network: Network | null | undefined
  private isTimed = false

  constructor(private readonly tiles: number) {}

  async enlarge(pieces: Piece[], report: (share: number) => void): Promise<Pixels[]> {
    if (this.network === undefined) this.network = await Network.open().catch(() => null)
    const made = this.network ? await this.imagine(this.network, pieces, report) : pieces.map(() => null)
    return pieces.map(({ pixels, letters, wraps }, i) => {
      const source = pixels.bled()
      const large = made[i]
      made[i] = null
      if (!large) return redraw(source)
      if (letters) ink(large, source)
      else settle(large, source, wraps)
      return large
    })
  }
  close() {
    this.network?.close()
  }

  private async imagine(network: Network, pieces: Piece[], report: (share: number) => void) {
    const core = side - 2 * margin
    const results: (Pixels | null)[] = pieces.map(({ pixels }) => {
      const result = new Pixels(pixels.width * factor, pixels.height * factor)
      for (let i = 3; i < result.values.length; i += 4) result.values[i] = 1
      return result
    })
    const chunks = new Map<string, Chunk[]>()
    pieces.forEach((piece, i) => {
      const source = piece.pixels.bled()
      for (const alpha of source.isSolid ? [false] : [false, true]) {
        for (let y = 0; y < source.height; y += core) {
          for (let x = 0; x < source.width; x += core) {
            const width = Math.min(core, source.width - x)
            const height = Math.min(core, source.height - y)
            const pixels = cut(source, alpha, x, y, width, height, piece.wraps)
            const chunk = { piece: i, alpha, x, y, width, height, pixels, column: 0, row: 0 }
            if (pixels.every((value, at) => value === pixels[at & 3])) {
              put(chunk, results[i]!, c => pixels[c])
              continue
            }
            const key = `${width} ${height} ${digest(pixels)}`
            const known = chunks.get(key)
            if (known) known.push(chunk)
            else chunks.set(key, [chunk])
          }
        }
      }
    })
    const tiles: Chunk[][][] = []
    let tile: Chunk[][] = []
    let [column, row, shelf] = [0, 0, 0]
    const order = [...chunks.values()].sort(
      ([a], [b]) => b.height - a.height || b.width - a.width || a.piece - b.piece,
    )
    for (const group of order) {
      const width = group[0].width + 2 * margin
      const height = group[0].height + 2 * margin
      if (column + width > side) [column, row, shelf] = [0, row + shelf, 0]
      if (row + height > side) {
        tiles.push(tile)
        tile = []
        column = 0
        row = 0
        shelf = 0
      }
      group[0].column = column
      group[0].row = row
      tile.push(group)
      column += width
      shelf = Math.max(shelf, height)
    }
    if (tile.length > 0) tiles.push(tile)

    for (const [n, tile] of tiles.entries()) {
      report(n / tiles.length)
      const pixels = new Float32Array(side * side * 4)
      for (const [chunk] of tile) {
        const across = (chunk.width + 2 * margin) * 4
        for (let y = 0; y < chunk.height + 2 * margin; y++) {
          pixels.set(
            chunk.pixels.subarray(y * across, (y + 1) * across), ((chunk.row + y) * side + chunk.column) * 4,
          )
        }
      }
      const start = performance.now()
      let values = await network.run(pixels)
      if (!this.isTimed && (performance.now() - start) * this.tiles > patience) values = null
      this.isTimed = true
      if (!values) {
        this.close()
        this.network = null
        for (const chunk of tiles.slice(n).flat(2)) results[chunk.piece] = null
        break
      }
      const large = side * factor
      for (const group of tile) {
        const start = (group[0].row + margin) * factor * large + (group[0].column + margin) * factor
        for (const chunk of group) {
          const result = results[chunk.piece]
          if (result) put(chunk, result, (c, x, y) => values[(start + y * large + x) * 4 + c])
        }
      }
    }
    return results
  }
}

function digest(values: Float32Array) {
  const words = new Uint32Array(values.buffer, values.byteOffset, values.length)
  let [a, b] = [0x811c9dc5, 0x9e3779b9]
  for (const word of words) {
    a = Math.imul(a ^ word, 0x01000193)
    b = Math.imul(b ^ (word >>> 15) ^ word, 0x85ebca6b) ^ (b >>> 13)
    a ^= a >>> 15
  }
  return `${a >>> 0} ${b >>> 0}`
}

function cut(source: Pixels, alpha: boolean, x: number, y: number, width: number, height: number, wraps: boolean) {
  const across = width + 2 * margin
  const down = height + 2 * margin
  const at = (i: number, length: number) => (wraps ? ((i % length) + length) % length : clamped(i, length))
  const result = new Float32Array(across * down * 4)
  for (let row = 0; row < down; row++) {
    const line = at(y + row - margin, source.height) * source.width
    for (let column = 0; column < across; column++) {
      const from = (line + at(x + column - margin, source.width)) * 4
      for (let c = 0; c < 3; c++) {
        result[(row * across + column) * 4 + c] = source.values[from + (alpha ? 3 : c)]
      }
    }
  }
  return result
}

function put(chunk: Chunk, { width, values }: Pixels, value: (c: number, x: number, y: number) => number) {
  for (let y = 0; y < chunk.height * factor; y++) {
    for (let x = 0; x < chunk.width * factor; x++) {
      const to = ((chunk.y * factor + y) * width + chunk.x * factor + x) * 4
      if (chunk.alpha) values[to + 3] = value(0, x, y)
      else for (let c = 0; c < 3; c++) values[to + c] = value(c, x, y)
    }
  }
}

const light = (v: Float32Array, i: number) => v[i] * 0.3 + v[i + 1] * 0.55 + v[i + 2] * 0.15 + v[i + 3]
function gap(v: Float32Array, a: number, b: number) {
  const x = Math.abs(v[a] - v[b])
  const y = Math.abs(v[a + 1] - v[b + 1])
  const z = Math.abs(v[a + 2] - v[b + 2])
  const color = Math.max(x * 0.3 + y * 0.55 + z * 0.15, x / 2, y / 2, z / 2)
  return Math.min(1, color * Math.min(1, v[a + 3] + v[b + 3]) + Math.abs(v[a + 3] - v[b + 3]))
}

function findSmoothed({ values, width: w, height: h }: Pixels) {
  const longest = 8
  const at = (x: number, y: number) => (clamped(y, h) * w + clamped(x, w)) * 4
  const isBetween = (x: number, y: number, dx: number, dy: number) => {
    const e = at(x, y)
    const a = at(x - dx, y - dy)
    const b = at(x + dx, y + dy)
    const p = gap(values, e, a)
    if (p <= 0.1) return false
    const q = gap(values, e, b)
    if (q <= 0.1 || p + q >= gap(values, a, b) * 1.15) return false
    let run = 1
    for (const way of [-1, 1]) {
      let nx = x + dy * way
      let ny = y + dx * way
      while (run <= longest && nx >= 0 && ny >= 0 && nx < w && ny < h && gap(values, e, at(nx, ny)) <= 0.1) {
        run++
        nx += dy * way
        ny += dx * way
      }
    }
    return run <= longest
  }
  const result = new Uint8Array(w * h)
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) result[y * w + x] = isBetween(x, y, 1, 0) || isBetween(x, y, 0, 1) ? 1 : 0
  }
  return result
}

const between = (i: number, length: number): [number, number, number] => {
  const at = (i + 0.5) / factor - 0.5
  const low = clamped(Math.floor(at), length)
  return [low, Math.min(length - 1, low + 1), unit(at - low)]
}

// The network washes small smoothed letters into their background. Here each pixel between the two
// moves to the nearer one. Other colors nearby mean that this is no lettering.
function ink(large: Pixels, source: Pixels) {
  const { width: w, height: h } = source
  const smoothed = findSmoothed(source)
  if (!smoothed.includes(1)) return
  const count = (marks: Uint8Array, i: number, reach: number) => {
    const x = i % w
    const y = Math.floor(i / w)
    let sum = 0
    for (let ny = Math.max(0, y - reach); ny <= Math.min(h - 1, y + reach); ny++) {
      for (let nx = Math.max(0, x - reach); nx <= Math.min(w - 1, x + reach); nx++) sum += marks[ny * w + nx]
    }
    return sum
  }
  const dense = smoothed.map((_, i) => (count(smoothed, i, 2) >= 8 ? 1 : 0))
  const lettering = dense.map((_, i) => (count(dense, i, 1) > 0 ? 1 : 0))
  const { width, height, values } = large
  const before = values.slice()
  const reach = 6
  const disc: [number, number][] = []
  for (let y = -reach; y <= reach; y++) {
    for (let x = -reach; x <= reach; x++) if (x * x + y * y <= reach * reach + 1) disc.push([x, y])
  }
  const near = new Int32Array(disc.length)
  const lights = new Float32Array(disc.length)
  for (let y = 0; y < height; y++) {
    const [y0, y1, ty] = between(y, h)
    for (let x = 0; x < width; x++) {
      const [x0, x1, tx] = between(x, w)
      const top = lettering[y0 * w + x0] * (1 - tx) + lettering[y0 * w + x1] * tx
      const low = lettering[y1 * w + x0] * (1 - tx) + lettering[y1 * w + x1] * tx
      let amount = top * (1 - ty) + low * ty
      if (amount <= 0) continue
      let [least, most] = [Infinity, -Infinity]
      disc.forEach(([dx, dy], n) => {
        near[n] = (clamped(y + dy, height) * width + clamped(x + dx, width)) * 4
        lights[n] = light(before, near[n])
        least = Math.min(least, lights[n])
        most = Math.max(most, lights[n])
      })
      amount *= unit((most - least - 0.12) / 0.12)
      if (amount <= 0) continue
      const dark = [0, 0, 0, 0]
      const bright = [0, 0, 0, 0]
      let [darks, brights] = [0, 0]
      for (let n = 0; n < near.length; n++) {
        const place = (lights[n] - least) / (most - least)
        const a = unit((0.35 - place) / 0.15)
        const b = unit((place - 0.7) / 0.15)
        darks += a
        brights += b
        for (let c = 0; c < 4; c++) {
          dark[c] += before[near[n] + c] * a
          bright[c] += before[near[n] + c] * b
        }
      }
      for (let c = 0; c < 4; c++) {
        dark[c] /= darks
        bright[c] /= brights
      }
      const span = bright.map((value, c) => value - dark[c])
      const length = Math.max(0.0001, span.reduce((sum, value) => sum + value * value, 0))
      const along = (i: number) => {
        let sum = 0
        for (let c = 0; c < 4; c++) sum += (before[i + c] - dark[c]) * span[c]
        return sum / length
      }
      let stray = 0
      for (const i of near) {
        const share = unit(along(i))
        for (let c = 0; c < 4; c++) stray = Math.max(stray, Math.abs(before[i + c] - dark[c] - span[c] * share))
      }
      amount *= unit((0.2 - stray) / 0.06)
      const at = (y * width + x) * 4
      const t = along(at)
      amount *= unit(Math.min(t, 1 - t) / 0.08)
      if (amount <= 0) continue
      const share = unit(0.5 + (t - 0.5) * 6)
      for (let c = 0; c < 4; c++) {
        values[at + c] = before[at + c] + (dark[c] + span[c] * share - before[at + c]) * amount
      }
    }
  }
}

// The network drifts in brightness. Bring each area back to the color it had.
function settle(large: Pixels, source: Pixels, wraps: boolean) {
  const small = large.halved(factor)
  const { width: w, height: h } = source
  let error = source.values.map((value, i) => value - small.values[i])
  const kernel = [0.0625, 0.25, 0.375, 0.25, 0.0625]
  const soften = (step: number, length: number, lines: number, next: number) => {
    const from = error
    error = from.slice()
    for (let line = 0; line < lines; line++) {
      for (let i = 0; i < length; i++) {
        for (let c = 0; c < 3; c++) {
          let sum = 0
          for (let k = -2; k <= 2; k++) {
            const at = wraps ? (i + k + 2 * length) % length : clamped(i + k, length)
            sum += kernel[k + 2] * from[(line * next + at * step) * 4 + c]
          }
          error[(line * next + i * step) * 4 + c] = sum
        }
      }
    }
  }
  soften(1, w, h, w)
  soften(w, h, w, 1)
  const { width, height, values } = large
  const columns = Array.from({ length: width }, (_, x) => between(x, w))
  for (let y = 0; y < height; y++) {
    const [y0, y1, ty] = between(y, h)
    for (let x = 0; x < width; x++) {
      const [x0, x1, tx] = columns[x]
      for (let c = 0; c < 3; c++) {
        const top = error[(y0 * w + x0) * 4 + c] * (1 - tx) + error[(y0 * w + x1) * 4 + c] * tx
        const low = error[(y1 * w + x0) * 4 + c] * (1 - tx) + error[(y1 * w + x1) * 4 + c] * tx
        values[(y * width + x) * 4 + c] += top * (1 - ty) + low * ty
      }
    }
  }
}

function corner(isPast: (x: number, y: number) => boolean) {
  const fine = factor * 8
  const share = new Float32Array(factor * factor)
  for (let y = 0; y < fine; y++) {
    for (let x = 0; x < fine; x++) {
      if (isPast((x + 0.5) / fine, (y + 0.5) / fine)) share[(y >> 3) * factor + (x >> 3)] += 1 / 64
    }
  }
  return share
}
const slanted = corner((x, y) => x + y > 1.5)
const shallow = corner((x, y) => x / 2 + y > 1)
const steep = corner((x, y) => x + y / 2 > 1)
const curves = Array.from({ length: factor }, (_, step) => {
  const at = (step + 0.5) / factor - 0.5
  const shift = at < 0 ? -1 : 0
  const t = at - shift
  return {
    shift,
    weights: [
      (((2 - t) * t - 1) * t) / 2, ((3 * t - 5) * t * t + 2) / 2, (((4 - 3 * t) * t + 1) * t) / 2,
      ((t - 1) * t * t) / 2,
    ],
  }
})

function redraw(source: Pixels): Pixels {
  const { width: w, height: h, values } = source
  const result = new Pixels(w * factor, h * factor)
  const smoothed = findSmoothed(source)
  const cell = new Float32Array(factor * factor * 4)
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const at = (dx: number, dy: number) => (clamped(y + dy, h) * w + clamped(x + dx, w)) * 4
      shade(cell, values, at)
      let isBeside = false
      for (let ny = Math.max(0, y - 1); ny <= Math.min(h - 1, y + 1); ny++) {
        for (let nx = Math.max(0, x - 1); nx <= Math.min(w - 1, x + 1); nx++) {
          if (smoothed[ny * w + nx]) isBeside = true
        }
      }
      if (isBeside) contour(cell, values, smoothed[y * w + x] === 1, at)
      else cutCorners(cell, values, at)
      for (let sy = 0; sy < factor; sy++) {
        result.values.set(
          cell.subarray(sy * factor * 4, (sy + 1) * factor * 4), ((y * factor + sy) * w * factor + x * factor) * 4,
        )
      }
    }
  }
  return result
}

type Around = (dx: number, dy: number) => number

function shade(cell: Float32Array, v: Float32Array, at: Around) {
  const e = at(0, 0)
  const near = (dx: number, dy: number) => {
    const c = at(dx, dy)
    return { c, share: unit((2 * same - gap(v, e, c)) / same) }
  }
  const half = factor / 2
  for (const [dx, dy] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) {
    const across = near(dx, 0)
    const down = near(0, dy)
    const corner = near(dx, dy)
    for (let c = 0; c < 4; c++) {
      const own = v[e + c]
      const a = (v[across.c + c] - own) * across.share
      const b = (v[down.c + c] - own) * down.share
      const d = (v[corner.c + c] - own) * corner.share
      for (let sy = 0; sy < half; sy++) {
        for (let sx = 0; sx < half; sx++) {
          const tx = (sx + 0.5) / factor
          const ty = (sy + 0.5) / factor
          const column = dx < 0 ? half - 1 - sx : half + sx
          const row = dy < 0 ? half - 1 - sy : half + sy
          cell[(row * factor + column) * 4 + c] = own + a * tx * (1 - ty) + (b * (1 - tx) + d * tx) * ty
        }
      }
    }
  }
}

function cutCorners(cell: Float32Array, v: Float32Array, at: Around) {
  const e = at(0, 0)
  const difference = (a: number, b: number) => gap(v, a, b)
  const alike = (a: number, b: number) => gap(v, a, b) <= same
  let base: Float32Array | null = null
  const most = new Float32Array(factor * factor)
  for (let turn = 0; turn < 4; turn++) {
    const n: Around = (dx, dy) =>
      turn === 0 ? at(dx, dy) : turn === 1 ? at(-dy, dx) : turn === 2 ? at(-dx, -dy) : at(dy, -dx)
    const right = n(1, 0)
    if (alike(e, right)) continue
    const below = n(0, 1)
    if (alike(e, below)) continue
    const [above, left, corner, upper, lower] = [n(0, -1), n(-1, 0), n(1, 1), n(1, -1), n(-1, 1)]
    const [right2, rightLow, below2, belowRight] = [n(2, 0), n(2, 1), n(0, 2), n(1, 2)]
    const along =
      difference(e, upper) + difference(e, lower) + difference(corner, below2) + difference(corner, right2) +
      4 * difference(below, right)
    const across =
      difference(below, left) + difference(below, belowRight) + difference(right, rightLow) +
      difference(right, above) + 4 * difference(e, corner)
    if (!(along < across)) continue
    const isStep =
      alike(e, upper) || alike(e, lower) ||
      (!alike(right, above) && !alike(right, upper)) || (!alike(below, left) && !alike(below, lower)) ||
      (alike(e, corner) &&
        ((!alike(right, right2) && !alike(right, rightLow)) || (!alike(below, below2) && !alike(below, belowRight))))
    if (!isStep) continue
    const flat = difference(right, lower)
    const tall = difference(below, upper)
    const isShallow = 2 * flat <= tall && !alike(e, lower) && !alike(left, lower)
    const isSteep = flat >= 2 * tall && !alike(e, upper) && !alike(above, upper)
    const ink = difference(e, right) <= difference(e, below) ? right : below
    const last = factor - 1
    base ??= cell.slice()
    for (let sy = 0; sy < factor; sy++) {
      for (let sx = 0; sx < factor; sx++) {
        const i = sy * factor + sx
        const share = Math.max(slanted[i], isShallow ? shallow[i] : 0, isSteep ? steep[i] : 0)
        const place = [
          i, sx * factor + last - sy, (last - sy) * factor + last - sx, (last - sx) * factor + sy,
        ][turn]
        if (share <= most[place]) continue
        most[place] = share
        for (let c = 0; c < 4; c++) {
          cell[place * 4 + c] = base[place * 4 + c] + (v[ink + c] - base[place * 4 + c]) * share
        }
      }
    }
  }
}

function contour(cell: Float32Array, v: Float32Array, isSmoothed: boolean, at: Around) {
  const e = at(0, 0)
  let [dark, bright, far] = [e, e, e]
  for (let dy = -1; dy <= 1; dy++) {
    for (let dx = -1; dx <= 1; dx++) {
      const c = at(dx, dy)
      if (light(v, c) < light(v, dark)) dark = c
      if (light(v, c) > light(v, bright)) bright = c
      if (gap(v, e, c) > gap(v, e, far)) far = c
    }
  }
  const from = isSmoothed ? dark : e
  const to = isSmoothed ? bright : far
  let length = 0
  for (let c = 0; c < 4; c++) length += (v[to + c] - v[from + c]) ** 2
  length = Math.max(0.0001, length)
  for (let sy = 0; sy < factor; sy++) {
    for (let sx = 0; sx < factor; sx++) {
      let t = 0
      for (let j = 0; j < 4; j++) {
        for (let i = 0; i < 4; i++) {
          const c = at(curves[sx].shift + i - 1, curves[sy].shift + j - 1)
          const weight = curves[sx].weights[i] * curves[sy].weights[j]
          for (let k = 0; k < 4; k++) t += v[c + k] * weight * (v[to + k] - v[from + k])
        }
      }
      for (let k = 0; k < 4; k++) t -= v[from + k] * (v[to + k] - v[from + k])
      const share = unit(0.5 + (t / length - 0.5) * 3)
      const i = (sy * factor + sx) * 4
      for (let c = 0; c < 4; c++) {
        const base = isSmoothed ? v[from + c] : cell[i + c]
        cell[i + c] = base + (v[to + c] - base) * share
      }
    }
  }
}
