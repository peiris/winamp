import { cg, makeCanvas, saved, shrunk, snapped, type Color } from '../gfx'
import { rect, type R, type Size } from '../geometry'
import { app } from '../state'
import { painting } from '../painting'
import { controls as layoutControls, footers, type SkinChange } from './layout'
import { rowKinds } from './rows'

export class SkinError extends Error {}

// How an image changes. It runs on time, or follows a value from 0 to 1.
export interface Motion {
  frames: number
  horizontal: boolean
  fps: number
  spin: number
  follow: string | null
  turn: number[]
  move: number[]
  grow: number[]
  playing: boolean
  once: boolean
  sharp: boolean
}
export const motionValues = ['volume', 'seek', 'balance', 'offcenter', 'band', 'level', 'bass', 'mid', 'treble']
export const still = (): Motion => ({
  frames: 1, horizontal: false, fps: 12, spin: 0, follow: null, turn: [], move: [], grow: [], playing: false,
  once: false, sharp: false,
})
const followsSound = (motion: Motion) => ['level', 'bass', 'mid', 'treble', 'seek'].includes(motion.follow ?? '')

export const fits = (width: number, height: number) =>
  Math.max(width, height) <= 16384 && width * height <= 8192 * 8192

interface Look {
  scale: number
  slice: number[]
  tile: boolean
  whole: boolean
  tint: boolean
  motion: Motion
}

let count = 0
let weight = 0
const cache = new Map<string, HTMLCanvasElement>()
const heaviest = 128 << 20

function remember(key: string, picture: HTMLCanvasElement) {
  cache.set(key, picture)
  weight += picture.width * picture.height * 4
  for (const [old, canvas] of cache) {
    if (weight <= heaviest || old === key) break
    cache.delete(old)
    weight -= canvas.width * canvas.height * 4
  }
}

type Picture = ImageBitmap | HTMLImageElement

export async function svgImage(data: Blob) {
  const page = new DOMParser().parseFromString(await data.text(), 'image/svg+xml')
  const root = page.documentElement
  if (root.localName !== 'svg') throw new SkinError('is not a readable image')
  const box = (root.getAttribute('viewBox') ?? '').split(/[\s,]+/).map(Number)
  const length = (name: string) => {
    const match = /^\s*([\d.]+)(px)?\s*$/.exec(root.getAttribute(name) ?? '')
    return match ? Number(match[1]) : 0
  }
  let width = length('width')
  let height = length('height')
  if (box.length === 4 && box[2] > 0 && box[3] > 0) {
    if (!width && !height) [width, height] = [box[2], box[3]]
    width ||= (height * box[2]) / box[3]
    height ||= (width * box[3]) / box[2]
  }
  if (!width || !height) throw new SkinError('needs a size from 1 to 16384')
  // Firefox draws nothing for an SVG that leaves out its size.
  root.setAttribute('width', String(width))
  root.setAttribute('height', String(height))
  const image = new Image()
  image.src = URL.createObjectURL(new Blob([new XMLSerializer().serializeToString(page)], { type: 'image/svg+xml' }))
  try {
    await image.decode()
  } catch {
    throw new SkinError('is not a readable image')
  }
  return { image, width, height }
}

async function bitmaps(data: Blob, name: string): Promise<{ frames: ImageBitmap[]; delays: number[] }> {
  const type = { gif: 'image/gif', webp: 'image/webp', png: 'image/png' }[name.split('.').pop()!.toLowerCase()]
  if (type && 'ImageDecoder' in window) {
    const decoder = new ImageDecoder({ data: await data.arrayBuffer(), type })
    try {
      await decoder.tracks.ready
      const total = decoder.tracks.selectedTrack?.frameCount ?? 1
      if (total > 1) {
        if (total > 600) throw new SkinError('has more than 600 frames')
        const frames: ImageBitmap[] = []
        const delays: number[] = []
        for (let i = 0; i < total; i++) {
          const { image } = await decoder.decode({ frameIndex: i })
          delays.push(Math.max(0.02, (image.duration ?? 0) / 1e6 || 0.1))
          frames.push(await createImageBitmap(image))
          image.close()
          if (frames[0].width * frames[0].height * (i + 1) > 128_000_000) break
        }
        return { frames, delays }
      }
    } catch (error) {
      if (error instanceof SkinError) throw error
    } finally {
      decoder.close()
    }
  }
  try {
    return { frames: [await createImageBitmap(data)], delays: [] }
  } catch {
    throw new SkinError('is not a readable image')
  }
}

// Artwork stretches to its part unless the skin asks for fixed edges or tiles.
// Compose each size once in device pixels so SVG stays sharp at every scale.
export class SkinArt {
  static readonly hidden = new SkinArt([], [], { w: 0, h: 0 }, false, {
    scale: 1, slice: [], tile: false, whole: false, tint: false, motion: still(),
  })
  private readonly id = ++count
  private started = performance.now()
  private readonly units: Size
  private readonly slice: number[]
  readonly motion: Motion

  private constructor(
    private readonly frames: Picture[],
    private readonly delays: number[],
    private readonly pixels: Size,
    private readonly svg: boolean,
    private readonly look: Look,
  ) {
    this.motion = look.motion
    this.units = { w: pixels.w / look.scale, h: pixels.h / look.scale }
    this.slice = look.slice.map(edge => edge / look.scale)
  }

  static async load(data: Blob, name: string, look: Look) {
    const { motion, slice } = look
    const svg = name.toLowerCase().endsWith('.svg')
    let frames: Picture[]
    let delays: number[] = []
    let pixels: Size
    if (svg) {
      const drawing = await svgImage(data)
      frames = [drawing.image]
      pixels = { w: drawing.width, h: drawing.height }
      if (Math.min(pixels.w, pixels.h) < 1 || Math.max(pixels.w, pixels.h) > 16384) {
        throw new SkinError('needs a size from 1 to 16384')
      }
    } else {
      const file = await bitmaps(data, name)
      frames = file.frames
      delays = file.delays
      pixels = { w: frames[0].width, h: frames[0].height }
      if (!fits(pixels.w, pixels.h)) throw new SkinError('has too many pixels')
    }
    if (motion.frames > 1) {
      delays = []
      const length = motion.horizontal ? pixels.w : pixels.h
      if (length % motion.frames !== 0 && !svg) {
        throw new SkinError(`does not divide into ${motion.frames} equal frames`)
      }
      if (motion.horizontal) pixels.w /= motion.frames
      else pixels.h /= motion.frames
    }
    if (pixels.w < 1 || pixels.h < 1) throw new SkinError('has no size')
    if (slice.length && (slice[0] + slice[2] > pixels.h || slice[1] + slice[3] > pixels.w)) {
      throw new SkinError('is smaller than its slice')
    }
    if (look.tile && Math.min(pixels.w, pixels.h) / look.scale < 0.5) throw new SkinError('is too small to tile')
    return new SkinArt(frames, delays, pixels, svg, look)
  }

  restart() {
    this.started = performance.now()
  }
  // The length of a scroll handle that keeps the proportions of its picture.
  handleLength(width: number) {
    const { w, h } = this.pixels
    return this.look.whole && w > 0 && h > 0 ? (width * Math.max(w, h)) / Math.min(w, h) : null
  }
  private get count() {
    return Math.max(this.motion.frames, this.delays.length)
  }
  get isAnimated() {
    return followsSound(this.motion) || this.motion.spin !== 0 || (!this.motion.follow && this.count > 1)
  }
  get interval() {
    if (this.motion.spin !== 0 || followsSound(this.motion)) return 1 / 40
    return this.delays.length ? Math.min(...this.delays) : 1 / Math.max(0.1, this.motion.fps)
  }
  get needsPlaying() {
    return this.motion.playing || followsSound(this.motion)
  }
  // How far outside its part this artwork can reach.
  reach(r: R) {
    const { move, grow, spin, turn } = this.motion
    return (
      Math.max(0, ...move.map(Math.abs)) +
      Math.max(r.w, r.h) * Math.max(spin !== 0 || turn.length ? 0.22 : 0, Math.max(1, ...grow) - 1)
    )
  }
  private get time() {
    return this.motion.playing ? app.playingTime : (performance.now() - this.started) / 1000
  }
  private frame(value: number | null, time: number) {
    const last = this.count - 1
    if (last < 1) return 0
    if (value !== null) return Math.min(last, Math.max(0, Math.round(value * last)))
    if (!this.delays.length) {
      const step = Math.floor(time * this.motion.fps)
      return this.motion.once ? Math.min(step, last) : step % this.count
    }
    const length = this.delays.reduce((a, b) => a + b, 0)
    let rest = this.motion.once ? Math.min(time, length - 0.001) : time % length
    for (const [i, delay] of this.delays.entries()) {
      if (rest < delay) return i
      rest -= delay
    }
    return last
  }

  draw(area: R, change?: SkinChange, ink?: Color) {
    if (!this.frames.length) return
    const { motion } = this
    const fresh = { time: this.time, value: motion.follow ? app.skinValue(motion.follow) : null }
    const { time, value } = (this.isAnimated && painting.view?.animateArt(area, this, fresh)) || fresh
    const r = snapped(area)
    const m = cg.getTransform()
    const width = Math.round(r.w * Math.hypot(m.a, m.b))
    const height = Math.round(r.h * Math.hypot(m.c, m.d))
    if (width < 1 || height < 1 || width > 16384 || height > 16384 || width * height > 40_000_000) return
    const index =
      change?.frame === undefined ? this.frame(value, time) : Math.min(this.count - 1, Math.max(0, change.frame))
    const shade = this.look.tint && ink ? ink : null
    const key = `${this.id} ${index} ${width} ${height} ${shade?.css ?? ''}`
    let picture = cache.get(key)
    if (picture) {
      cache.delete(key)
      cache.set(key, picture)
    } else {
      const made = this.compose(r, width, height, index)
      if (!made) return
      if (shade) {
        const context = made.getContext('2d')!
        context.setTransform(1, 0, 0, 1, 0, 0)
        context.globalCompositeOperation = 'source-in'
        context.fillStyle = shade.css
        context.fillRect(0, 0, width, height)
      }
      picture = made
      remember(key, made)
    }
    const amount = value ?? 0
    let degrees = motion.spin ? (time * motion.spin) % 360 : 0
    if (motion.turn.length) degrees += motion.turn[0] + (motion.turn[1] - motion.turn[0]) * amount
    degrees += change?.turn ?? 0
    const size = motion.grow.length ? motion.grow[0] + (motion.grow[1] - motion.grow[0]) * amount : 1
    saved(() => {
      cg.imageSmoothingEnabled = !motion.sharp
      cg.imageSmoothingQuality = 'high'
      if (motion.move.length) cg.translate(motion.move[0] * amount, motion.move[1] * amount)
      cg.translate(r.midX, r.midY)
      if (degrees) cg.rotate((degrees * Math.PI) / 180)
      if (size !== 1) cg.scale(size, size)
      cg.drawImage(picture, -r.w / 2, -r.h / 2, r.w, r.h)
    })
  }

  private compose(size: R, width: number, height: number, index: number) {
    const { slice, units, pixels, motion } = this
    const { tile } = this.look
    if (tile && ((size.w / units.w) * size.h) / units.h >= 100_000) return null
    const sx = width / size.w
    const sy = height / size.h
    const isPlain = !tile && !slice.length
    const across = isPlain ? width : units.w * sx
    const down = isPlain ? height : units.h * sy
    const canvas = makeCanvas(width, height)
    const context = canvas.getContext('2d')!
    context.imageSmoothingEnabled = !motion.sharp
    context.imageSmoothingQuality = 'high'
    const sheeted = motion.frames > 1
    const source = this.frames[sheeted ? 0 : index] ?? this.frames[0]
    const shiftX = sheeted && motion.horizontal ? index * pixels.w : 0
    const shiftY = sheeted && !motion.horizontal ? index * pixels.h : 0
    const fitted =
      this.svg || motion.sharp
        ? null
        : shrunk(source, shiftX, shiftY, pixels.w, pixels.h, across, down)
    // Paints the part of the picture inside `from`, in units, over `to`, in device pixels.
    const paint = (from: R, to: R) => {
      if (fitted) {
        const kx = fitted.width / units.w
        const ky = fitted.height / units.h
        context.drawImage(fitted, from.x * kx, from.y * ky, from.w * kx, from.h * ky, to.x, to.y, to.w, to.h)
        return
      }
      const kx = pixels.w / units.w
      const ky = pixels.h / units.h
      if (!this.svg) {
        context.drawImage(
          source, shiftX + from.x * kx, shiftY + from.y * ky, from.w * kx, from.h * ky, to.x, to.y, to.w, to.h)
        return
      }
      const zoomX = to.w / from.w
      const zoomY = to.h / from.h
      context.save()
      context.beginPath()
      context.rect(to.x, to.y, to.w, to.h)
      context.clip()
      context.drawImage(
        source, to.x - (from.x + shiftX / kx) * zoomX, to.y - (from.y + shiftY / ky) * zoomY,
        units.w * zoomX * (sheeted && motion.horizontal ? motion.frames : 1),
        units.h * zoomY * (sheeted && !motion.horizontal ? motion.frames : 1),
      )
      context.restore()
    }
    const all = rect(0, 0, units.w, units.h)
    if (tile) {
      for (let y = 0; y < size.h; y += units.h) {
        for (let x = 0; x < size.w; x += units.w) {
          paint(all, rect(x * sx, y * sy, units.w * sx, units.h * sy))
        }
      }
    } else if (!slice.length) {
      paint(all, rect(0, 0, width, height))
    } else {
      const spans = (low: number, high: number, length: number, target: number, scale: number) => {
        const fit = Math.min(1, target / Math.max(1, low + high))
        const a = Math.round(low * fit * scale)
        const b = Math.max(a, Math.round((target - high * fit) * scale))
        const inner = Math.max(low, length - high)
        return [
          [0, low, 0, a],
          [low, inner, a, b],
          [inner, Math.max(inner, length), b, Math.max(b, Math.round(target * scale))],
        ].filter(([from, to, start, end]) => to > from && end > start)
      }
      for (const [fx, fx2, tx, tx2] of spans(slice[3], slice[1], units.w, size.w, sx)) {
        for (const [fy, fy2, ty, ty2] of spans(slice[0], slice[2], units.h, size.h, sy)) {
          paint(rect(fx, fy, fx2 - fx, fy2 - fy), rect(tx, ty, tx2 - tx, ty2 - ty))
        }
      }
    }
    return canvas
  }
}

const icons = [
  'previous', 'play', 'pause', 'stop', 'next', 'mute', 'repeat', 'repeatOne', 'shuffle', 'back', 'forward', 'open',
  'playlist', 'library', 'video', 'config', 'up', 'down', 'left', 'right', 'thumb', 'menu', 'minimize', 'shade',
  'close', 'crossfade', 'fadeDown', 'fadeUp', 'themePrevious', 'themeNext', 'top', 'ticker', 'hotkeys', 'time', 'add',
  'remove', 'select', 'misc', 'manage', 'libraryMenu', 'enqueue', 'bookmark', 'edit', 'reload', 'filter', 'accept',
  'cancel', 'go', 'parent', 'home', 'newFolder', 'normalVideo', 'doubleVideo', 'fullscreen', 'external', 'search',
  'clear', 'added', 'fold', 'unfold', 'folder', 'file', 'sortUp', 'sortDown', 'menuButton', 'clip',
]

// Every name a skin can use, with the controls that accept their own artwork.
export const names: Record<string, string[]> = {
  player: [], shelf: [], hood: [], windowshade: ['player', 'playlist'],
  window: ['playlist', 'library', 'video', 'visualizer', 'dialog', 'notification'], drawer: [], drawerPanel: [],
  titlebar: ['player', 'playlist', 'library', 'video', 'dialog'], menubar: [], display: [],
  list: ['player', 'playlist', 'library', 'sidebar', 'browser', 'dialog'], casing: [],
  tab: ['equalizer', 'options', 'themes'],
  miniDisplay: ['search', 'field', 'footer', 'fade', 'scaling', 'windowshade'], flap: ['video', 'config'],
  frame: ['player', 'playlist', 'library', 'video', 'visualizer', 'dialog'], menu: [], menuItem: [], menuRow: [],
  menuLine: [], menuCheck: [], menuArrow: [],
  menuTitle: ['file', 'play', 'options', 'view', 'help', 'playlist', 'sort'],
  transport: ['previous', 'play', 'pause', 'stop', 'playPause', 'next'],
  key: [
    'mute', 'video', 'config', 'eq', 'autoEQ', 'presets', 'crossfade', 'fadeDown', 'fadeUp', 'back', 'forward', 'top',
    'ticker', 'hotkeys', 'time', 'themePrevious', 'themeNext',
  ],
  panelKey: ['repeat', 'shuffle', 'themeSwitch'],
  cap: [
    'open', 'playlist', 'library', 'add', 'remove', 'select', 'misc', 'manage', 'libraryMenu', 'play', 'pause',
    'enqueue', 'bookmark', 'edit', 'reload', 'filter', 'accept', 'cancel', 'go', 'parent', 'home', 'newFolder',
    'normalVideo', 'doubleVideo', 'external', 'fullscreen', 'find', 'rule', 'link', 'scale0', 'scale1', 'scale2',
    'scale3',
  ],
  windowKey: ['menu', 'minimize', 'shade', 'close'],
  scrollKey: ['up', 'down', 'left', 'right', 'thumb', 'thumbAcross'], scrollTrack: [],
  thumb: ['seek', 'volume', 'balance', 'band'], groove: ['seek', 'volume', 'balance', 'band'], lamp: [], logo: [],
  socket: [], capSocket: [], tray: [], trim: [], dimple: [], icon: icons,
  label: [
    'video', 'config', 'top', 'ticker', 'hotkeys', 'time', 'themes', 'empty', 'search', 'field', 'details', 'status',
    'message', 'column', 'title', 'artist', 'album',
  ],
  row: [...rowKinds], dropLine: [], listFrame: [], treeLine: [], header: ['library', 'browser', 'dialog'],
  headerCell: ['library', 'dialog'], star: [], cover: ['empty'], details: [], grip: [], popup: [], searchLip: [],
  segment: ['songs', 'videos'], segmentLine: [], screen: [], visualizer: [], spectrum: [], spectrumGrid: [],
  title: [], clock: [], status: ['playing', 'paused', 'stopped', 'loading'],
  badge: ['kbps', 'khz', 'channels', 'eq', 'repeat', 'shuffle'], equalizer: [], themesPanel: [], curve: [],
}
export const states = ['pressed', 'on', 'disabled', 'selected', 'playing', 'hover', 'alternate']
// A skin names these parts itself.
export const custom = ['picture', 'button', 'menuIcon']
export const isID = (text: string) => /^[A-Za-z0-9_-]{1,60}$/.test(text)

function cut(text: string, mark: string): [string, string | null] {
  const at = text.indexOf(mark)
  return at < 0 ? [text, null] : [text.slice(0, at), text.slice(at + 1)]
}

export function recognizes(name: string) {
  const [path, state] = cut(name, ':')
  if (state !== null && !states.includes(state)) return false
  const [family, own] = cut(path, '.')
  if (custom.includes(family)) return own === null || isID(own)
  return !!names[family] && (own === null || names[family].includes(own))
}

const aliases: Record<string, string> = {
  cross: 'crossfade', Add: 'add', Rem: 'remove', Sel: 'select', Misc: 'misc', Manage: 'manage', playSelection: 'play',
  secondary: 'cancel', pl: 'playlist', ml: 'library', system: 'menu', hthumb: 'thumb',
}

// Controls keep their command names in code. Skins use the words people see.
export function alias(id: string) {
  if (aliases[id]) return aliases[id]
  return id.startsWith('Smart:') || id === 'any' ? 'rule' : id.startsWith('link:') ? 'link' : id
}

let known: Record<string, string> | null = null

// The skin's name for a control, from the command it runs.
export function partFor(id: string): string | null {
  if (id.startsWith('button.') || id.startsWith('canvas.')) return id
  if (!known) {
    known = {}
    for (const [name, command] of Object.entries(layoutControls)) known[command] = name
    for (const footer of Object.values(footers)) {
      for (const [name, key] of Object.entries(footer)) known[key.id] ??= name
    }
    for (const name of ['seek', 'volume', 'balance']) known[name] = name
    for (const family of ['key', 'cap', 'panelKey', 'scrollKey']) {
      for (const own of names[family]) known[own] ??= family + '.' + own
    }
    known.cancel = 'windowKey.close'
  }
  return known[id] ?? (id.startsWith('band') ? 'equalizer' : null)
}

