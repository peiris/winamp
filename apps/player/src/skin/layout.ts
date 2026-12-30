import { clamp, rect, type P, type R, type Size } from '../geometry'
import { isID, SkinError } from './art'
import { rowActions, rowConditions, rowParts, type RowKind } from './rows'

export type SkinWindow =
  | 'player' | 'windowshade' | 'playlist' | 'library' | 'video' | 'visualizer' | 'dialog' | 'notification'
export const skinWindows: SkinWindow[] = [
  'player', 'windowshade', 'playlist', 'library', 'video', 'visualizer', 'dialog', 'notification',
]

// What a skin's script changed about one part.
export interface SkinChange {
  visible?: boolean
  x?: number
  y?: number
  width?: number
  height?: number
  opacity?: number
  turn?: number
  frame?: number
  text?: string
}

type Anchor = 'low' | 'middle' | 'high' | 'both'
type Style = 'bars' | 'wave' | 'fan' | 'dots' | 'knob'

export class LayoutPart {
  layer = 0
  across: Anchor = 'low'
  down: Anchor = 'low'
  thumb: Size | null = null
  track: number | null = null
  row = 13.5
  bar = 14
  arrows = true
  style: Style | null = null
  vertical = false
  labels = false
  color: number | null = null
  when: string[] = []
  on: string[] = []
  action: string | null = null
  label: string | null = null
  text: string | null = null
  font: string | null = null
  size: number | null = null
  align: 'left' | 'center' | 'right' | null = null
  scroll = false
  change: SkinChange = {}
  readonly family: string
  readonly own: string

  constructor(
    readonly name: string,
    public frame: R,
  ) {
    const dot = name.indexOf('.')
    this.family = dot < 0 ? name : name.slice(0, dot)
    this.own = dot < 0 ? '' : name.slice(dot + 1)
  }
  copy(frame = this.frame) {
    return Object.assign(new LayoutPart(this.name, frame), { ...this, frame })
  }
  get handle(): Size {
    const { w, h } = this.frame
    if (this.thumb) return this.thumb
    if (this.vertical) return { w, h: Math.min(17, h) }
    switch (this.family) {
      case 'seek':
        return { w: Math.min(33, w), h }
      case 'preamp':
      case 'band':
        return { w, h: Math.min(18.8, h) }
      case 'equalizer':
        return { w: Math.min(9.3, w / 10), h: Math.min(18.8, h) }
      default:
        return { w: Math.min(17, w), h }
    }
  }
  column(i: number) {
    const width = this.frame.w / 10
    return rect(this.frame.x + i * width, this.frame.y, width, this.frame.h)
  }
  // Upright sliders are full at the top.
  fraction(p: P) {
    const { frame, handle } = this
    const share = this.vertical
      ? 1 - (p.y - frame.y - handle.h / 2) / Math.max(1, frame.h - handle.h)
      : (p.x - frame.x - handle.w / 2) / Math.max(1, frame.w - handle.w)
    return clamp(share, 0, 1)
  }
  // The share of a knob's range between two points around its center, positive when clockwise.
  turn(a: P, b: P) {
    const { midX, midY, w } = this.frame
    const [ax, ay, bx, by] = [a.x - midX, a.y - midY, b.x - midX, b.y - midY]
    if (Math.min(Math.hypot(ax, ay), Math.hypot(bx, by)) <= w * 0.1) return 0
    return Math.atan2(ax * by - ay * bx, ax * bx + ay * by) / (1.5 * Math.PI)
  }
  gain(p: P) {
    const travel = Math.max(1, this.frame.h - this.handle.h)
    return 12 - 24 * clamp((p.y - this.frame.y - this.handle.h / 2) / travel, 0, 1)
  }
  get page() {
    return Math.max(1, Math.floor(this.frame.h / this.row))
  }
}

export const controls: Record<string, string> = {
  'transport.previous': 'previous', 'transport.play': 'play', 'transport.pause': 'pause', 'transport.stop': 'stop',
  'transport.playPause': 'playPause', 'transport.next': 'next', 'key.mute': 'mute', 'key.eq': 'eq', 'key.autoEQ': 'autoEQ', 'key.presets': 'presets',
  'key.video': 'video', 'key.config': 'config', 'key.back': 'back', 'key.forward': 'forward',
  'panelKey.repeat': 'repeat', 'panelKey.shuffle': 'shuffle', 'cap.open': 'open', 'cap.playlist': 'pl',
  'cap.library': 'ml', 'windowKey.menu': 'system', 'windowKey.minimize': 'minimize', 'windowKey.shade': 'shade',
  'windowKey.close': 'quit', logo: 'about',
}
// Footer buttons with the words and proportions they have in the standard windows.
export const footers: Partial<Record<SkinWindow, Record<string, { id: string; title: string }>>> = {
  playlist: {
    'cap.add': { id: 'Add', title: 'Add' }, 'cap.remove': { id: 'Rem', title: 'Rem' },
    'cap.select': { id: 'Sel', title: 'Sel' }, 'cap.misc': { id: 'Misc', title: 'Misc' },
    'cap.manage': { id: 'Manage', title: 'Manage Playlist' },
  },
  library: {
    'cap.libraryMenu': { id: 'libraryMenu', title: 'Library' }, 'cap.play': { id: 'playSelection', title: 'Play' },
    'cap.enqueue': { id: 'enqueue', title: 'Enqueue' }, 'cap.bookmark': { id: 'bookmark', title: 'Bookmark' },
    'cap.remove': { id: 'remove', title: 'Remove' }, 'cap.filter': { id: 'filter', title: 'Filter…' },
  },
  video: {
    'cap.play': { id: 'play', title: 'Play' }, 'cap.normalVideo': { id: 'normalVideo', title: '1×' },
    'cap.doubleVideo': { id: 'doubleVideo', title: '2×' },
    'cap.external': { id: 'external', title: 'Open on YouTube' },
  },
}
const displays = [
  'seek', 'volume', 'balance', 'preamp', 'equalizer', 'curve', 'spectrum', 'title', 'clock', 'resize', 'cover', 'stars',
]
const special: Partial<Record<SkinWindow, string[]>> = {
  player: ['list'], playlist: ['list'], library: ['list', 'sidebar', 'search'], video: ['screen'],
}
const custom = ['picture', 'button', 'text', 'canvas']

// Commands a skin's own buttons can run, by the names people see.
export const actions: Record<string, string> = {
  previous: 'previous', play: 'play', pause: 'pause', stop: 'stop', playPause: 'playPause', next: 'next', back: 'back',
  forward: 'forward',
  shuffle: 'shuffle', repeat: 'repeat', mute: 'mute', open: 'open', folder: 'folder', url: 'url', savePlaylist: 'save',
  loadPlaylist: 'load', playlist: 'pl', library: 'ml', video: 'video', drawer: 'drawer', shade: 'shade',
  minimize: 'minimize', close: 'close', quit: 'quit', menu: 'system', time: 'time', onTop: 'top', eq: 'eq',
  autoEQ: 'autoEQ', presets: 'presets', stopAfter: 'after', jump: 'jump', jumpTime: 'jumpTime',
  bookmark: 'bookmarkCurrent', info: 'info', about: 'about', search: 'search', visualization: 'visual', skins: 'skins',
  none: 'none', nextScene: 'nextScene', menuFile: 'open:File', menuPlay: 'open:Play', menuOptions: 'open:Options',
  menuView: 'open:View', menuHelp: 'open:Help', menuPlaylist: 'open:Playlist', menuSort: 'open:Sort',
  playlistAdd: 'open:Add', playlistRemove: 'open:Rem', playlistSelect: 'open:Sel', playlistMisc: 'open:Misc',
  playlistManage: 'open:Manage',
}
const conditions = [
  'playing', 'paused', 'stopped', 'loading', 'stereo', 'mono', 'shuffle', 'repeat', 'repeatOne', 'muted', 'eq',
  'autoEQ', 'drawer', 'video', 'playlist', 'library', 'remaining', 'onTop', 'active',
]
const options = [
  'frame', 'layer', 'anchor', 'thumb', 'track', 'row', 'scrollbar', 'arrows', 'style', 'vertical', 'labels', 'color',
  'when', 'on', 'action', 'label', 'text', 'font', 'size', 'align', 'scroll', 'opacity',
]

export function recognizesPart(name: string, window: SkinWindow, row = false): boolean {
  const dot = name.indexOf('.')
  const family = dot < 0 ? name : name.slice(0, dot)
  if (row && rowParts.includes(name)) return true
  if (row) return custom.includes(family) && recognizesPart(name, window)
  if (controls[name] || displays.includes(name)) return true
  if (footers[window]?.[name] || special[window]?.includes(name)) return true
  if (dot < 0) return false
  const own = name.slice(dot + 1)
  if (family === 'band') return /^\d+$/.test(own) && Number(own) <= 10
  return custom.includes(family) && isID(own)
}

export type Json = Record<string, unknown>
export const isObject = (value: unknown): value is Json =>
  typeof value === 'object' && value !== null && !Array.isArray(value)
export const isNumber = (value: unknown): value is number => typeof value === 'number' && Number.isFinite(value)
export const numbers = (value: unknown, count: number) =>
  Array.isArray(value) && value.length === count && value.every(isNumber) ? (value as number[]) : null
export const color = (text: unknown) => {
  const match = typeof text === 'string' && /^#?([0-9a-fA-F]{6})$/.exec(text)
  return match ? parseInt(match[1], 16) : null
}

// Places a window's controls anywhere over its artwork. The transparent parts of that
// artwork shape the window.
export class SkinLayout {
  drawer = 0
  wide = false
  tall = false
  least: Size = { w: 0, h: 0 }
  most: Size = { w: 4000, h: 4000 }
  parts: LayoutPart[] = []
  names = new Set<string>()
  seconds = 4
  corner = ['bottom', 'right']
  slides = false
  private constructor(public size: Size) {}

  static read(value: unknown, window: SkinWindow, warnings: string[], row?: RowKind) {
    const place = row ? 'rows.' + row : window === 'player' ? 'layout' : 'windows.' + window
    const wrong = (text: string) => new SkinError(`skin.json: ${place} ${text}`)
    const root = isObject(value) ? value : {}
    const base = numbers(root.size, 2)
    const zoom = root.scale === undefined ? 1 : root.scale
    if (
      !base || !isNumber(zoom) || zoom < 0.1 || zoom > 10 || base[0] * zoom < 60 || base[0] * zoom > 1600 ||
      base[1] * zoom < 14 || base[1] * zoom > 1200
    ) {
      throw wrong('needs a size from [60, 14] to [1600, 1200]')
    }
    for (const key of Object.keys(root).sort()) {
      if (['size', 'scale', 'parts', 'drawer', 'resize', 'min', 'max'].includes(key)) continue
      if (window === 'notification' && ['seconds', 'corner', 'enter'].includes(key)) continue
      warnings.push(`${place} has an unknown setting "${key}"`)
    }
    const pair = (value: unknown): Size | null => {
      const list = numbers(value, 2)
      return list?.every(v => v > 0 && v * zoom <= 10_000) ? { w: list[0] * zoom, h: list[1] * zoom } : null
    }
    const size = { w: base[0] * zoom, h: base[1] * zoom }
    const result = new SkinLayout(size)
    if (root.drawer !== undefined) {
      if (!isNumber(root.drawer) || window !== 'player' || root.drawer <= 0 || root.drawer * zoom > 800) {
        throw wrong('needs drawer as a height, and only the player can have one')
      }
      result.drawer = root.drawer * zoom
    }
    if (root.seconds !== undefined) {
      if (!isNumber(root.seconds) || root.seconds < 1 || root.seconds > 30) throw wrong('needs seconds from 1 to 30')
      result.seconds = root.seconds
    }
    if (root.corner !== undefined) {
      const words = String(root.corner).split(' ').filter(Boolean)
      if (words.length !== 2 || !['top', 'bottom'].includes(words[0]) || !['left', 'center', 'right'].includes(words[1])) {
        throw wrong('needs a corner such as "top right"')
      }
      result.corner = words
    }
    if (root.enter !== undefined) {
      if (root.enter !== 'fade' && root.enter !== 'slide') throw wrong('needs enter to be "fade" or "slide"')
      result.slides = root.enter === 'slide'
    }
    if (root.resize !== undefined) {
      if (!['both', 'width', 'height'].includes(root.resize as string)) {
        throw wrong('needs resize to be "both", "width" or "height"')
      }
      result.wide = root.resize !== 'height'
      result.tall = root.resize !== 'width'
    }
    const least = pair(root.min)
    result.least = least ? { w: Math.min(1600, least.w), h: Math.min(1200, least.h) } : size
    result.most = pair(root.max) ?? result.most
    const bounds = rect(0, 0, size.w, size.h + result.drawer).inset(-0.01)
    if (!isObject(root.parts)) throw wrong('needs parts')
    const entries = Object.entries(root.parts)
    if (entries.length > 800) throw wrong('can have up to 800 parts')
    for (const [name, value] of entries) {
      if (!recognizesPart(name, window, !!row)) {
        warnings.push(`${place} part "${name}" is not a known name`)
        continue
      }
      result.names.add(name)
      result.parts.push(readPart(name, value, zoom, bounds, place, !!row, warnings))
    }
    result.parts.sort((a, b) => a.layer - b.layer || (a.name < b.name ? -1 : 1))
    return result
  }

  setRow(height: number) {
    for (const part of this.parts) if (part.name === 'list') part.row = height
  }
  part(name: string) {
    return this.names.has(name) ? (this.parts.find(part => part.name === name) ?? null) : null
  }
  base(open: boolean): Size {
    return { w: this.size.w, h: this.size.h + (open ? this.drawer : 0) }
  }
  clamp(wanted: Size, open: boolean): Size {
    const base = this.base(open)
    const extra = base.h - this.size.h
    const { least, most } = this
    return {
      w: this.wide ? clamp(wanted.w, least.w, Math.max(most.w, least.w)) : base.w,
      h: this.tall ? clamp(wanted.h, least.h + extra, Math.max(most.h, least.h) + extra) : base.h,
    }
  }

  // Moves and stretches every part to suit the window, and hides what the drawer covers.
  fitted(actual: Size, open: boolean, changes: Record<string, SkinChange>) {
    const base = this.base(open)
    const extraX = actual.w - base.w
    const extraY = actual.h - base.h
    const shift = (anchor: Anchor, low: number, length: number, extra: number) => {
      if (anchor === 'middle') return [low + extra / 2, length]
      if (anchor === 'high') return [low + extra, length]
      return [low, anchor === 'both' ? Math.max(1, length + extra) : length]
    }
    const result = Object.assign(new SkinLayout(actual), this, { size: actual })
    result.parts = this.parts.flatMap(part => {
      if (!open && part.frame.y >= this.size.h) return []
      const [x, w] = shift(part.across, part.frame.x, part.frame.w, extraX)
      const [y, h] = shift(part.down, part.frame.y, part.frame.h, extraY)
      const change = changes[part.name]
      if (!change) return [part.copy(rect(x, y, w, h))]
      if (change.visible === false) return []
      const next = part.copy(rect(change.x ?? x, change.y ?? y, change.width ?? w, change.height ?? h))
      next.change = { ...change, opacity: change.opacity ?? part.change.opacity }
      next.text = change.text ?? part.text
      return [next]
    })
    return result
  }
}

function readPart(
  name: string, value: unknown, zoom: number, bounds: R, place: string, row: boolean, warnings: string[],
) {
  const known = row ? [...conditions, ...rowConditions] : conditions
  const wrong = (text: string) => new SkinError(`skin.json: ${place} part "${name}" ${text}`)
  const given: Json = isObject(value) ? value : { frame: value }
  const box = numbers(given.frame, 4)?.map(v => v * zoom)
  if (!box || box[2] < 1 || box[3] < 1 || !bounds.holds(rect(box[0], box[1], box[2], box[3]))) {
    throw wrong('needs [x, y, width, height] inside the layout size')
  }
  for (const option of Object.keys(given).sort()) {
    if (!options.includes(option)) warnings.push(`${place} part "${name}" has an unknown option "${option}"`)
  }
  const part = new LayoutPart(name, rect(box[0], box[1], box[2], box[3]))
  const number = (key: string, low: number, high: number) => {
    const value = given[key]
    if (value === undefined) return null
    if (!isNumber(value) || value < low || value > high) throw wrong(`needs ${key} from ${low} to ${high}`)
    return value
  }
  const scaled = (key: string, low: number, high: number) => {
    const value = number(key, low, high)
    return value === null ? null : value * zoom
  }
  const list = (key: string) => {
    const value = given[key]
    if (value === undefined) return []
    const words = Array.isArray(value) ? value.map(String) : [typeof value === 'string' ? value : '']
    for (const word of words) {
      if (!known.includes(word.replace(/^!/, ''))) throw wrong(`has an unknown condition "${word}" in ${key}`)
    }
    return words
  }
  const string = (key: string) => (typeof given[key] === 'string' ? (given[key] as string) : null)
  part.layer = number('layer', -100, 100) ?? (part.family === 'picture' ? -1 : 0)
  const words = (string('anchor') ?? '').split(' ').filter(Boolean)
  for (const word of words) {
    if (!['left', 'right', 'top', 'bottom', 'center'].includes(word)) throw wrong(`has an unknown anchor "${word}"`)
  }
  const anchor = (low: string, high: string): Anchor => {
    if (words.includes(low)) return words.includes(high) ? 'both' : 'low'
    return words.includes(high) ? 'high' : words.includes('center') ? 'middle' : 'low'
  }
  part.across = anchor('left', 'right')
  part.down = anchor('top', 'bottom')
  if (given.thumb !== undefined) {
    const thumb = numbers(given.thumb, 2)?.map(v => v * zoom)
    if (
      !thumb || thumb.some(v => v < 1 || v > 1600) ||
      (thumb[0] > box[2] && given.vertical === undefined && part.family !== 'band')
    ) {
      throw wrong('needs thumb as [width, height]')
    }
    part.thumb = { w: thumb[0], h: thumb[1] }
  }
  part.track = scaled('track', 1, 800)
  part.row = scaled('row', 5, 60) ?? part.row
  part.bar = scaled('scrollbar', 0, 40) ?? part.bar
  part.arrows = given.arrows !== false
  if (given.style !== undefined) {
    if (!['bars', 'wave', 'fan', 'dots', 'knob'].includes(given.style as string)) {
      throw wrong('needs style to be bars, wave, fan, dots or knob')
    }
    part.style = given.style as Style
  }
  part.vertical = given.vertical === true
  part.labels = given.labels === true
  if (given.color !== undefined) {
    part.color = color(given.color)
    if (part.color === null) throw wrong('needs a color that looks like "#1A2B3C"')
  }
  part.when = list('when')
  part.on = list('on')
  if (given.action !== undefined) {
    const action = string('action')
    if (!action || !(actions[action] || (row && rowActions.includes(action)))) {
      throw wrong(`has an unknown action "${given.action}"`)
    }
    part.action = action
  }
  part.label = string('label')
  part.text = string('text')
  part.font = string('font')
  part.size = scaled('size', 3, 200)
  const align = given.align
  if (align !== undefined) {
    if (align !== 'left' && align !== 'center' && align !== 'right') {
      throw wrong('needs align to be left, center or right')
    }
    part.align = align
  }
  part.scroll = given.scroll === true
  part.change = { opacity: number('opacity', 0, 1) ?? undefined }
  return part
}

