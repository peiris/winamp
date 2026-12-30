import { Color } from '../gfx'
import type { Edges, Size } from '../geometry'
import { emptyContent, partNames, parts, SkinTheme, standardMenu, Tone, type MenuStyle, type SkinPart } from '../theme'
import { largestPoints, type SkinVisualizer } from '../visual/shader'
import { fileLimit } from './archive'
import { fits, motionValues, recognizes, SkinArt, SkinError, still, type Motion } from './art'
import { loadLetters, SkinGlyphs } from './font'
import { color, isNumber, isObject, numbers, SkinLayout, skinWindows, type Json, type SkinWindow } from './layout'
import { rowLayouts, type RowKind } from './rows'

const mix = (first: number, second: number, amount: number) =>
  [16, 8, 0].reduce((sum, shift) => {
    const a = (first >> shift) & 255
    const b = (second >> shift) & 255
    return sum | (Math.round(a + (b - a) * amount) << shift)
  }, 0)

function contrasting(surface: number, preferred: number | null = null) {
  const level = Color.hex(surface).luminance
  if (preferred !== null) {
    const ink = Color.hex(preferred).luminance
    if ((Math.max(level, ink) + 0.05) / (Math.min(level, ink) + 0.05) >= 4.5) return preferred
  }
  return level > 0.179 ? 0x000000 : 0xffffff
}

export const oneLine = (text: string) => text.replace(/[\p{Cc}\p{Zl}\p{Zp}]/gu, ' ').trim()

const imageTypes = ['svg', 'png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp']
const soundTypes = ['wav', 'aif', 'aiff', 'mp3', 'm4a', 'caf']
const settings = [
  'format', 'name', 'author', 'colors', 'corners', 'onePlayButton', 'art', 'layout', 'windows', 'fonts', 'sounds',
  'script', 'rows', 'menu', 'visualizers',
]

const isSafe = (path: unknown, types: string[]): path is string =>
  typeof path === 'string' &&
  path.length <= 200 &&
  /^[A-Za-z0-9_][A-Za-z0-9 _./-]*$/.test(path) &&
  path.split('/').every(piece => piece && !piece.startsWith('.')) &&
  types.includes(path.split('.').pop()!.toLowerCase())

interface ArtEntry {
  name: string
  image: string | null
  scale: number
  slice: number[]
  tile: boolean
  whole: boolean
  tint: boolean
  motion: Motion
}

interface FaceEntry {
  file: string
  scale: number
  rows: string[]
  cell: Size
  spacing: number
  widths: Map<string, number>
  height: number | null
  tint: boolean
}

export type Reader = (path: string) => Promise<Blob>

// A skin is a folder, or a zip of one, holding skin.json and the files it names.
export class SkinFile {
  readonly name: string
  readonly author: string
  readonly warnings: string[] = []
  readonly layouts: Partial<Record<SkinWindow, SkinLayout>> = {}
  script: string | null = null
  private colors: Partial<Record<SkinPart, number[]>> = {}
  private meter: number[] = []
  private corners: number | undefined
  private onePlayButton = false
  private margins: Partial<Record<SkinWindow, Edges>> = {}
  private art: ArtEntry[] = []
  private fonts = new Map<string, FaceEntry>()
  private sounds = new Map<string, string>()
  private rows: Partial<Record<RowKind, SkinLayout>> = {}
  private heights: Partial<Record<RowKind, number>> = {}
  private menu: MenuStyle = { ...standardMenu }
  private shaders: { visual: SkinVisualizer; images: string[] }[] = []

  constructor(text: string) {
    let root: unknown
    try {
      root = JSON.parse(text)
    } catch (error) {
      throw new SkinError('skin.json: ' + (error as Error).message)
    }
    if (!isObject(root)) throw new SkinError('skin.json must hold an object')
    if (isNumber(root.format) && root.format > 1) throw new SkinError('This skin needs a newer version of Winamp')
    this.name = oneLine(typeof root.name === 'string' ? root.name : '')
    if (!this.name || [...this.name].length > 60) {
      throw new SkinError('skin.json: "name" must have 1 to 60 characters')
    }
    this.author = oneLine(typeof root.author === 'string' ? root.author : '').slice(0, 200)
    for (const key of Object.keys(root).sort()) {
      if (!settings.includes(key)) this.warnings.push(`"${key}" is not a known setting`)
    }
    if (root.corners !== undefined) {
      if (!isNumber(root.corners) || root.corners < 0 || root.corners > 12) {
        throw new SkinError('skin.json: "corners" must be a number from 0 to 12')
      }
      this.corners = root.corners
    }
    if (root.onePlayButton !== undefined) {
      if (typeof root.onePlayButton !== 'boolean') {
        throw new SkinError('skin.json: "onePlayButton" must be true or false')
      }
      this.onePlayButton = root.onePlayButton
    }
    const object = (key: string) => {
      const value = root[key] ?? {}
      if (!isObject(value)) throw new SkinError(`skin.json: "${key}" must be an object`)
      return Object.entries(value).sort(([a], [b]) => (a < b ? -1 : 1))
    }
    this.readColors(object('colors'))
    this.readArt(object('art'))
    this.readFonts(object('fonts'))
    this.readSounds(object('sounds'))
    if (root.script !== undefined) {
      if (!isSafe(root.script, ['js'])) {
        throw new SkinError('skin.json: "script" needs a .js file inside the skin folder')
      }
      this.script = root.script
    }
    if (root.layout !== undefined) this.layouts.player = SkinLayout.read(root.layout, 'player', this.warnings)
    this.readWindows(object('windows'))
    this.readRows(object('rows'))
    this.readMenu(object('menu'))
    this.readShaders(root.visualizers ?? [])
    for (const layout of [...Object.values(this.layouts), ...Object.values(this.rows)]) {
      for (const part of layout.parts) {
        if (part.font && !this.fonts.has(part.font)) {
          throw new SkinError(`skin.json: "${part.name}" uses font "${part.font}", which is not in "fonts"`)
        }
      }
    }
  }

  // Everything an installed copy needs.
  get files() {
    return [
      ...new Set([
        ...this.art.flatMap(entry => entry.image ?? []), ...[...this.fonts.values()].map(face => face.file),
        ...this.sounds.values(), ...(this.script ? [this.script] : []),
        ...this.shaders.flatMap(({ visual, images }) => [visual.file, ...images]),
      ]),
    ].sort()
  }

  private readRows(entries: [string, unknown][]) {
    for (const [key, value] of entries) {
      const kind = key as RowKind
      if (!rowLayouts.includes(kind)) {
        throw new SkinError(`skin.json: rows can hold "playlist", "player" and "library", not "${key}"`)
      }
      if (isObject(value) && Object.keys(value).length === 1 && value.height !== undefined) {
        const { height } = value
        if (!isNumber(height) || height < 14 || height > 200) {
          throw new SkinError(`skin.json: rows.${key} needs a height from 14 to 200`)
        }
        this.setHeight(kind, height)
        continue
      }
      const row = SkinLayout.read(value, 'playlist', this.warnings, kind)
      if (row.size.h > 200) throw new SkinError(`skin.json: rows.${key} can be up to 200 tall`)
      this.rows[kind] = row
      this.setHeight(kind, row.size.h)
    }
  }
  private setHeight(kind: RowKind, height: number) {
    this.heights[kind] = height
    this.layouts[kind as SkinWindow]?.setRow(height)
  }

  private readMenu(entries: [string, unknown][]) {
    const known: Record<string, [number, number]> = {
      row: [12, 80], separator: [1, 40], edge: [0, 60], text: [0, 120], width: [80, 400],
    }
    for (const [key, value] of entries) {
      const range = known[key]
      if (!range) {
        this.warnings.push(`Menu has an unknown setting "${key}"`)
        continue
      }
      if (!isNumber(value) || value < range[0] || value > range[1]) {
        throw new SkinError(`skin.json: menu needs ${key} from ${range[0]} to ${range[1]}`)
      }
      this.menu[key as keyof MenuStyle] = value
    }
  }

  private readShaders(entries: unknown) {
    if (!Array.isArray(entries) || entries.length > 40) {
      throw new SkinError('skin.json: "visualizers" must be a list of up to 40')
    }
    this.shaders = entries.map(entry => {
      const options: Json = isObject(entry) ? entry : { shader: entry }
      const file = options.shader
      if (!isSafe(file, ['metal'])) {
        throw new SkinError('skin.json: each visualizer needs a "shader" ending in .metal inside the skin folder')
      }
      const name = String(options.name ?? file.split('/').pop()).slice(0, 60)
      const wrong = (message: string) => new SkinError(`skin.json: visualizer "${name}" ${message}`)
      for (const key of Object.keys(options).sort()) {
        if (!['name', 'shader', 'images', 'points', 'shape', 'blend', 'layer'].includes(key)) {
          this.warnings.push(`Visualizer "${name}" has an unknown setting "${key}"`)
        }
      }
      const images = options.images ?? []
      const pictures = imageTypes.filter(type => type !== 'svg')
      if (
        !Array.isArray(images) || images.length > 4 || (options.images !== undefined && !images.length) ||
        !images.every(image => isSafe(image, pictures))
      ) {
        throw wrong('needs images as a list of 1 to 4 pictures, not SVG, inside the skin folder')
      }
      const { points } = options
      if (points !== undefined && (!Number.isInteger(points) || Number(points) < 1 || Number(points) > largestPoints)) {
        throw wrong(`needs points from 1 to ${largestPoints}`)
      }
      const choice = <T extends string>(key: string, standard: T, all: T[]): T => {
        const value = options[key]
        if (value === undefined) return standard
        if (!all.includes(value as T)) throw wrong(`needs ${key} to be one of ${all.join(', ')}`)
        return value as T
      }
      const visual: SkinVisualizer = {
        name, file, source: '', images: [], points: (points as number) ?? 0,
        shape: choice('shape', 'points', ['points', 'lines', 'triangles']),
        blend: choice('blend', 'add', ['add', 'over', 'solid']),
        layer: choice('layer', 'canvas', ['canvas', 'screen']),
      }
      return { visual, images: images as string[] }
    })
  }

  private readWindows(entries: [string, unknown][]) {
    for (const [key, value] of entries) {
      const window = key as SkinWindow
      if (!skinWindows.includes(window)) {
        this.warnings.push(`Window "${key}" is not a known name`)
        continue
      }
      if (!isObject(value) || value.frame === undefined) {
        if (window === 'dialog') throw new SkinError('skin.json: windows.dialog takes a "frame", not a layout')
        this.layouts[window] = SkinLayout.read(value, window, this.warnings)
        continue
      }
      const edges = numbers(value.frame, 4)
      if (
        !edges || window === 'windowshade' || edges.some(edge => edge < 0 || edge > 400) ||
        Object.keys(value).length !== 1
      ) {
        throw new SkinError(
          `skin.json: windows.${key} needs "frame" as [top, right, bottom, left] and nothing else`)
      }
      this.margins[window] = { top: edges[0], right: edges[1], bottom: edges[2], left: edges[3] }
    }
  }

  private readFonts(entries: [string, unknown][]) {
    for (const [key, value] of entries) {
      const wrong = (text: string) => new SkinError(`skin.json: font "${key}" ${text}`)
      const options: Json = isObject(value) ? value : { file: value }
      const face: FaceEntry = {
        file: '', scale: 1, rows: [], cell: { w: 0, h: 0 }, spacing: 0, widths: new Map(), height: null,
        tint: options.tint === true,
      }
      if (typeof options.image === 'string') {
        const rows = options.characters
        const cell = numbers(options.cell, 2)
        if (
          !isSafe(options.image, imageTypes.filter(type => type !== 'svg')) || !Array.isArray(rows) || !rows.length ||
          !rows.every(row => typeof row === 'string') || !cell || cell.some(side => side < 1 || side > 4800)
        ) {
          throw wrong('needs an image, its rows of characters and the cell as [width, height]')
        }
        const number = (value: unknown, low: number, high: number, name: string) => {
          if (!isNumber(value) || value < low || value > high) throw wrong(`needs ${name} from ${low} to ${high}`)
          return value
        }
        face.file = options.image
        face.rows = rows as string[]
        face.cell = { w: cell[0], h: cell[1] }
        face.spacing = number(options.spacing ?? 0, -4800, 4800, 'spacing')
        for (const [letter, width] of Object.entries(isObject(options.widths) ? options.widths : {})) {
          const [first] = letter
          if (first) face.widths.set(first, number(width, 0, 4800, 'widths'))
        }
        if (options.height !== undefined) face.height = number(options.height, 1, 1200, 'height')
        this.fonts.set(key, face)
        continue
      }
      if (!isSafe(options.file, ['ttf', 'otf', 'ttc'])) throw wrong('needs a TTF or OTF file inside the skin folder')
      const scale = options.scale ?? 1
      if (!isNumber(scale) || scale < 0.2 || scale > 5) throw wrong('needs a scale from 0.2 to 5')
      this.fonts.set(key, { ...face, file: options.file, scale })
    }
  }

  private readSounds(entries: [string, unknown][]) {
    if (entries.length > 60) throw new SkinError('skin.json: "sounds" must be an object with up to 60 sounds')
    for (const [key, file] of entries) {
      if (!isSafe(file, soundTypes)) {
        throw new SkinError(`skin.json: sound "${key}" needs a WAV, AIFF, MP3 or M4A file inside the skin folder`)
      }
      this.sounds.set(key, file)
    }
  }

  private readColors(entries: [string, unknown][]) {
    for (const [key, value] of entries) {
      const part = partNames.find(part => parts[part].name === key)
      if (!part) {
        this.warnings.push(`Color "${key}" is not a known name`)
        continue
      }
      const values = (Array.isArray(value) ? value : [value]).map(color)
      if (!values.length || values.includes(null)) {
        throw new SkinError(`skin.json: color "${key}" must look like "#1A2B3C"`)
      }
      const list = values as number[]
      const { reference } = parts[part]
      if (part === 'spectrum') {
        this.meter = list.length > 1 ? list : []
        this.colors[part] = [list[0]]
      } else if (list.length === 1 || (list.length === 3 && reference !== null)) {
        this.colors[part] = list
      } else {
        throw new SkinError(
          `skin.json: color "${key}" takes ` +
            (reference === null ? 'one color' : 'one color or [shadow, middle, highlight]'))
      }
    }
  }

  private readArt(entries: [string, unknown][]) {
    for (const [key, value] of entries) {
      if (!recognizes(key)) {
        this.warnings.push(`Art "${key}" is not a known name`)
        continue
      }
      const wrong = (text: string) => new SkinError(`skin.json: art "${key}" ${text}`)
      if (value === 'none') {
        this.art.push({
          name: key, image: null, scale: 1, slice: [], tile: false, whole: false, tint: false, motion: still() })
        continue
      }
      const options: Json = isObject(value) ? value : { image: value }
      const { image } = options
      if (!isSafe(image, imageTypes)) {
        throw wrong('needs an SVG, PNG, JPEG, WebP or GIF file inside the skin folder')
      }
      const scale = options.scale ?? 1
      if (!isNumber(scale) || scale < 0.01 || scale > 16) throw wrong('needs a scale from 0.01 to 16')
      const slice = options.slice === undefined ? [] : numbers(options.slice, 4)
      if (!slice || slice.some(edge => edge < 0)) throw wrong('needs slice as [top, right, bottom, left]')
      this.art.push({
        name: key, image, scale, slice, tile: options.tile === true, whole: options.whole === true,
        tint: options.tint === true, motion: this.readMotion(key, options, wrong),
      })
    }
    if (new Set(this.art.map(entry => entry.image)).size > 1001) {
      throw new SkinError('skin.json: a skin can use up to 1000 images')
    }
  }

  private readMotion(key: string, options: Json, wrong: (text: string) => SkinError) {
    const known = [
      'image', 'scale', 'slice', 'tile', 'whole', 'tint', 'frames', 'direction', 'fps', 'spin', 'follow', 'turn',
      'move', 'grow', 'while', 'loop', 'smooth',
    ]
    for (const option of Object.keys(options).sort()) {
      if (!known.includes(option)) this.warnings.push(`Art "${key}" has an unknown option "${option}"`)
    }
    const motion = still()
    const { frames, fps, spin = 0, follow } = options
    if (frames !== undefined) {
      if (!isNumber(frames) || !Number.isInteger(frames) || frames < 1 || frames > 600) {
        throw wrong('needs frames from 1 to 600')
      }
      motion.frames = frames
    }
    motion.horizontal = options.direction === 'across'
    if (fps !== undefined) {
      if (!isNumber(fps) || fps < 0.1 || fps > 40) throw wrong('needs fps from 0.1 to 40')
      motion.fps = fps
    }
    if (!isNumber(spin) || Math.abs(spin) > 36_000) throw wrong('needs spin from -36000 to 36000')
    motion.spin = spin
    if (follow !== undefined) {
      if (!motionValues.includes(follow as string)) {
        throw wrong('needs follow to be one of ' + motionValues.join(', '))
      }
      motion.follow = follow as string
    }
    const pair = (name: string) => {
      if (options[name] === undefined) return []
      const list = numbers(options[name], 2)
      if (!list || !motion.follow || list.some(value => Math.abs(value) > 100_000)) {
        throw wrong(`needs ${name} as two numbers, together with follow`)
      }
      return list
    }
    motion.turn = pair('turn')
    motion.move = pair('move')
    motion.grow = pair('grow')
    motion.playing = options.while === 'playing'
    motion.once = options.loop === false
    motion.sharp = options.smooth === false
    return motion
  }

  outline(key: string) {
    return new SkinTheme(this.name, this.tones(), [], [], emptyContent(), key, false)
  }

  async theme(key: string, read: Reader, progress?: (share: number) => void) {
    const { files } = this
    const contents = new Map<string, Blob>()
    let total = 0
    let done = 0
    await Promise.all(
      files.map(async file => {
        const data = await read(file).catch(() => {
          throw new SkinError(file + ' is missing from the skin folder')
        })
        if (data.size > fileLimit) throw new SkinError(file + ' is larger than 16 MB')
        total += data.size
        if (total > 128 << 20) throw new SkinError('The files of this skin are larger than 128 MB')
        contents.set(file, data)
        progress?.(++done / files.length / 2)
      }),
    )
    const reading = async <T>(file: string, body: (data: Blob) => Promise<T>) => {
      try {
        return await body(contents.get(file)!)
      } catch (error) {
        throw new SkinError(`${file} ${(error as Error).message}`)
      }
    }
    const content = emptyContent()
    content.meter = this.meter
    content.corners = this.corners
    content.onePlayButton = this.onePlayButton
    content.layouts = this.layouts
    content.margins = this.margins
    content.rows = this.rows
    content.heights = this.heights
    content.menu = this.menu
    done = 0
    await Promise.all(
      this.art.map(async entry => {
        const art = entry.image
          ? await reading(entry.image, data => SkinArt.load(data, entry.image!, entry))
          : SkinArt.hidden
        content.art.set(entry.name, art)
        progress?.(0.5 + ++done / this.art.length / 2)
      }),
    )
    for (const [name, face] of this.fonts) {
      const font = await reading(face.file, async data => {
        if (!face.rows.length) return loadLetters(await data.arrayBuffer(), face.scale)
        const sheet = await createImageBitmap(data).catch(() => null)
        if (!sheet || !fits(sheet.width, sheet.height)) {
          throw new SkinError('is not a readable image or has too many pixels')
        }
        return new SkinGlyphs(sheet, face.rows, face.cell, face.spacing, face.widths, face.height, face.tint)
      })
      content.fonts.set(name, font)
    }
    for (const [name, file] of this.sounds) content.sounds.set(name, new Audio(URL.createObjectURL(contents.get(file)!)))
    if (this.script) {
      const source = contents.get(this.script)!
      if (source.size > 1 << 20) throw new SkinError(this.script + ' must be UTF-8 text up to 1 MB')
      content.script = await source.text()
    }
    content.visualizers = await Promise.all(
      this.shaders.map(async ({ visual, images }) => {
        const source = contents.get(visual.file)!
        if (source.size > 1 << 18) throw new SkinError(visual.file + ' must be UTF-8 text up to 256 KB')
        return {
          ...visual,
          source: await source.text(),
          images: await Promise.all(
            images.map(image =>
              reading(image, data =>
                createImageBitmap(data).catch(() => {
                  throw new SkinError('is not a readable image')
                }),
              ),
            ),
          ),
        }
      }),
    )
    return new SkinTheme(this.name, this.tones(), [], [], content, key)
  }

  // A skin can name as few colors as it likes. The rest follow the surfaces they sit on.
  private tones() {
    const value = (part: SkinPart): number | null => {
      const given = this.colors[part]
      if (given) return given.length === 3 ? given[1] : given[0]
      const map = (from: SkinPart, body: (color: number) => number) => {
        const color = value(from)
        return color === null ? null : body(color)
      }
      const ink = (surface: SkinPart) => map(surface, color => contrasting(color))
      switch (part) {
        case 'body':
        case 'bolt':
        case 'display':
        case 'led':
          return null
        case 'shelf':
          return map('body', color => mix(color, 0xffffff, 0.12))
        case 'title':
          return map('body', color => mix(color, 0x000000, 0.55))
        case 'titleInk':
          return ink('title')
        case 'trim':
          return value('body')
        case 'menu':
          return map('body', color => mix(color, 0xffffff, 0.2))
        case 'menuInk':
          return ink('menu')
        case 'key':
          return map('body', color => mix(color, 0xffffff, 0.14))
        case 'hover':
          return map('key', color => mix(color, 0xffffff, 0.2))
        case 'keyInk':
          return ink('key')
        case 'scroll':
          return value('key')
        case 'active':
        case 'glow':
        case 'progress':
          return value('led')
        case 'digits':
          return ink('display')
        case 'spectrum':
        case 'tickerInk':
        case 'shadeInk':
          return value('digits')
        case 'ticker':
          return map('display', color => mix(color, 0x000000, 0.3))
        case 'text':
          return ink('body')
        case 'scale':
          return map('body', color => contrasting(mix(color, 0x000000, 0.35)))
        case 'config':
          return ink('shelf')
        case 'list':
          return value('display')
        case 'listInk':
          return map('list', color => contrasting(color, value('digits')))
        case 'playing':
          return map('list', list => map('listInk', ink => contrasting(list, mix(ink, value('led') ?? 0x409fff, 0.45)))!)
        case 'selection':
          return map('list', list => map('listInk', ink => mix(list, ink, 0.35))!)
        case 'selectedInk':
          return ink('selection')
      }
    }
    const result: Partial<Record<SkinPart, Tone>> = {}
    for (const part of partNames) {
      const middle = value(part)
      const range = this.colors[part]?.length === 3 ? this.colors[part] : undefined
      result[part] = middle === null ? new Tone() : Tone.ramp(middle, parts[part].reference, range?.[0], range?.[2])
    }
    return result
  }
}
