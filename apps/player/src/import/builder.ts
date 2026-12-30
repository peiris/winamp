import { rect, type R, type Size } from '../geometry'
import { Bolts, type Spot } from './bolts'
import { Enhancer, factor, tilesFor, type Piece } from './enhance'
import { readLabels, type Label } from './lettering'
import { Fault, fileLimit, fits, pixelLimit, Pixels, png, type Loop, type Picture } from './picture'

export type SkinWindow = 'player' | 'windowshade' | 'playlist' | 'library' | 'video'
export type Options = Record<string, unknown>
interface Part extends Options {
  frame: number[]
  layer: number
}
export interface Source {
  names: string[]
  read(name: string, limit: number): Promise<Uint8Array<ArrayBuffer>>
}

// The "@" reaches into the next cell, so the space comes from the last one.
export const characters = [
  'ABCDEFGHIJKLMNOPQRSTUVWXYZ"@\u{E000}\u{E001} ', '0123456789….:()-\'!_+\\/[]^&%,=$#', 'ÅÖÄ?*',
]
export const hex = (values: number[]) =>
  '#' + values.slice(0, 3).map(value => Math.min(255, Math.max(0, value)).toString(16).padStart(2, '0')).join('')
    .toUpperCase()
export const color = (text: string) => {
  const digits = text.startsWith('#') ? text.slice(1) : text
  return /^[0-9a-f]{6}$/i.test(digits) ? parseInt(digits, 16) : null
}
export const average = (image: Picture) => {
  const [r, g, b, alpha] = image.average
  return hex([r, g, b].map(value => Math.min(255, Math.floor((value * 255) / Math.max(1, alpha)))))
}
export const opacity = (image: Picture) => image.average[3] / 255

const luminance = (text: string) => {
  const value = color(text) ?? 0
  const [r, g, b] = [value >> 16, (value >> 8) & 255, value & 255].map(part =>
    part / 255 <= 0.04045 ? part / 255 / 12.92 : ((part / 255 + 0.055) / 1.055) ** 2.4)
  return 0.2126 * r + 0.7152 * g + 0.0722 * b
}
export const contrast = (a: string, b: string) => {
  const light = [luminance(a) + 0.05, luminance(b) + 0.05]
  return Math.max(...light) / Math.min(...light)
}
const area = (image: Picture) => image.width * image.height
const isNumbers = (value: unknown): value is number[] =>
  Array.isArray(value) && value.every(item => typeof item === 'number')

export class Builder {
  readonly files = new Map<string, Blob>()
  readonly colors: Record<string, string | string[] | undefined> = {}
  readonly art = new Map<string, Options | 'none'>()
  readonly fonts = new Map<string, Options>()
  readonly windows = new Map<SkinWindow, Options & { size: number[]; drawer?: number }>()
  readonly parts = new Map<SkinWindow, Map<string, Part>>()
  private written = new Map<Picture, string>()
  private images = new Map<string, Picture>()
  private labels: Label[] = []
  private outlines = new Map<Picture, Loop[]>()
  private clear = new Map<Picture, boolean[]>()
  private pixels = pixelLimit

  constructor(
    readonly scale: number,
    readonly density: number,
    private readonly progress: (share: number) => void,
  ) {}

  write(image: Picture) {
    const known = this.written.get(image)
    if (known) return known
    this.pixels -= area(image)
    if (this.pixels < 0) throw new Fault('The pictures in this skin are too large')
    const name = `images/${this.images.size + 1}.png`
    this.images.set(name, image)
    this.written.set(image, name)
    return name
  }
  shape(image: Picture, outline: Loop[]) {
    this.outlines.set(image, outline)
  }
  hide(image: Picture, pixels: boolean[]) {
    this.clear.set(image, pixels)
  }
  add(name: string, image: Picture | null, options: Options = {}) {
    if (!image || this.art.has(name)) return
    this.art.set(name, { image: this.write(image), scale: 1 / this.scale, smooth: true, ...options })
  }
  private file(name: string) {
    const options = this.art.get(name)
    return options && options !== 'none' ? (options.image as string) : null
  }
  label(words: string, names: string[], area: R, more: { row?: string; isTitle?: boolean; isIcon?: boolean } = {}) {
    const files = names.flatMap(name => this.file(name) ?? []).filter(file => {
      const image = this.images.get(file)
      return image && rect(0, 0, image.width, image.height).holds(area)
    })
    if (files.length > 0) this.labels.push({ words: words.split(','), files, area, ...more })
  }
  open(window: SkinWindow, { w, h }: Size, options: Options = {}) {
    this.windows.set(window, { size: [w, h], scale: this.scale, ...options })
    this.parts.set(window, new Map())
  }
  has(name: string, window: SkinWindow) {
    return this.parts.get(window)?.has(name) ?? false
  }
  place(name: string, window: SkinWindow, { x, y, w, h }: R, options: Options = {}) {
    const parts = this.parts.get(window)
    parts?.set(name, { frame: [x, y, w, h], layer: -90 + parts.size * 0.2, ...options })
  }
  move(name: string, window: SkinWindow, { x, y, w, h }: R) {
    const part = this.parts.get(window)?.get(name)
    if (part) part.frame = [x, y, w, h]
  }
  raise(window: SkinWindow, test: (name: string) => boolean) {
    for (const [name, part] of this.parts.get(window) ?? []) {
      if (test(name)) part.layer = Math.max(50, Math.min(100, part.layer + 100))
    }
  }
  resize(window: SkinWindow, height: number, drawer: number, width: number) {
    const options = this.windows.get(window)
    const parts = this.parts.get(window)
    if (!options || !parts) return
    options.size = [width, height]
    options.drawer = drawer
    for (const [name, { frame }] of parts) {
      const over = frame[1] + frame[3] - height
      if (over <= 0.01) continue
      if (over >= 8 || frame[1] <= over) parts.delete(name)
      else frame[1] -= over
    }
  }
  close(window: SkinWindow) {
    this.windows.delete(window)
    this.parts.delete(window)
  }

  // Some skins never gave lists a color that shows, or leaned on one Winamp filled in.
  private fixColors() {
    for (const [ink, surface] of [
      ['listText', 'list'], ['listPlayingText', 'list'], ['selectionText', 'selection'], ['displayText', 'display'],
    ]) {
      const face = this.colors[surface]
      const text = this.colors[ink]
      if (typeof face !== 'string' || (typeof text === 'string' && contrast(text, face) >= 2.2)) continue
      this.colors[ink] = contrast('#FFFFFF', face) > 4 ? '#FFFFFF' : '#000000'
    }
  }

  private backdrops() {
    const result = new Map<string, Spot>()
    for (const parts of this.parts.values()) {
      const pictures = [...parts].flatMap(([name, { frame: [x, y, w, h] }]) => {
        const file = name.startsWith('picture.') ? this.file(name) : null
        const image = file ? this.images.get(file) : null
        if (!file || image?.width !== Math.floor(w) || image.height !== Math.floor(h) || h <= 60) return []
        return [{ file, frame: rect(x, y, w, h) }]
      })
      for (const [name, part] of parts) {
        const [x, y, w, h] = part.frame
        const under = pictures.find(({ frame }) =>
          frame.holds(rect(x, y, w, h)) && !(frame.x === x && frame.y === y && frame.w === w && frame.h === h))
        if (!under) continue
        for (const base of [name, 'groove.' + name]) {
          for (const state of ['', ':pressed', ':on']) {
            const file = this.file(base + state)
            if (!file) continue
            result.set(file, { file: under.file, x: Math.floor(x - under.frame.x), y: Math.floor(y - under.frame.y) })
          }
        }
      }
    }
    return result
  }

  private async enhance() {
    const { images } = this
    const cells = new Map<string, Size>()
    const tiles = new Set<string>()
    const letters = new Set<string>()
    for (const { image, cell } of this.fonts.values()) {
      if (typeof image !== 'string' || !isNumbers(cell)) continue
      letters.add(image)
      if (cell.every(Number.isInteger)) cells.set(image, { w: cell[0], h: cell[1] })
    }
    for (const options of this.art.values()) {
      if (options === 'none') continue
      const file = options.image as string
      const image = images.get(file)
      if (options.tile === true) tiles.add(file)
      const frames = Number(options.frames ?? 1)
      if (frames <= 1 || !image) continue
      const across = options.direction === 'across'
      cells.set(file, {
        w: Math.max(1, Math.floor(image.width / (across ? frames : 1))),
        h: Math.max(1, Math.floor(image.height / (across ? 1 : frames))),
      })
    }
    const plain = new Set<string>()
    let budget = 16_000_000
    const sorted = [...images].sort(([, a], [, b]) => area(a) - area(b))
    for (const [file, image] of sorted) {
      const cell = cells.get(file)
      const count = cell
        ? Math.max(1, Math.floor(image.width / cell.w)) * Math.max(1, Math.floor(image.height / cell.h)) : 1
      if (area(image) > 2_500_000 || area(image) > budget || count > 4096) plain.add(file)
      else budget -= area(image)
    }
    const labels = this.labels.map(label => ({ ...label, files: label.files.filter(file => !plain.has(file)) }))
    const labelled = new Set(labels.flatMap(({ files }) => files))
    const { marks, isRendered } = await readLabels(
      labels, new Map([...labelled].map(file => [file, Pixels.of(images.get(file)!)])),
    )
    const backdrops = new Map([...this.backdrops()].filter(([file, spot]) => !plain.has(file) && !plain.has(spot.file)))
    const border = 8
    const pictures = new Map<string, Pixels>()
    for (const [file, image] of images) {
      if (!isRendered || plain.has(file) || (cells.has(file) && !backdrops.has(file)) || letters.has(file)) continue
      const pixels = Pixels.of(image)
      for (const mark of marks.get(file) ?? []) mark.erase(pixels)
      pictures.set(file, pixels)
    }
    const bolts = Bolts.find(pictures, backdrops, new Map([...cells].map(([file, { h }]) => [file, h])))
    const factors = new Map<string, number>()
    for (const file of plain) {
      const image = images.get(file)!
      const outline = this.outlines.get(image)
      const clear = this.clear.get(image)
      let picture = image
      if (outline || clear) {
        const pixels = Pixels.of(image)
        if (outline) pixels.cut(outline, 1)
        if (clear) pixels.hide(clear, 1)
        picture = pixels.picture
      }
      await this.save(file, picture)
      factors.set(file, 1)
    }

    const rest = sorted.filter(([file]) => !plain.has(file))
    const total = Math.max(1, rest.reduce((sum, [, image]) => sum + area(image), 0))
    let finished = 0
    const enhancer = new Enhancer(rest.reduce((sum, [file, image]) => {
      const cell = cells.get(file) ?? image.size
      return sum + tilesFor(cell) * Math.ceil(image.width / cell.w) * Math.ceil(image.height / cell.h)
    }, 0))
    try {
      while (rest.length > 0) {
        let size = 0
        let count = 0
        while (count < rest.length && (size += area(rest[count][1])) < 1 << 18) count++
        const batch = rest.splice(0, Math.max(1, count))
        const work = batch.reduce((sum, [, image]) => sum + area(image), 0)
        const pieces: Piece[] = []
        const places: { file: number; x: number; y: number }[] = []
        batch.forEach(([file, image], i) => {
          const pixels = Pixels.of(image)
          for (const mark of marks.get(file) ?? []) mark.erase(pixels)
          bolts?.erase(pixels, file)
          const { w, h } = cells.get(file) ?? image.size
          const spot = backdrops.get(file)
          const under = spot && images.has(spot.file) ? Pixels.of(images.get(spot.file)!) : null
          if (under) bolts?.erase(under, spot!.file)
          for (let y = 0; y < image.height; y += h) {
            for (let x = 0; x < image.width; x += w) {
              places.push({ file: i, x, y })
              const piece = pixels.cropped(x, y, Math.min(w, image.width - x), Math.min(h, image.height - y))
              pieces.push({
                pixels: under ? piece.surrounded(under, spot!.x, spot!.y, border) : piece,
                wraps: tiles.has(file), letters: letters.has(file),
              })
            }
          }
        })
        const sheets = new Map<number, Pixels>()
        const made = await enhancer.enlarge(pieces, share => this.progress((finished + share * work) / total))
        places.forEach((place, n) => {
          const [file, image] = batch[place.file]
          let part = made[n]
          if (backdrops.has(file)) {
            const edge = border * factor
            part = part.cropped(edge, edge, part.width - edge * 2, part.height - edge * 2)
          }
          if (part.width === image.width * factor && part.height === image.height * factor) {
            sheets.set(place.file, part)
            return
          }
          const sheet = sheets.get(place.file) ?? new Pixels(image.width * factor, image.height * factor)
          sheets.set(place.file, sheet)
          sheet.paste(part, place.x * factor, place.y * factor)
        })
        await Promise.all(batch.map(async ([file, image], i) => {
          const sheet = sheets.get(i)!
          for (const mark of marks.get(file) ?? []) mark.draw(sheet, factor)
          bolts?.draw(sheet, file, factor)
          const outline = this.outlines.get(image)
          if (outline) sheet.cut(outline, factor)
          const clear = this.clear.get(image)
          if (clear) sheet.hide(clear, factor)
          factors.set(file, await this.shrink(sheet, file))
        }))
        finished += work
      }
    } finally {
      enhancer.close()
    }
    this.enlarge(factors)
  }
  private enlarge(factors: Map<string, number>) {
    const grow = (options: Options | 'none', keys: string[]) => {
      if (options === 'none') return
      const by = factors.get(options.image as string)
      if (by === undefined) return
      for (const key of keys) {
        const value = options[key]
        if (typeof value === 'number') options[key] = value * by
        else if (isNumbers(value)) options[key] = value.map(item => item * by)
        else if (value && typeof value === 'object') {
          options[key] = Object.fromEntries(Object.entries(value).map(([name, item]) => [name, item * by]))
        }
      }
    }
    for (const options of this.art.values()) grow(options, ['scale', 'slice'])
    for (const options of this.fonts.values()) grow(options, ['cell', 'spacing', 'widths'])
  }
  private async shrink(sheet: Pixels, file: string) {
    let by = factor
    for (;;) {
      if (fits(sheet.width, sheet.height)) {
        const data = await png(sheet.picture)
        if (data && data.size <= fileLimit) {
          this.files.set(file, data)
          return by
        }
      }
      if (by === 1) throw new Fault('Couldn’t convert an image in the skin')
      by /= 2
      sheet = sheet.halved(2)
    }
  }
  private async save(file: string, image: Picture) {
    const data = await png(image)
    if (!data || data.size > fileLimit) throw new Fault('Couldn’t convert an image in the skin')
    this.files.set(file, data)
  }

  async finish(name: string, author: string) {
    this.fixColors()
    if (this.density === 1) {
      await this.enhance()
    } else {
      let count = 0
      for (const [file, image] of this.images) {
        this.progress(count++ / this.images.size)
        await this.save(file, image)
      }
      this.enlarge(new Map([...this.images.keys()].map(file => [file, this.density])))
    }
    const root: Options = {
      format: 1, name: [...name].slice(0, 60).join(''), author, colors: this.colors, art: Object.fromEntries(this.art),
      fonts: Object.fromEntries(this.fonts),
    }
    const others: Options = {}
    for (const [window, options] of this.windows) {
      const layout = { ...options, parts: Object.fromEntries(this.parts.get(window)!) }
      if (window === 'player') root.layout = layout
      else others[window] = layout
    }
    root.windows = others
    const text = JSON.stringify(root, (_, value: unknown) => {
      if (typeof value === 'number' && !Number.isFinite(value)) {
        throw new Fault('The skin has a number that is not valid')
      }
      return value && typeof value === 'object' && !Array.isArray(value)
        ? Object.fromEntries(Object.entries(value).sort(([a], [b]) => (a < b ? -1 : 1))) : value
    }, 2)
    this.files.set('skin.json', new Blob([text], { type: 'application/json' }))
    return this.files
  }
}
