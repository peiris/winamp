import presets from '../../mac/Assets/ColorThemes.json'
import { black, Color, white } from './gfx'
import type { Edges, R } from './geometry'
import { alias, custom, names, states, type SkinArt } from './skin/art'
import type { SkinChange, SkinLayout, SkinWindow } from './skin/layout'
import type { SkinFont } from './skin/font'
import type { RowKind } from './skin/rows'
import type { SkinScript } from './skin/script'
import type { SkinVisualizer } from './visual/shader'
import type { Track } from './model'
import { app } from './state'
import { painting } from './painting'

// Group names match the Winamp Modern color presets bundled under the MIT license.
// The reference is the color the built-in artwork uses for the middle of that surface.
export const parts = {
  body: { group: 'Backgrounds', name: 'case', reference: 0xcbd2df },
  shelf: { group: 'Backgrounds2', name: 'shelf', reference: 0xdadfe9 },
  bolt: { group: 'Bolt', name: 'logo', reference: 0xffb800 },
  title: { group: 'Titlebar', name: 'titlebar', reference: 0x23365c },
  titleInk: { group: 'TitlebarText', name: 'titlebarText', reference: 0xe1e5ed },
  trim: { group: 'TitlebarElements', name: 'trim', reference: 0xa4afc3 },
  menu: { group: 'Menubar', name: 'menu', reference: 0xeff2f7 },
  menuInk: { group: 'MenubarText', name: 'menuText', reference: null },
  key: { group: 'Buttons', name: 'buttons', reference: 0xe4e7ee },
  hover: { group: 'ButtonsHover', name: 'buttonsHover', reference: 0xd7e7ff },
  keyInk: { group: 'ButtonText', name: 'buttonText', reference: null },
  active: { group: 'ButtonsActive', name: 'activeIcon', reference: 0x4488e0 },
  glow: { group: 'ButtonGlow', name: 'lampGlow', reference: null },
  scroll: { group: 'Scrollbar Buttons', name: 'scrollbar', reference: 0xd7dbe4 },
  led: { group: 'Led', name: 'lamp', reference: 0x409fff },
  progress: { group: 'ProgressBar', name: 'progress', reference: 0x315694 },
  display: { group: 'Display', name: 'display', reference: 0x294980 },
  digits: { group: 'DisplayElements', name: 'displayText', reference: null },
  spectrum: { group: 'DisplayVis', name: 'spectrum', reference: null },
  ticker: { group: 'DisplaySongtickerBG', name: 'ticker', reference: 0x142c5a },
  tickerInk: { group: 'DisplaySongticker', name: 'tickerText', reference: null },
  shadeInk: { group: 'DisplaySongtickerShade', name: 'windowshadeText', reference: null },
  text: { group: 'TextDark', name: 'caseText', reference: null },
  scale: { group: 'BGOverlayBright', name: 'equalizerText', reference: null },
  config: { group: 'BG2Textoverlay', name: 'shelfText', reference: null },
  list: { group: 'ListBackground', name: 'list', reference: 0x1c3d7d },
  listInk: { group: 'ListText', name: 'listText', reference: null },
  playing: { group: 'ListTextCurrent', name: 'listPlayingText', reference: null },
  selection: { group: 'ListSelBackground', name: 'selection', reference: 0x6788c9 },
  selectedInk: { group: 'ListTextSelected', name: 'selectionText', reference: null },
} as const

export type SkinPart = keyof typeof parts
export const partNames = Object.keys(parts) as SkinPart[]

type RGB = [number, number, number]
const channels = (color: number): RGB => [color >> 16, (color >> 8) & 255, color & 255]
const brightness = (c: RGB) => (54 * c[0] + 183 * c[1] + 19 * c[2]) / 256
const limit = (value: number) => Math.min(255, Math.max(0, value))

// Presets give three gains in 1/4096 units, a grayscale mode and a highlight boost.
// Installed skins map brightness to a ramp through the color they name.
export class Tone {
  private gain: RGB = [1, 1, 1]
  private gray = 0
  private boost = false
  private ramp: { light: number; color: RGB }[] = []

  constructor(values: number[] = [0, 0, 0, 0, 0]) {
    this.gain = [1 + values[0] / 4096, 1 + values[1] / 4096, 1 + values[2] / 4096]
    this.gray = values[3]
    this.boost = values[4] !== 0
  }
  static ramp(color: number, reference: number | null, shadow?: number, highlight?: number) {
    const tone = new Tone()
    const middle = channels(color)
    if (reference === null) {
      tone.ramp = [{ light: 0, color: middle }]
      return tone
    }
    const light = brightness(channels(reference))
    const bright = middle.map(v => limit((v * 255) / light))
    tone.ramp = [
      { light: 0, color: shadow === undefined ? [0, 0, 0] : channels(shadow) },
      { light, color: middle },
      {
        light: 255,
        color: highlight === undefined ? (bright.map(v => v + (255 - v) * 0.18) as RGB) : channels(highlight),
      },
    ]
    return tone
  }
  apply(r: number, g: number, b: number): RGB {
    const c: RGB = [limit(r), limit(g), limit(b)]
    const ramp = this.ramp
    if (ramp.length === 1) return ramp[0].color
    if (ramp.length) {
      const light = brightness(c)
      const low = light < ramp[1].light ? 0 : 1
      const share = (light - ramp[low].light) / (ramp[low + 1].light - ramp[low].light)
      return [0, 1, 2].map(i => ramp[low].color[i] + (ramp[low + 1].color[i] - ramp[low].color[i]) * share) as RGB
    }
    if (this.gray === 1) c.fill(Math.max(...c))
    if (this.gray === 2) c.fill((c[0] + c[1] + c[2]) / 3)
    if (this.boost) for (let i = 0; i < 3; i++) c[i] = 127.5 + c[i] / 2
    return [limit(c[0] * this.gain[0]), limit(c[1] * this.gain[1]), limit(c[2] * this.gain[2])]
  }
  rgb(color: number) {
    const c = this.apply(...channels(color))
    return (Math.floor(c[0]) << 16) | (Math.floor(c[1]) << 8) | Math.floor(c[2])
  }
}

export type ArtMatch = 'none' | 'family' | 'own'
export type State = Record<string, unknown>

export interface MenuStyle {
  row: number
  separator: number
  edge: number
  text: number
  width: number
}
export const standardMenu: MenuStyle = { row: 21.5, separator: 8.5, edge: 3.5, text: 23, width: 146.5 }

export interface SkinContent {
  meter: number[]
  corners?: number
  onePlayButton: boolean
  layouts: Partial<Record<SkinWindow, SkinLayout>>
  margins: Partial<Record<SkinWindow, Edges>>
  art: Map<string, SkinArt>
  fonts: Map<string, SkinFont>
  sounds: Map<string, HTMLAudioElement>
  script?: string
  rows: Partial<Record<RowKind, SkinLayout>>
  heights: Partial<Record<RowKind, number>>
  menu: MenuStyle
  visualizers: SkinVisualizer[]
}

export const emptyContent = (): SkinContent => ({
  meter: [],
  onePlayButton: false,
  layouts: {},
  margins: {},
  art: new Map(),
  fonts: new Map(),
  sounds: new Map(),
  rows: {},
  heights: {},
  menu: standardMenu,
  visualizers: [],
})

export interface Marks {
  down?: boolean
  on?: boolean
  off?: boolean
  selected?: boolean
  playing?: boolean
  hot?: boolean
  alternate?: boolean
}

export interface Painting extends Marks {
  colors?: readonly SkinPart[]
  change?: SkinChange
  ink?: Color
  track?: Track | null
  state?: () => State
}

let count = 0

export class SkinTheme {
  readonly id = ++count
  artist: SkinScript | null = null
  private resolved = new Map<number, number>()
  private colors = new Map<number, Color>()

  constructor(
    readonly name: string,
    readonly tones: Partial<Record<SkinPart, Tone>> = {},
    private readonly glass: number[] = [],
    private readonly metal: number[] = [],
    readonly content: SkinContent = emptyContent(),
    // The key of an installed skin. The built-in themes have none.
    readonly key: string | null = null,
    readonly isLoaded = true,
  ) {}
  get isPreset() {
    return Object.keys(this.tones).length > 0
  }
  get isInstalled() {
    return this.key !== null
  }

  rgb(source: number, part: SkinPart = 'body'): number {
    const tone = this.tones[part]
    if (tone) return tone.rgb(source)
    if (!this.glass.length) return source
    const known = this.resolved.get(source)
    if (known !== undefined) return known
    const [red, green, blue] = channels(source)
    // Preserve the orange bolt and other non-skin signal colors.
    if (blue < red || blue < green) return source
    const light = Math.floor((54 * red + 183 * green + 19 * blue) / 256)
    const stops = [0, 24, 60, 120, 188, 255]
    const found = stops.findIndex(stop => stop > light)
    const high = found < 0 ? 5 : found
    const low = high - 1
    const fraction = (light - stops[low]) / (stops[high] - stops[low])
    const saturation = Math.min(1, Math.max(0, (blue - red - 20) / 38))
    const channel = (shift: number) => {
      const shade = (palette: number[]) => {
        const first = (palette[low] >> shift) & 255
        return first + fraction * (((palette[high] >> shift) & 255) - first)
      }
      return Math.round(shade(this.metal) * (1 - saturation) + shade(this.glass) * saturation)
    }
    const color = (channel(16) << 16) | (channel(8) << 8) | channel(0)
    this.resolved.set(source, color)
    return color
  }
  color(source: number, part: SkinPart = 'body') {
    const key = partNames.indexOf(part) * 0x1000000 + source
    let color = this.colors.get(key)
    if (!color) {
      color = Color.hex(this.rgb(source, part))
      this.colors.set(key, color)
    }
    return color
  }

  private static own(family: string, id?: string | null) {
    if (id == null) return null
    const name = alias(id)
    return custom.includes(family) || family === 'text' || names[family]?.includes(name) ? family + '.' + name : null
  }

  // Artwork for one control replaces its icon as well. Family artwork keeps the icon.
  paint(family: string, id: string | null | undefined, r: R, how: Painting = {}): ArtMatch {
    const { art } = this.content
    const across = id === 'hthumb' && art.has('scrollKey.thumbAcross')
    const own = SkinTheme.own(family, across ? 'thumbAcross' : id)
    painting.view?.mark(own ?? family, r, how.colors ?? [])
    const artist = this.artist
    if (!art.size && !artist) return 'none'
    const flags = [how.down, how.on, how.off, how.selected, how.playing, how.hot, how.alternate]
    const scripted = (name: string) => {
      const values: State = { ...how.state?.() }
      states.forEach((key, i) => (values[key] = !!flags[i]))
      values.name = own ?? family
      values.id = id == null ? '' : alias(id)
      if (how.ink) values.ink = how.ink.hex
      if (id != null && (family === 'groove' || family === 'thumb')) values.value = app.skinValue(id)
      return artist!.paint(name, r, values, how.track ?? painting.view?.subject ?? null)
    }
    const tries: [string | null, ArtMatch][] = [
      [own, 'own'],
      [family, 'family'],
    ]
    for (const [name, match] of tries) {
      if (!name) continue
      if (artist?.painters.has(name)) return scripted(name)
      for (let i = 0; i < flags.length; i++) {
        const found = flags[i] && art.get(name + ':' + states[i])
        if (found) {
          found.draw(r, how.change, how.ink)
          return match
        }
      }
      const found = art.get(name)
      if (found) {
        found.draw(how.down ? r.offset(0, 0.7) : r, how.change, how.ink)
        return match
      }
    }
    if (artist?.painters.has('*')) return scripted('*')
    return 'none'
  }
  keepsStandard(match: ArtMatch, family: string, id?: string | null) {
    return match === 'none' || (match === 'family' && this.isScripted(family, id))
  }
  isScripted(family: string, id?: string | null) {
    const painters = this.artist?.painters
    if (!painters) return false
    const own = SkinTheme.own(family, id)
    if (own) {
      if (painters.has(own)) return true
      if (this.content.art.has(own)) return false
    }
    return painters.has(family) || (!this.content.art.has(family) && painters.has('*'))
  }
  hasArt(name: string) {
    const { art } = this.content
    const painters = this.artist?.painters
    if (art.has(name) || art.has(name + ':on') || painters?.has(name) || painters?.has('*')) return true
    if (!name.startsWith('window.')) return false
    return art.has('window') || !!painters?.has('window')
  }
}

const palettes: [string, number[], number[]][] = [
  [
    'Graphite',
    [0x000000, 0x101319, 0x292d35, 0x626b7b, 0xabb5c2, 0xffffff],
    [0x000000, 0x15171a, 0x35393f, 0x696e76, 0xb4b9c0, 0xffffff],
  ],
  [
    'Ocean',
    [0x000000, 0x021e2b, 0x00435b, 0x00829a, 0x72d4df, 0xffffff],
    [0x000000, 0x0d1c24, 0x274351, 0x5c8290, 0xaac8d0, 0xffffff],
  ],
  [
    'Copper',
    [0x000000, 0x301206, 0x6c2f10, 0xac5626, 0xffae68, 0xffffff],
    [0x000000, 0x25170f, 0x553a2d, 0x996d55, 0xdeb898, 0xffffff],
  ],
  [
    'Moss',
    [0x000000, 0x0d210d, 0x234a21, 0x51843a, 0xa6d779, 0xffffff],
    [0x000000, 0x141e14, 0x364932, 0x6a835e, 0xbac9aa, 0xffffff],
  ],
  [
    'Violet',
    [0x000000, 0x1e103d, 0x472775, 0x8253b5, 0xc79afa, 0xffffff],
    [0x000000, 0x1b1726, 0x443957, 0x80729a, 0xc6bbdc, 0xffffff],
  ],
]

const modern = (presets as { name: string; groups: Record<string, number[]> }[]).map(preset => {
  const tones: Partial<Record<SkinPart, Tone>> = {}
  for (const part of partNames) {
    const values = preset.groups[parts[part].group]
    if (values?.length === 5) tones[part] = new Tone(values)
  }
  const content = emptyContent()
  if (preset.name === "Good Ol' Winamp") content.meter = [0xed1e00, 0xe9a600, 0xf4e800, 0x53e600, 0x00e000]
  return new SkinTheme(preset.name, tones, [], [], content)
})

export const builtIn = [
  new SkinTheme('Winamp Modern'),
  ...palettes.map(([name, glass, metal]) => new SkinTheme(name, {}, glass, metal)),
  ...modern,
]

export let theme: SkinTheme = builtIn[0]
export function setTheme(next: SkinTheme) {
  theme = next
}

export let installed: SkinTheme[] = []
export let themes: SkinTheme[] = []

export function setInstalled(next: SkinTheme[]) {
  installed = next
  const byName = (a: SkinTheme, b: SkinTheme) =>
    a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: 'base' })
  const rest = builtIn.slice(1)
  themes = [
    builtIn[0],
    ...[...next].sort(byName),
    ...rest.filter(t => t.isPreset).sort(byName),
    ...rest.filter(t => !t.isPreset).sort(byName),
  ]
}
setInstalled([])

export const skin = (rgb: number, part: SkinPart = 'body') => theme.color(rgb, part)

// The built-in artwork uses pure white for its highlights. On an installed skin they
// follow the surface, which may be dark.
export const shine = (part: SkinPart = 'body') => (theme.isInstalled ? skin(0xffffff, part) : white)

const contrast = (a: number, b: number) => (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)

// Some original presets use light backgrounds. Keep interactive text legible
// even when a menu, list or search field uses a different material.
export function legible(ink: Color, surface: Color, minimum = 3) {
  if (!theme.isPreset || theme.isInstalled) return ink
  if (contrast(ink.luminance, surface.luminance) >= minimum) return ink
  return surface.luminance > 0.179 ? black : white
}

export const inks = {
  get case() {
    return legible(skin(0x131929, 'text'), skin(0xd2d9e6))
  },
  get menu() {
    return legible(skin(0x000000, 'menuInk'), skin(0xeff2f7, 'menu'))
  },
  get key() {
    return legible(skin(0x000000, 'keyInk'), skin(0xe4e7ef, 'key'))
  },
  get windowKey() {
    if (!theme.isInstalled) return skin(0x111523)
    return skin(0xe0e5ef, 'trim').luminance > 0.179 ? black : white
  },
  get lcd() {
    return legible(skin(0xffffff, 'digits'), skin(0x294980, 'display'), 4.5)
  },
  get listFace() {
    return skin(0x1c3d7d, 'list')
  },
  get selectedFace() {
    return skin(0x6788c9, 'selection')
  },
  row(selected: boolean, playing = false) {
    let color = playing ? skin(0xb0d8ff, 'playing') : skin(0xffffff, selected ? 'selectedInk' : 'listInk')
    if (selected && playing && theme.isInstalled && contrast(color.luminance, this.selectedFace.luminance) < 3) {
      color = skin(0xffffff, 'selectedInk')
    }
    return legible(color, selected ? this.selectedFace : this.listFace, 4.5)
  },
}

