import { rect, R, type Size } from '../geometry'

export class Fault extends Error {}

export const damaged = 'The skin file is damaged or incomplete'
export const fileLimit = 16 << 20
export const pixelLimit = 128 << 20
export const fits = (width: number, height: number) =>
  Math.max(width, height) <= 16384 && width * height <= 8192 * 8192

export type Loop = number[]
type Mode = 'over' | 'out' | 'in'

export class Picture {
  constructor(
    readonly width: number,
    readonly height: number,
    readonly data = new Uint8ClampedArray(width * height * 4),
  ) {}
  get size(): Size {
    return { w: this.width, h: this.height }
  }
  crop(r: R) {
    const x = Math.max(0, Math.floor(r.x))
    const y = Math.max(0, Math.floor(r.y))
    const w = Math.min(this.width, Math.ceil(r.maxX)) - x
    const h = Math.min(this.height, Math.ceil(r.maxY)) - y
    if (!(w > 0 && h > 0)) return null
    if (w === this.width && h === this.height) return this
    const part = new Picture(w, h)
    for (let row = 0; row < h; row++) {
      const from = ((y + row) * this.width + x) * 4
      part.data.set(this.data.subarray(from, from + w * 4), row * w * 4)
    }
    return part
  }
  get average() {
    const sums = [0, 0, 0, 0]
    for (let i = 0; i < this.data.length; i++) sums[i & 3] += this.data[i]
    return sums.map(sum => Math.round(sum / (this.width * this.height)))
  }
}

export class Sheet {
  readonly picture: Picture
  mask: Uint8Array | null = null
  mode: Mode = 'over'
  constructor(
    width: number,
    height: number,
    private readonly density: number,
  ) {
    this.picture = new Picture(width, height)
  }
  clip(loops: Loop[], smooth: boolean) {
    this.mask = cover(loops, this.picture.width, this.picture.height, this.density, smooth)
  }
  draw(image: Picture, r: R) {
    const { width, height } = image
    this.paint(r, (x, y) => {
      const column = Math.min(width - 1, Math.max(0, Math.floor(((x - r.x) / r.w) * width)))
      const row = Math.min(height - 1, Math.max(0, Math.floor(((y - r.y) / r.h) * height)))
      return (row * width + column) * 4
    }, image.data)
  }
  fill(color: number, r = rect(0, 0, 16384, 16384)) {
    this.paint(r, () => 0, new Uint8ClampedArray([color >> 16, (color >> 8) & 255, color & 255, 255]))
  }
  private paint(r: R, place: (x: number, y: number) => number, source: Uint8ClampedArray) {
    const { density, mask, mode } = this
    const { width, height, data } = this.picture
    const left = Math.max(0, Math.ceil(r.x * density - 0.5))
    const right = Math.min(width, Math.ceil(r.maxX * density - 0.5))
    const top = Math.max(0, Math.ceil(r.y * density - 0.5))
    const bottom = Math.min(height, Math.ceil(r.maxY * density - 0.5))
    if (mode === 'in') {
      const { data: kept } = this.picture
      for (let i = 0; i < kept.length; i += 4) {
        const x = (i >> 2) % width
        const y = Math.floor((i >> 2) / width)
        if (x < left || x >= right || y < top || y >= bottom) kept.fill(0, i, i + 4)
      }
    }
    for (let y = top; y < bottom; y++) {
      for (let x = left; x < right; x++) {
        const from = place((x + 0.5) / density, (y + 0.5) / density)
        const to = (y * width + x) * 4
        const share = mask ? mask[y * width + x] / 255 : 1
        const alpha = (source[from + 3] / 255) * share
        const keep = mode === 'in' ? alpha : 1 - alpha
        const add = mode === 'over' ? share : 0
        for (let c = 0; c < 4; c++) data[to + c] = data[to + c] * keep + source[from + c] * add
      }
    }
  }
}

export function compose({ w, h }: Size, density: number, body: (sheet: Sheet) => void) {
  if (!(w >= 1 && w <= 16384 && h >= 1 && h <= 16384)) return null
  const width = Math.floor(w) * density
  const height = Math.floor(h) * density
  if (!fits(width, height)) return null
  const sheet = new Sheet(width, height, density)
  body(sheet)
  return sheet.picture
}

export function cover(loops: Loop[], width: number, height: number, scale: number, smooth: boolean) {
  const lines = smooth ? 8 : 1
  const edges: number[] = []
  for (const loop of loops) {
    for (let i = 0; i < loop.length; i += 2) {
      const next = (i + 2) % loop.length
      if (loop[i + 1] !== loop[next + 1]) {
        edges.push(loop[i] * scale, loop[i + 1] * scale, loop[next] * scale, loop[next + 1] * scale)
      }
    }
  }
  const result = new Uint8Array(width * height)
  const row = new Float32Array(width)
  for (let y = 0; y < height; y++) {
    row.fill(0)
    for (let line = 0; line < lines; line++) {
      const at = y + (line + 0.5) / lines
      const hits: [number, number][] = []
      for (let i = 0; i < edges.length; i += 4) {
        const y0 = edges[i + 1]
        const y1 = edges[i + 3]
        if (y0 <= at === y1 <= at) continue
        hits.push([edges[i] + ((at - y0) / (y1 - y0)) * (edges[i + 2] - edges[i]), y1 > y0 ? 1 : -1])
      }
      hits.sort((a, b) => a[0] - b[0])
      let turns = 0
      for (let i = 0; i + 1 < hits.length; i++) {
        turns += hits[i][1]
        if (turns === 0) continue
        const from = Math.min(width, Math.max(0, hits[i][0]))
        const to = Math.min(width, Math.max(0, hits[i + 1][0]))
        if (smooth) {
          for (let x = Math.floor(from); x < to; x++) row[x] += (Math.min(to, x + 1) - Math.max(from, x)) / lines
        } else {
          for (let x = Math.ceil(from - 0.5); x < to - 0.5; x++) row[x] = 1
        }
      }
    }
    for (let x = 0; x < width; x++) result[y * width + x] = Math.min(255, Math.round(row[x] * 255))
  }
  return result
}

export class Pixels {
  readonly values: Float32Array
  constructor(
    readonly width: number,
    readonly height: number,
    values?: Float32Array,
  ) {
    this.values = values ?? new Float32Array(width * height * 4)
  }
  static of({ width, height, data }: Picture) {
    const result = new Pixels(width, height)
    const { values } = result
    for (let i = 0; i < data.length; i += 4) {
      const alpha = data[i + 3]
      if (alpha === 0) continue
      for (let c = 0; c < 3; c++) values[i + c] = Math.min(1, data[i + c] / alpha)
      values[i + 3] = alpha / 255
    }
    return result
  }
  get picture() {
    const result = new Picture(this.width, this.height)
    const { values } = this
    for (let i = 0; i < values.length; i += 4) {
      const alpha = Math.min(1, Math.max(0, values[i + 3]))
      for (let c = 0; c < 3; c++) result.data[i + c] = Math.min(1, Math.max(0, values[i + c])) * alpha * 255
      result.data[i + 3] = alpha * 255
    }
    return result
  }
  copy() {
    return new Pixels(this.width, this.height, this.values.slice())
  }
  cropped(x: number, y: number, width: number, height: number) {
    const part = new Pixels(width, height)
    for (let row = 0; row < height; row++) {
      const from = ((y + row) * this.width + x) * 4
      part.values.set(this.values.subarray(from, from + width * 4), row * width * 4)
    }
    return part
  }
  surrounded(by: Pixels, x: number, y: number, border: number) {
    const result = new Pixels(this.width + border * 2, this.height + border * 2)
    for (let row = 0; row < result.height; row++) {
      const fromY = Math.min(by.height - 1, Math.max(0, y + row - border))
      for (let column = 0; column < result.width; column++) {
        const from = (fromY * by.width + Math.min(by.width - 1, Math.max(0, x + column - border))) * 4
        for (let c = 0; c < 4; c++) result.values[(row * result.width + column) * 4 + c] = by.values[from + c]
      }
    }
    result.paste(this, border, border)
    return result
  }
  paste(part: Pixels, x: number, y: number) {
    for (let row = 0; row < part.height; row++) {
      const from = row * part.width * 4
      this.values.set(part.values.subarray(from, from + part.width * 4), ((y + row) * this.width + x) * 4)
    }
  }
  cut(outline: Loop[], factor: number) {
    const shares = cover(outline, this.width, this.height, factor, true)
    for (let i = 0; i < shares.length; i++) this.values[i * 4 + 3] = shares[i] / 255
  }
  hide(clear: boolean[], factor: number) {
    const { width, height } = this
    for (let y = 0; y < height; y++) {
      for (let x = 0; x < width; x++) {
        if (clear[Math.floor(y / factor) * (width / factor) + Math.floor(x / factor)]) {
          this.values[(y * width + x) * 4 + 3] = 0
        }
      }
    }
  }
  get isSolid() {
    for (let i = 3; i < this.values.length; i += 4) if (this.values[i] !== 1) return false
    return true
  }

  bled(): Pixels {
    if (this.isSolid) return this
    const { width, height } = this
    const result = this.copy()
    let known = new Uint8Array(width * height)
    for (let i = 0; i < known.length; i++) known[i] = this.values[i * 4 + 3] > 0 ? 1 : 0
    for (let round = 0; round < 4; round++) {
      const before = known
      known = before.slice()
      const source = result.values.slice()
      for (let y = 0; y < height; y++) {
        for (let x = 0; x < width; x++) {
          if (before[y * width + x]) continue
          let count = 0
          const sum = [0, 0, 0]
          for (let ny = Math.max(0, y - 1); ny <= Math.min(height - 1, y + 1); ny++) {
            for (let nx = Math.max(0, x - 1); nx <= Math.min(width - 1, x + 1); nx++) {
              if (!before[ny * width + nx]) continue
              for (let c = 0; c < 3; c++) sum[c] += source[(ny * width + nx) * 4 + c]
              count++
            }
          }
          if (count === 0) continue
          for (let c = 0; c < 3; c++) result.values[(y * width + x) * 4 + c] = sum[c] / count
          known[y * width + x] = 1
        }
      }
    }
    return result
  }
  halved(factor: number) {
    const result = new Pixels(Math.floor(this.width / factor), Math.floor(this.height / factor))
    const share = 1 / (factor * factor)
    for (let y = 0; y < result.height * factor; y++) {
      for (let x = 0; x < result.width * factor; x++) {
        const from = (y * this.width + x) * 4
        const to = (Math.floor(y / factor) * result.width + Math.floor(x / factor)) * 4
        for (let c = 0; c < 4; c++) result.values[to + c] += this.values[from + c] * share
      }
    }
    return result
  }
}

type AnyCanvas = OffscreenCanvas | HTMLCanvasElement
export type Brush = OffscreenCanvasRenderingContext2D | CanvasRenderingContext2D

export function brush(width: number, height: number): Brush {
  let canvas: AnyCanvas
  if (typeof OffscreenCanvas === 'undefined') {
    canvas = document.createElement('canvas')
    canvas.width = width
    canvas.height = height
  } else {
    canvas = new OffscreenCanvas(width, height)
  }
  return canvas.getContext('2d', { willReadFrequently: true }) as Brush
}

export async function png(picture: Picture): Promise<Blob | null> {
  const { width, height, data } = picture
  const context = brush(width, height)
  const image = context.createImageData(width, height)
  for (let i = 0; i < data.length; i += 4) {
    const alpha = data[i + 3]
    if (alpha === 0) continue
    for (let c = 0; c < 3; c++) image.data[i + c] = (data[i + c] * 255) / alpha
    image.data[i + 3] = alpha
  }
  context.putImageData(image, 0, 0)
  const { canvas } = context
  if ('convertToBlob' in canvas) return canvas.convertToBlob({ type: 'image/png' })
  return new Promise(done => canvas.toBlob(done, 'image/png'))
}

export async function decode(bytes: Uint8Array<ArrayBuffer>): Promise<Picture | null> {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength)
  const size = measure(bytes, view)
  if (!size || !(size.w > 0 && size.h > 0) || !fits(size.w, size.h)) return null
  if (view.getUint16(0) === 0x424d) {
    const picture = bitmap(bytes, view)
    if (picture) return picture
  }
  let image: ImageBitmap
  try {
    image = await createImageBitmap(new Blob([bytes]))
  } catch {
    return null
  }
  const { width, height } = image
  if (!fits(width, height)) return null
  const context = brush(width, height)
  context.drawImage(image, 0, 0)
  image.close()
  const { data } = context.getImageData(0, 0, width, height)
  for (let i = 0; i < data.length; i += 4) {
    const alpha = data[i + 3]
    if (alpha < 255) for (let c = 0; c < 3; c++) data[i + c] = (data[i + c] * alpha) / 255
  }
  return new Picture(width, height, data)
}

function measure(bytes: Uint8Array, view: DataView): Size | null {
  if (bytes.length < 30) return null
  const start = view.getUint32(0)
  if (start >>> 16 === 0x424d) {
    if (view.getUint32(14, true) === 12) return { w: view.getUint16(18, true), h: view.getUint16(20, true) }
    return { w: view.getInt32(18, true), h: Math.abs(view.getInt32(22, true)) }
  }
  if (start === 0x89504e47) return { w: view.getUint32(16), h: view.getUint32(20) }
  if (start === 0x47494638) return { w: view.getUint16(6, true), h: view.getUint16(8, true) }
  if (start === 0x52494646 && view.getUint32(8) === 0x57454250) {
    const kind = view.getUint32(12)
    if (kind === 0x56503858) {
      return { w: (view.getUint32(24, true) & 0xffffff) + 1, h: (view.getUint32(26, true) >>> 8) + 1 }
    }
    if (kind === 0x5650384c) {
      const packed = view.getUint32(21, true)
      return { w: (packed & 0x3fff) + 1, h: ((packed >>> 14) & 0x3fff) + 1 }
    }
    return { w: view.getUint16(26, true) & 0x3fff, h: view.getUint16(28, true) & 0x3fff }
  }
  if (start >>> 16 === 0xffd8) {
    let at = 2
    while (at + 9 < bytes.length) {
      if (bytes[at] !== 0xff) return null
      const kind = bytes[at + 1]
      if (kind === 0xff) {
        at++
        continue
      }
      if (kind >= 0xc0 && kind <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(kind)) {
        return { w: view.getUint16(at + 7), h: view.getUint16(at + 5) }
      }
      at += 2 + view.getUint16(at + 2)
    }
  }
  return null
}

// Browsers refuse bitmaps that are cut short, and many old skins hold one. What is missing stays black.
function bitmap(bytes: Uint8Array, view: DataView): Picture | null {
  const header = view.getUint32(14, true)
  const isOld = header === 12
  if ((!isOld && header < 40) || bytes.length < 14 + header) return null
  const width = isOld ? view.getUint16(18, true) : view.getInt32(18, true)
  const tall = isOld ? view.getUint16(20, true) : view.getInt32(22, true)
  const bits = view.getUint16(isOld ? 24 : 28, true)
  const packing = isOld ? 0 : view.getUint32(30, true)
  const height = Math.abs(tall)
  const start = view.getUint32(10, true)
  const picture = new Picture(width, height)
  const { data } = picture
  for (let i = 3; i < data.length; i += 4) data[i] = 255
  const line = (row: number) => (tall < 0 ? row : height - 1 - row) * width * 4

  if (bits <= 8) {
    if (![1, 4, 8].includes(bits) || ![0, bits === 8 ? 1 : 2].includes(packing)) return null
    const step = isOld ? 3 : 4
    const table = 14 + header
    const most = Math.min(1 << bits, (isOld ? 0 : view.getUint32(46, true)) || 1 << bits)
    const count = Math.min(most, Math.floor((Math.min(bytes.length, Math.max(start, table)) - table) / step))
    if (count < 1) return null
    const put = (to: number, index: number) => {
      const from = table + Math.min(count - 1, index) * step
      for (let c = 0; c < 3; c++) data[to + c] = bytes[from + 2 - c]
    }
    if (packing === 0) {
      const stride = Math.ceil((width * bits) / 32) * 4
      for (let row = 0; row < height && start + (row + 1) * stride <= bytes.length; row++) {
        for (let x = 0; x < width; x++) {
          const byte = bytes[start + row * stride + ((x * bits) >> 3)]
          put(line(row) + x * 4, (byte >> (8 - bits - ((x * bits) & 7))) & ((1 << bits) - 1))
        }
      }
      return picture
    }
    for (let i = 0; i < width * height; i++) put(i * 4, 0)
    const set = (x: number, row: number, index: number) => {
      if (x < width && row < height) put(line(row) + x * 4, index)
    }
    let [x, row, at] = [0, 0, start]
    while (at + 1 < bytes.length && row < height) {
      const amount = bytes[at]
      const value = bytes[at + 1]
      at += 2
      if (amount > 0) {
        for (let i = 0; i < amount; i++) set(x++, row, bits === 8 ? value : i & 1 ? value & 15 : value >> 4)
      } else if (value === 0) {
        x = 0
        row++
      } else if (value === 1) {
        break
      } else if (value === 2) {
        x += bytes[at] ?? 0
        row += bytes[at + 1] ?? 0
        at += 2
      } else {
        for (let i = 0; i < value; i++) {
          const byte = bytes[at + (bits === 8 ? i : i >> 1)] ?? 0
          set(x++, row, bits === 8 ? byte : i & 1 ? byte & 15 : byte >> 4)
        }
        at += (Math.ceil((bits === 8 ? value : value / 2) / 2)) * 2
      }
    }
    return picture
  }

  if (![16, 24, 32].includes(bits) || (packing !== 0 && packing !== 3)) return null
  const stride = Math.ceil((width * bits) / 32) * 4
  let masks = bits === 16 ? [0x7c00, 0x3e0, 0x1f, 0] : [0xff0000, 0xff00, 0xff, 0]
  if (packing === 3 && bits !== 24) {
    if (bytes.length < 66) return null
    masks = [54, 58, 62].map(at => view.getUint32(at, true))
    masks.push(header >= 56 && bytes.length >= 70 ? view.getUint32(66, true) : 0)
  }
  const fields = masks.map(mask => {
    const shift = mask ? 31 - Math.clz32(mask & -mask) : 0
    return { mask, shift, most: mask >>> shift }
  })
  for (let row = 0; row < height && start + (row + 1) * stride <= bytes.length; row++) {
    for (let x = 0; x < width; x++) {
      const from = start + row * stride + (x * bits) / 8
      const to = line(row) + x * 4
      if (bits === 24) {
        for (let c = 0; c < 3; c++) data[to + c] = bytes[from + 2 - c]
        continue
      }
      const value = bits === 16 ? view.getUint16(from, true) : view.getUint32(from, true)
      const alpha = fields[3].mask ? ((value & fields[3].mask) >>> fields[3].shift) / fields[3].most : 1
      for (let c = 0; c < 3; c++) {
        const { mask, shift, most } = fields[c]
        const part = (value & mask) >>> shift
        data[to + c] = (bits === 16 && packing === 0 ? part * 8 : (part * 255) / (most || 1)) * alpha
      }
      data[to + 3] = alpha * 255
    }
  }
  return picture
}
