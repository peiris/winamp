import { rect, R, type Size } from '../geometry'
import {
  average, Builder, characters, color as parseColor, contrast, hex, opacity, type Options, type SkinWindow,
  type Source,
} from './builder'
import { brush, compose, decode, Fault, fileLimit, pixelLimit, type Brush, type Picture } from './picture'
import { readable, readTag, type Node } from './xml'

type Anchor = 'low' | 'middle' | 'high' | 'both'
interface Place {
  frame: R
  across: Anchor
  down: Anchor
}
interface Shown {
  name: string
  image: Picture
  frame: R
  options: Options
}
type Values = Map<string, string>

const words = (anchor: Anchor, low: string, high: string) =>
  ({ low: [low], high: [high], both: [low, high], middle: ['center'] })[anchor]
const anchorOf = ({ across, down }: Place) =>
  [...words(across, 'left', 'right'), ...words(down, 'top', 'bottom')].join(' ')
const value = (node: Node, key: string) => node.values.get(key)
const low = (node: Node, key: string) => (node.values.get(key) ?? '').toLowerCase()
const parseNumber = (text: string | undefined) => {
  const digits = text?.trim() ?? ''
  return /^[+-]?(\d+\.?\d*|\.\d+)(e[+-]?\d+)?$/i.test(digits) && Number.isFinite(Number(digits)) ? Number(digits) : null
}
const number = (node: Node, key: string) => {
  const found = parseNumber(value(node, key))
  return found === null ? null : Math.min(100_000, Math.max(-100_000, found))
}
const flag = (node: Node, key: string) => low(node, key) === '1' || low(node, key) === 'true'
const isDrawer = (node: Node) => low(node, 'id').includes('drawer')
const plays = (node: Node) => low(node, 'action') === 'play'
const integral = (r: R): Size => ({ w: Math.ceil(r.maxX) - Math.floor(r.x), h: Math.ceil(r.maxY) - Math.floor(r.y) })
const merge = (into: Map<string, Values>, key: string, values: Iterable<[string, string]>) => {
  const known = new Map(into.get(key))
  for (const [name, text] of values) known.set(name, text)
  into.set(key, known)
}
const targets = (node: Node) => low(node, 'target').split(';').filter(target => target)
const windowName = (window: SkinWindow) =>
  ({ player: 'Winamp', windowshade: 'Winamp', playlist: 'Playlist Editor', library: 'Media Library', video: 'Video' })[
    window
  ]
const complex = 'The skin is too complex'
const pickers: [string, string][] = [
  ['shuffle', 'shuffle'], ['repeat', 'repeat'], ['always on top', 'onTop'],
]
const toggles: [string, string][] = [
  ['pl', 'playlist'], ['45f3f7c1', 'playlist'], ['ml', 'library'], ['6b0edf80', 'library'], ['video', 'video'],
  ['f0816d7b', 'video'], ['avs', 'video'], ['0000000a', 'video'],
]
const named: [string, string][] = [
  ['mute', 'mute'], ['shuffle', 'shuffle'], ['repeat', 'repeat'], ['presets', 'presets'], ['drawer', 'drawer'],
  ['config', 'drawer'],
]
const actions = new Map([
  ['prev', 'previous'], ['play', 'play'], ['pause', 'pause'], ['stop', 'stop'], ['next', 'next'], ['eject', 'open'],
  ['eject_url', 'url'], ['eject_dir', 'folder'], ['minimize', 'minimize'], ['close', 'close'], ['sysmenu', 'menu'],
  ['menu', 'menu'], ['controlmenu', 'menu'], ['switch', 'shade'], ['eq_toggle', 'eq'], ['eq_auto', 'autoEQ'],
  ['eq_presets', 'presets'], ['vis_next', 'visualization'], ['vis_menu', 'visualization'], ['pe_add', 'playlistAdd'],
  ['pe_rem', 'playlistRemove'], ['pe_sel', 'playlistSelect'], ['pe_misc', 'playlistMisc'],
  ['pe_list', 'playlistManage'], ['wa5:prefs', 'menu'],
])
const menus = new Map([
  ['file', 'menuFile'], ['play', 'menuPlay'], ['options', 'menuOptions'], ['windows', 'menuView'], ['view', 'menuView'],
  ['help', 'menuHelp'], ['playlist', 'menuPlaylist'], ['sort', 'menuSort'],
])
const lit = new Map([
  ['eq', 'eq'], ['autoEQ', 'autoEQ'], ['playlist', 'playlist'], ['library', 'library'], ['video', 'video'],
  ['mute', 'muted'], ['shuffle', 'shuffle'], ['repeat', 'repeat'], ['onTop', 'onTop'],
])
const templates = new Map([
  ['time', '{elapsed}'], ['songname', '{song}'], ['songtitle', '{title}'], ['songartist', '{artist}'],
  ['songbitrate', '{kbps}'], ['songsamplerate', '{khz}'], ['songlength', '{duration}'], ['timeelapsed', '{elapsed}'],
  ['timeremaining', '{remaining}'], ['pe_info', '{selected}/{total}'],
])

export class Modern {
  private readonly out: Builder
  private files = new Map<string, string>()
  private root = ''
  private bitmaps = new Map<string, Node>()
  private aliases = new Map<string, string>()
  private letters = new Map<string, Node>()
  private colors = new Map<string, Node>()
  private groups = new Map<string, Node>()
  private kinds = new Map<string, string>()
  private sheets = new Map<string, Picture>()
  private cuts = new Map<string, Picture | null>()
  private madeFonts = new Map<string, string>()
  private nodes = 0
  private remaining = 16 << 20
  private pixels = pixelLimit
  private visits = 0
  private hidden = new Set<string>()
  private sent = new Map<string, Values>()
  private scoped = new Map<string, Map<string, Values>>()
  private drawerTop = 0
  private count = 0
  private pictures: Shown[] = []
  private holes: { image: Picture; area: R }[] = []
  private containers: Node[] = []
  private theme = new Map<string, Node>()
  private shown: { image: Picture; frame: R }[] = []
  private covered = 0
  private keepsDrawers = false
  private attached = false
  private clip: { image: Picture; area: R } | null = null
  private addOn = false
  private ruler: Brush = brush(1, 1)
  scripts = 0

  constructor(
    private readonly source: Source,
    progress: (share: number) => void,
  ) {
    this.out = new Builder(1, 1, progress)
    for (const name of source.names) if (!name.startsWith('__MACOSX')) this.files.set(name.toLowerCase(), name)
    const main = [...this.files.keys()].filter(name => name === 'skin.xml' || name.endsWith('/skin.xml'))
      .sort((a, b) => a.length - b.length)[0]
    if (main === undefined) throw new Fault('There is no skin.xml in this skin')
    this.root = main.slice(0, -'skin.xml'.length)
  }

  async convert(fallback: string) {
    const info = new Map<string, string>()
    const themes: Node[] = []
    const collect = (node: Node) => {
      const id = low(node, 'id')
      switch (node.name) {
        case 'bitmap':
          if (!this.bitmaps.has(id)) this.bitmaps.set(id, node)
          break
        case 'elementalias':
          if (node.values.has('target')) this.aliases.set(id, low(node, 'target'))
          else this.aliases.delete(id)
          break
        case 'bitmapfont':
        case 'truetypefont':
          this.letters.set(id, node)
          break
        case 'color':
          this.colors.set(id, node)
          break
        case 'groupdef':
          this.groups.set(id, node)
          if (node.values.has('xuitag')) this.kinds.set(low(node, 'xuitag'), id)
          break
        case 'container':
          this.containers.push(node)
          break
        case 'gammaset':
          themes.push(node)
          break
        case 'script':
          this.scripts++
          break
        case 'name':
        case 'author': {
          const text = value(node, 'text')
          if (text !== undefined && !info.has(node.name)) info.set(node.name, text)
        }
      }
      node.children.forEach(collect)
    }
    for (const node of await this.load(this.root + 'skin.xml', 0, [])) collect(node)
    const container = (names: string[], guid: string) =>
      this.containers.find(node => names.includes(low(node, 'id'))) ??
      this.containers.find(node => low(node, 'component').includes(guid))
    const theme = themes.find(node => low(node, 'id').includes('default')) ?? themes[0]
    for (const node of theme?.children ?? []) this.theme.set(low(node, 'id'), node)
    await this.readColors()
    const main = container(['main'], '-')
    if (!main) {
      throw new Fault(this.addOn
        ? 'This skin is only artwork for ClassicPro, a Winamp add-on that holds its windows'
        : 'This skin has no main window that can be carried over')
    }
    const { out } = this
    await this.build('player', main, 'normal')
    if (out.parts.has('player') && !out.has('band.1', 'player')) await this.addEqualizer(main)
    if ((out.parts.get('player')?.size ?? 0) <= 2) {
      throw new Fault('This skin builds its main window with compiled scripts, which only run in Winamp')
    }
    await this.build('windowshade', main, 'shade')
    for (const [window, names, guid, needed] of [
      ['playlist', ['pledit', 'pl', 'playlist'], '45f3f7c1', 'list'],
      ['library', ['ml', 'medialibrary', 'library'], '6b0edf80', 'list'],
      ['video', ['video', 'myvideownd'], 'f0816d7b', 'screen'],
    ] as [SkinWindow, string[], string, string][]) {
      const node = container(names, guid)
      if (!node) continue
      await this.build(window, node, 'normal')
      if (!out.has(needed, window)) out.close(window)
    }
    return out.finish(info.get('name') ?? fallback, info.get('author') ?? '')
  }
  private async addEqualizer(main: Node) {
    const others = [...this.containers.filter(node => low(node, 'id') !== 'main'), main]
    for (const box of others) {
      const isMain = low(box, 'id') === 'main'
      for (const layout of box.children) {
        if (layout.name !== 'layout' || (isMain && ['normal', 'shade'].includes(low(layout, 'id')))) continue
        if (!this.carries(layout, node => low(node, 'action') === 'eq_band')) continue
        const size = await this.sizeOf(layout, box, 60)
        if (size && size.w < size.h * 5) await this.attach(layout, size)
        else this.drawer()
        return
      }
    }
    this.drawer()
  }

  private async load(path: string, level: number, inside: string[]): Promise<Node[]> {
    const key = path.toLowerCase()
    const name = this.files.get(key)
    if (inside.length >= 12 || inside.includes(key) || name === undefined) return []
    const text = readable(await this.source.read(name, Math.min(this.remaining, 4 << 20)))
    this.remaining -= Math.max(1000, text.length)
    if (this.remaining <= 0) throw new Fault(complex)
    const folder = path.slice(0, path.lastIndexOf('/') + 1)
    const stack: Node[] = [{ name: '', values: new Map(), children: [] }]
    const close = () => {
      const node = stack.pop()!
      stack[stack.length - 1].children.push(node)
    }
    let [last, at, broken] = [0, 0, 0]
    for (;;) {
      const start = text.indexOf(60, at)
      if (start < 0) break
      const tag = readTag(text, start)
      if (!tag) {
        if (++broken >= 5000) throw new Fault(complex)
        at = start + 1
        continue
      }
      at = tag.end
      if (++this.nodes >= 200_000) throw new Fault(complex)
      if (tag.isEnd) {
        const words = new TextDecoder().decode(text.subarray(last, start)).trim()
        const index = stack.findLastIndex(node => node.name === tag.name)
        if (index > 0) {
          const node = stack[index]
          if (words && node.children.length === 0 && !node.values.has('text')) node.values.set('text', words)
          while (stack.length > index) close()
        }
        last = at
        continue
      }
      last = at
      if (tag.name === 'include') {
        const file = tag.values.get('file')
        if (file?.toLowerCase().includes('classicpro')) this.addOn = true
        const found = file === undefined ? null : this.find(file, folder)
        if (found !== null) {
          const nodes = await this.load(found, level + stack.length, [...inside, key])
          const { children } = stack[stack.length - 1]
          for (const node of nodes) children.push(node)
        }
        continue
      }
      while (stack.length > 1 && level + stack.length > 200) close()
      stack.push({ name: tag.name, values: tag.values, children: [] })
      if (tag.isWhole) close()
    }
    while (stack.length > 1) close()
    return stack[0].children
  }
  private spend({ w, h }: Size) {
    const area = Math.max(0, w) * Math.max(0, h)
    if (!(area <= this.pixels)) return false
    this.pixels -= Math.floor(area)
    return true
  }
  // Paths can use backslashes, any letter case, and the skin's own folder name.
  private find(path: string, folder: string) {
    if (path.length >= 1000) return null
    const pieces = path.replaceAll('\\', '/').toLowerCase().split('/').filter(piece => piece && piece !== '.')
    for (const base of [folder, this.root]) {
      const candidate = (base + pieces.join('/')).toLowerCase()
      if (this.files.has(candidate)) return candidate
    }
    while (pieces.length > 0) {
      pieces.shift()
      const candidate = (this.root + pieces.join('/')).toLowerCase()
      if (this.files.has(candidate)) return candidate
    }
    return null
  }

  private async image(name: string | undefined): Promise<Picture | null> {
    if (!name) return null
    let id = name.toLowerCase()
    for (let i = 0; i < 5; i++) id = this.aliases.get(id) ?? id
    const known = this.cuts.get(id)
    if (known) return known
    const node = this.bitmaps.get(id)
    const file = (node && value(node, 'file')) ?? (id.includes('.') ? id : null)
    const found = file === null ? null : this.find(file, this.root)
    if (found === null) return null
    let sheet = this.sheets.get(found)
    if (!sheet) {
      const data = await this.source.read(this.files.get(found)!, fileLimit).catch(() => null)
      const picture = data && (await decode(data))
      if (!picture || !this.spend(picture.size)) return null
      sheet = picture
      this.sheets.set(found, sheet)
    }
    const x = (node && number(node, 'x')) ?? 0
    const y = (node && number(node, 'y')) ?? 0
    const w = (node && number(node, 'w')) ?? sheet.width - x
    const h = (node && number(node, 'h')) ?? sheet.height - y
    const part = sheet.crop(standard(x, y, w, h))
    const cut = part && this.tinted(part, node && value(node, 'gammagroup'))
    this.cuts.set(id, cut)
    return cut
  }
  // A color theme gives each group of pictures its own gray, brightness and channel strength.
  private tint(group: string | undefined) {
    const node = this.theme.get((group ?? '').toLowerCase())
    if (!node) return null
    const values = (value(node, 'value') ?? '').split(',').flatMap(text => parseNumber(text) ?? [])
    if (values.length !== 3) return null
    const gray = number(node, 'gray') ?? 0
    const boost = number(node, 'boost') ?? 0
    if (values.every(value => value === 0) && gray === 0 && boost === 0) return null
    const light = boost === 1 ? 128 : boost === 2 ? 32 : 0
    const strength = boost === 2 ? 4 : 1
    return (color: number[]) => {
      const one = gray === 1 ? Math.max(...color) : (color[0] + color[1] + color[2]) / 3
      return color.map((part, i) =>
        Math.min(255, Math.max(0, ((gray === 0 ? part : one) + light) * strength * (1 + values[i] / 4096))))
    }
  }
  private tinted(image: Picture, group: string | undefined) {
    const tint = this.tint(group)
    if (!tint || !this.spend(image.size)) return image
    return compose(image.size, 1, ({ picture: { data } }) => {
      data.set(image.data)
      for (let i = 0; i < data.length; i += 4) {
        const alpha = data[i + 3]
        if (alpha === 0) continue
        const color = tint([0, 1, 2].map(c => (data[i + c] * 255) / alpha))
        for (let c = 0; c < 3; c++) data[i + c] = Math.floor((color[c] * alpha) / 255)
      }
    }) ?? image
  }
  private color(text: string | undefined, group?: string) {
    if (text === undefined) return null
    const node = this.colors.get(text.toLowerCase())
    const found = (node && value(node, 'value')) ?? text
    let numbers = found.split(',').map(part => part.trim()).filter(part => /^[+-]?\d+$/.test(part)).map(Number)
    const digits = parseColor(found)
    if (digits !== null) numbers = [digits >> 16, (digits >> 8) & 255, digits & 255]
    if (numbers.length < 3) return null
    const tint = this.tint((node && value(node, 'gammagroup')) ?? group)
    return hex(tint ? tint(numbers.slice(0, 3)).map(Math.floor) : numbers)
  }
  private async readColors() {
    const { colors } = this.out
    for (const [name, ids] of [
      ['list', ['wasabi.list.background']], ['listText', ['wasabi.list.text', 'studio.list.text']],
      ['listPlayingText', ['wasabi.list.text.current', 'pledit.text.current']],
      ['selection', ['wasabi.list.text.selected.background', 'studio.list.item.selected', 'wasabi.list.item.selected']],
      ['selectionText',
        ['wasabi.list.text.selected', 'studio.list.item.selected.fg', 'wasabi.list.item.selected.fg']],
      ['buttonText', ['wasabi.button.text']], ['windowshadeText', ['font.display.songtickershade']],
    ] as [string, string[]][]) {
      const found = ids.filter(id => this.colors.has(id)).map(id => this.color(id)).find(color => color !== null)
      if (found) colors[name] = found
    }
    if (!colors.list && typeof colors.listText === 'string') {
      colors.list = contrast(colors.listText, '#000000') > 5 ? '#000000' : '#FFFFFF'
    }
    colors.display = colors.list
    colors.displayText = colors.listText
    colors.case = '#8C95A8'
    for (const id of ['wasabi.frame.basetexture', 'studio.basetexture', 'player.main.bg', 'player.main.center']) {
      const image = await this.image(id)
      if (!image) continue
      colors.case = average(image)
      break
    }
  }

  private async build(window: SkinWindow, container: Node, kind: string) {
    const layouts = container.children.filter(node => node.name === 'layout')
    const layout =
      layouts.find(node => low(node, 'id') === kind) ??
      (kind === 'normal' ? layouts.find(node => low(node, 'id') !== 'shade') : undefined)
    if (!layout) return
    const back = await this.backing(layout)
    const least = { w: number(layout, 'minimum_w') ?? 0, h: number(layout, 'minimum_h') ?? 0 }
    const size = await this.sizeOf(layout, container, 14)
    if (!size) return
    const { w, h } = size
    const options: Options = {}
    const isFixed = (side: string) => value(layout, 'maximum_' + side) === value(layout, 'minimum_' + side)
    const wide = (least.w > 0 && !isFixed('w')) || (window !== 'player' && !back)
    const tall = window !== 'player' && window !== 'windowshade' && least.h > 0 && !isFixed('h')
    if (wide || tall) {
      options.resize = wide && tall ? 'both' : wide ? 'width' : 'height'
      options.min = [
        Math.max(60, Math.min(w, least.w)), Math.max(14, window === 'player' ? 14 : Math.min(h, least.h)),
      ]
    }
    this.out.open(window, size, options)
    if (window === 'player') {
      this.keepsDrawers = !this.carries(layout, plays, node => node.name === 'group' && isDrawer(node))
    }
    await this.fill(window, layout, { frame: rect(0, 0, w, h), across: 'both', down: 'both' })
    const framed = window === 'playlist' || window === 'library' || window === 'video'
    if (!this.out.parts.get(window)?.size || (framed && this.covered < w * h * 0.4)) this.out.close(window)
  }
  private async sizeOf(layout: Node, container: Node, least: number): Promise<Size | null> {
    const back = await this.backing(layout)
    const side = (key: string, back: number | undefined) =>
      number(layout, key) ?? number(layout, 'default_' + key) ??
      Math.max(number(layout, 'minimum_' + key) ?? 0, back ?? number(container, 'default_' + key) ?? 0)
    const w = side('w', back?.width)
    const h = side('h', back?.height)
    return w >= 60 && w <= 1600 && h >= least && h <= 1200 ? { w, h } : null
  }
  private async backing(layout: Node) {
    return (await this.image(value(layout, 'alphabackground'))) ?? this.image(value(layout, 'background'))
  }
  private carries(node: Node, test: (node: Node) => boolean, skips: (node: Node) => boolean = () => false) {
    const seen = new Set<string>()
    const search = (node: Node, depth: number): boolean => {
      this.visits++
      if (test(node)) return true
      if (depth >= 200 || this.visits >= 2_000_000 || skips(node)) return false
      const ids = [node.name === 'group' ? value(node, 'id') : this.kinds.get(node.name), value(node, 'content')]
        .flatMap(id => id?.toLowerCase() ?? []).filter(id => !seen.has(id) && seen.add(id))
      return node.children.some(child => search(child, depth + 1)) || ids.some(id => {
        const group = this.groups.get(id)
        return group ? search(group, depth + 1) : false
      })
    }
    return search(node, 0)
  }

  private async fill(window: SkinWindow, layout: Node, whole: Place) {
    this.covered = 0
    this.hidden = new Set()
    this.sent = new Map()
    this.scoped = new Map()
    for (const node of layout.children) {
      if (node.name === 'hideobject') for (const target of targets(node)) this.hidden.add(target)
      if (node.name === 'sendparams') for (const target of targets(node)) merge(this.sent, target, node.values)
    }
    this.picture(window, await this.backing(layout), whole, layout)
    // Some skins float their frame over the window as a second one that a script keeps in place.
    const id = new Map<SkinWindow, string>([['playlist', 'pl'], ['library', 'ml'], ['video', 'vd']]).get(window)
    const frame = id && this.containers.find(node => low(node, 'id') === 'cont.clear.' + id)
      ?.children.find(node => node.name === 'layout')
    if (frame) await this.walk(frame.children, whole, window, 0)
    await this.walk(layout.children, whole, window, 0)
    this.finish(window)
  }
  private async attach(layout: Node, { w, h }: Size) {
    const top = this.drawerTop
    this.out.resize('player', top, h, Math.max(this.limits('player').w, w))
    this.opener()
    this.attached = true
    await this.fill('player', layout, { frame: rect(0, top, w, h), across: 'low', down: 'low' })
    this.attached = false
  }
  private opener() {
    const parts = this.out.parts.get('player')?.values() ?? []
    if ([...parts].some(({ action }) => action === 'drawer')) return
    this.out.place('key.config', 'player', this.spot({ w: 26, h: 10 }))
  }
  private alpha(size: Size) {
    const image = compose(size, 1, sheet => {
      for (const { image, frame } of this.shown) sheet.draw(image, frame)
    })
    if (!image) return null
    return (x: number, y: number) =>
      x >= 0 && y >= 0 && Math.floor(x) < image.width && Math.floor(y) < image.height
        ? image.data[(Math.floor(y) * image.width + Math.floor(x)) * 4 + 3] : 0
  }
  private trim() {
    const { w, h } = this.limits('player')
    const alpha = this.alpha({ w, h })
    if (!alpha) return
    const isWhole = ({ options }: Shown) => Object.keys(options).length === 0 || 'tile' in options
    const whole = new Set(this.pictures.filter(isWhole).map(({ name }) => name))
    let low = 20
    for (const [name, { frame }] of this.out.parts.get('player') ?? []) {
      if (!whole.has(name) && !name.startsWith('text.')) low = Math.max(low, frame[1] + frame[3])
    }
    const shows = (y: number) => {
      for (let x = 0; x < w; x += 2) if (alpha(x, y) > 40) return true
      return false
    }
    for (let y = h - 1; y > low; y--) {
      if (!shows(y)) continue
      low = y + 1
      break
    }
    if (low >= this.drawerTop) return
    this.drawerTop = low
    for (const picture of this.pictures) {
      const { image, frame, options, name } = picture
      if (!isWhole(picture) || frame.maxY <= low || frame.y >= low - 1) continue
      picture.frame = rect(frame.x, frame.y, frame.w, low - frame.y)
      if (Object.keys(options).length === 0) {
        const height = Math.max(1, Math.round((image.height * (low - frame.y)) / frame.h))
        picture.image = image.crop(rect(0, 0, image.width, height)) ?? image
      }
      this.out.move(name, 'player', picture.frame)
    }
  }
  private spot({ w, h }: Size) {
    const area = this.limits('player')
    const standard = rect(Math.max(0, area.w - 34), Math.max(0, this.drawerTop - 12), w, h)
    const alpha = this.alpha({ w: area.w, h: this.drawerTop })
    if (!alpha) return standard
    const taken = [...(this.out.parts.get('player') ?? [])].filter(([name]) => !name.startsWith('picture.'))
      .map(([, { frame: [x, y, w, h] }]) => rect(x, y, w, h).inset(-2))
    for (const free of [true, false]) {
      for (let y = this.drawerTop - h - 3; y >= 0; y -= 2) {
        for (let x = area.w - w - 3; x >= 0; x -= 2) {
          const r = rect(x, y, w, h)
          if (free && taken.some(other => other.intersects(r))) continue
          const isSolid = [0, 1, 2, 3, 4].every(step =>
            [0, h / 2, h - 1].every(down => alpha(x + (step * w) / 4, y + down) > 150))
          if (isSolid) return r
        }
      }
    }
    return standard
  }

  // Winamp cuts these shapes out of the window. Here they are cut out of the pictures.
  private finish(window: SkinWindow) {
    for (const picture of this.pictures) {
      const { frame: r, image } = picture
      const hit = this.holes.filter(({ area }) => area.intersects(r))
      const keys = Object.keys(picture.options)
      const tiled = keys.length === 1 && keys[0] === 'tile'
      if (hit.length > 0 && (keys.length === 0 || tiled)) {
        const tile = image.size
        const size = tiled ? { w: Math.ceil(r.w), h: Math.ceil(r.h) } : tile
        if (!this.spend(size) || ((size.w / tile.w) * size.h) / tile.h >= 100_000) continue
        picture.options = {}
        picture.image = compose(size, 1, sheet => {
          for (let x = 0; x < size.w; x += tile.w) {
            for (let y = 0; y < size.h; y += tile.h) sheet.draw(image, rect(x, y, tile.w, tile.h))
          }
          sheet.mode = 'out'
          const across = size.w / r.w
          const down = size.h / r.h
          for (const { image: hole, area } of hit) {
            sheet.draw(
              hole, rect((area.x - r.x) * across, (area.y - r.y) * down, area.w * across, area.h * down),
            )
          }
        }) ?? image
      }
      if (window === 'player') this.shown.push({ image: picture.image, frame: r })
    }
    if (window === 'player' && !this.attached) this.trim()
    for (const { name, image, options } of this.pictures) this.out.add(name, image, options)
    this.pictures = []
    this.holes = []
  }

  private drawer() {
    const { out, drawerTop: y } = this
    const width = this.limits('player').w
    const color = parseColor(out.colors.case as string)
    if (width < 200 || color === null) return
    const height = 110
    out.resize('player', y, height, width)
    this.opener()
    out.add('picture.drawer', compose({ w: 4, h: 4 }, 1, sheet => sheet.fill(color)))
    out.place('picture.drawer', 'player', rect(4, y, width - 8, height), { anchor: 'left right' })
    for (const [i, name] of ['key.eq', 'key.autoEQ', 'key.presets'].entries()) {
      out.place(name, 'player', rect(12, y + 12 + i * 20, 52, 15))
    }
    out.place('preamp', 'player', rect(76, y + 8, 14, 84), { thumb: [12, 16], track: 9 })
    out.place('equalizer', 'player', rect(104, y + 8, width - 118, 84),
      { thumb: [12, 16], track: 9, labels: true, anchor: 'left right' })
  }

  private place(node: Node, parent: Place, standard: Size | null): Place {
    const fit = (
      start: number, length: number, outer: Anchor, position: number, end: boolean, size: number | null, grows: boolean,
      standard: number | null,
    ): [number, number, Anchor] => {
      const offset = end ? length + position : position
      const extent = grows ? length + (size ?? 0) : (size ?? standard ?? Math.max(1, length - offset))
      const fills = grows || (size === null && standard === null)
      return [start + offset, Math.max(1, extent), outer !== 'both' ? outer : end ? 'high' : fills ? 'both' : 'low']
    }
    const { frame } = parent
    const [x, w, across] = fit(
      frame.x, frame.w, parent.across, number(node, 'x') ?? 0, flag(node, 'relatx'), number(node, 'w'),
      flag(node, 'relatw'), standard?.w ?? null,
    )
    const [y, h, down] = fit(
      frame.y, frame.h, parent.down, number(node, 'y') ?? 0, flag(node, 'relaty'), number(node, 'h'),
      flag(node, 'relath'), standard?.h ?? null,
    )
    return { frame: rect(x, y, w, h), across, down }
  }

  private async walk(list: Node[], parent: Place, window: SkinWindow, depth: number) {
    this.visits += list.length
    if (depth >= 24 || this.visits >= 2_000_000) return
    for (const original of list) {
      if (this.count < 6000) await this.visit(original, parent, window, depth)
    }
  }
  private async visit(node: Node, parent: Place, window: SkinWindow, depth: number) {
    const id = low(node, 'id')
    if ((depth > 0 && this.hidden.has(id)) || value(node, 'visible') === '0') {
      if (window !== 'player' || !this.keepsDrawers || !this.carries(node, plays)) return
    }
    if (window === 'player' && !this.keepsDrawers && node.name === 'group' && isDrawer(node)) {
      await this.handle(id, node, parent, window)
      return
    }
    const sent = depth > 0 ? this.sent.get(id) : undefined
    if (sent) {
      node = { ...node, values: new Map([...node.values, ...[...sent].filter(([key]) => key !== 'target')]) }
    }
    if (number(node, 'alpha') === 0 && node.values.has('image')) return
    if ((number(node, 'sysregion') ?? 0) < 0) {
      const shape = await this.image(value(node, 'image'))
      if (shape) this.holes.push({ image: shape, area: this.place(node, parent, shape.size).frame })
      return
    }
    this.count++
    switch (node.name) {
      case 'group': {
        const before = new Set(this.out.parts.get(window)?.keys())
        await this.expand(id, node, parent, window, depth)
        if (window === 'player' && this.keepsDrawers && isDrawer(node)) {
          this.out.raise(window, name => name.startsWith('button.') && !before.has(name))
        }
        break
      }
      case 'layer': {
        const picture = await this.image(value(node, 'image'))
        this.picture(window, picture, this.place(node, parent, picture && picture.size), node)
        break
      }
      case 'animatedlayer':
        await this.animation(window, node, parent)
        break
      case 'button':
      case 'togglebutton':
      case 'nstatesbutton':
        await this.button(window, node, parent)
        break
      case 'slider':
        await this.slider(window, node, parent)
        break
      case 'status':
        for (const [key, when] of [['stopbitmap', 'stopped'], ['playbitmap', 'playing'], ['pausebitmap', 'paused']]) {
          const picture = await this.image(value(node, key))
          this.picture(window, picture, this.place(node, parent, picture && picture.size), node, { when })
        }
        break
      case 'text':
      case 'songticker':
        await this.text(window, node, parent)
        break
      case 'vis':
      case 'eqvis': {
        // This one is only a shape that Winamp uses to cut the window.
        if (low(node, 'sysregion') === 'and') break
        const name = node.name === 'vis' ? 'spectrum' : 'curve'
        if (name === 'spectrum' && !this.out.colors.spectrum) {
          const bands = Array.from({ length: 16 }, (_, i) => this.color(value(node, `colorband${i + 1}`)))
            .filter(color => color !== null)
          if (bands.length === 16) this.out.colors.spectrum = bands.reverse()
        }
        this.put(name, window, this.place(node, parent, null), node)
        break
      }
      case 'grid':
        await this.grid(window, node, parent)
        break
      case 'rect':
        this.box(window, node, parent)
        break
      case 'menu': {
        const action = menus.get(low(node, 'menu').split(/[:_]/).filter(word => word).pop() ?? '')
        if (!action) break
        this.count++
        this.put(`button.${action}${this.count}`, window, this.place(node, parent, null), node, { action })
        break
      }
      case 'component':
      case 'windowholder':
        this.holder(window, this.place(node, parent, null))
        break
      default: {
        const kind = this.kinds.get(node.name)
        if (kind !== undefined) await this.expand(kind, node, parent, window, depth)
      }
    }
  }
  private async grid(window: SkinWindow, node: Node, parent: Place) {
    const left = await this.image(value(node, 'left'))
    const right = await this.image(value(node, 'right'))
    const area = this.place(node, parent, null)
    const { x, y, w, h } = area.frame
    const a = left?.width ?? 0
    const b = right?.width ?? 0
    const middle = await this.image(value(node, 'middle'))
    this.picture(window, middle, { ...area, frame: rect(x + a, y, Math.max(1, w - a - b), h) }, node)
    const side = (r: R, across: Anchor): Place =>
      ({ frame: r, across: area.across === 'both' ? across : area.across, down: area.down })
    this.picture(window, left, side(rect(x, y, Math.max(1, a), h), 'low'), node)
    this.picture(window, right, side(rect(x + w - b, y, Math.max(1, b), h), 'high'), node)
  }
  private box(window: SkinWindow, node: Node, parent: Place) {
    const digits = parseColor(this.color(value(node, 'color'), value(node, 'gammagroup')) ?? '')
    if (digits === null) return
    const area = this.place(node, parent, null)
    const filled = value(node, 'filled') === '1'
    const size = filled ? { w: 4, h: 4 } : integral(area.frame)
    if (!this.spend(size)) return
    const { w, h } = size
    this.picture(window, compose(size, 1, sheet => {
      if (filled) sheet.fill(digits)
      else for (const r of [rect(0, 0, w, 1), rect(0, h - 1, w, 1), rect(0, 0, 1, h), rect(w - 1, 0, 1, h)]) {
        sheet.fill(digits, r)
      }
    }), area, node)
  }

  private async expand(id: string, node: Node, parent: Place, window: SkinWindow, depth: number) {
    const group = this.groups.get(id)
    if (!group) return
    const isShown =
      value(group, 'visible') !== '0' || value(node, 'visible') === '1' ||
      (window === 'player' && this.keepsDrawers && this.carries(group, plays))
    if (!isShown) return
    const frame = this.framed(node, group, ['w', 'h', 'relatw', 'relath', 'x', 'y', 'relatx', 'relaty'])
    const back = await this.image(value(group, 'background') ?? value(node, 'background'))
    const isLoose = !group.values.has('w') && !group.values.has('h')
    const area = this.place(frame, parent, isLoose && back ? back.size : null)
    const outer = this.sent
    const around = this.clip
    this.sent = new Map(outer)
    if ((value(group, 'drawbackground') ?? value(node, 'drawbackground')) === '0') {
      this.clip = back && { image: back, area: area.frame }
    } else {
      this.picture(window, back, area, frame)
    }
    const own = this.scoped.get((value(node, 'instanceid') ?? id).toLowerCase())
    for (const [target, values] of own ?? []) merge(this.sent, target, values)
    const arranged = await this.arrange(group, area, window)
    const base = group.values.has('inherit_group') ? low(group, 'inherit_group') : id
    const inherited = base === id ? undefined : this.groups.get(base)
    if (inherited) await this.walk(inherited.children, area, window, depth + 1)
    await this.walk(arranged, area, window, depth + 1)
    // Winamp's standard frame script puts the content group inside the frame.
    const script = group.children.find(node =>
      node.name === 'script' && low(node, 'file').endsWith('standardframe.maki'))
    const numbers = ((script && value(script, 'param')) ?? '').split(',').filter(text => text)
    if (node.values.has('content') && numbers.length >= 8) {
      const keys = ['x', 'y', 'w', 'h', 'relatx', 'relaty', 'relatw', 'relath']
      const values = new Map(keys.map((key, i) => [key, numbers[i]]))
      await this.expand(low(node, 'content'), { name: 'group', values, children: [] }, area, window, depth + 1)
    }
    this.sent = outer
    this.clip = around
  }
  private framed(node: Node, group: Node, keys: string[]): Node {
    const values = new Map(node.values)
    for (const key of keys) {
      const given = value(group, key)
      if (!values.has(key) && given !== undefined) values.set(key, given)
    }
    return { ...node, values }
  }

  private words(text: string, size: number) {
    this.ruler.font = `${size}px Arial, "Liberation Sans", Arimo, Helvetica, sans-serif`
    return Math.ceil(this.ruler.measureText(text).width) + 6
  }
  // Two of Winamp's own scripts only line things up, so their work can be done here.
  private async arrange(group: Node, area: Place, window: SkinWindow) {
    const list = group.children.map(node => ({ ...node, values: new Map(node.values) }))
    for (const node of list) {
      if (node.name !== 'sendparams' || !node.values.has('group')) continue
      const name = low(node, 'group')
      const scope = this.scoped.get(name) ?? new Map<string, Values>()
      this.scoped.set(name, scope)
      const values = [...node.values].filter(([key]) => key !== 'group' && key !== 'target')
      for (const target of targets(node)) merge(scope, target, values)
    }
    const has = (script: string) => list.some(node => node.name === 'script' && low(node, 'file').endsWith(script))
    if (has('menualign.maki')) {
      let x = 0
      for (const node of list) {
        const item = node.name === 'group' ? this.groups.get(low(node, 'id')) : undefined
        if (!item || !item.values.has('autowidthsource')) continue
        const label = item.children.find(child => low(child, 'id') === low(item, 'autowidthsource'))
        const image = label && (await this.image(value(label, 'image')))
        if (!image) continue
        node.values.set('x', String(x)).set('w', String(image.width))
        x += image.width
      }
    }
    const bar = has('titlebar.maki') ? list.find(node => low(node, 'id') === 'window.titlebar.title') : undefined
    if (bar) {
      const given = this.sent.get('window.titlebar.title')?.get('default') ?? ''
      const title = (!given || given.startsWith(':') ? windowName(window) : given).toUpperCase()
      const width = this.words(title, (number(bar, 'fontsize') ?? 11) * 0.8) + 6
      const start = Math.max(0, Math.round((area.frame.w - width) / 2))
      bar.values.set('x', String(start)).set('w', String(width)).set('align', 'center').set('text', title)
      for (const node of list) {
        if (node.name !== 'group') continue
        const side = low(node, 'instanceid')
        if (side.endsWith('.left')) node.values.set('w', String(start - 4))
        if (side.endsWith('.right')) {
          node.values.set('x', String(start + width + 4)).set('w', String(-(start + width + 4)))
        }
      }
    }
    return list
  }

  private async handle(id: string, node: Node, parent: Place, window: SkinWindow) {
    const group = this.groups.get(id)
    if (!group) return
    const buttons = group.children.filter(child => {
      const id = low(child, 'id')
      return child.name === 'layer' ? id.includes('button') : child.name === 'button' && id.includes('open')
    })
    const frame = this.framed(node, group, ['w', 'h', 'relatw', 'relath'])
    await this.walk(buttons, this.place(frame, parent, null), window, 1)
  }

  private extras(place: Place, node: Node) {
    const options: Options = { anchor: anchorOf(place) }
    const alpha = number(node, 'alpha')
    if (alpha !== null && alpha < 255) options.opacity = Math.max(0, alpha / 255)
    if (value(node, 'activealpha') === '0') options.when = '!active'
    if (value(node, 'inactivealpha') === '0') options.when = 'active'
    return options
  }
  private limits(window: SkinWindow) {
    const options = this.out.windows.get(window)
    return options ? rect(0, 0, options.size[0], options.size[1] + (options.drawer ?? 0)) : rect(0, 0, 0, 0)
  }
  private put(name: string, window: SkinWindow, place: Place, node: Node, options: Options = {}) {
    const r = place.frame.intersection(this.limits(window))
    if (!(r.w >= 1 && r.h >= 1) || this.out.has(name, window)) return false
    if ((this.out.parts.get(window)?.size ?? 0) >= 700) return false
    this.out.place(name, window, r, { ...this.extras(place, node), ...options })
    return true
  }
  private picture(
    window: SkinWindow, image: Picture | null, place: Place, node: Node, options: Options = {}, art: Options = {},
  ) {
    if (!image) return
    const { frame } = place
    const { clip } = this
    const isStill = Object.keys(art).length === 0
    if (clip && low(node, 'sysregion') === 'and' && isStill && this.spend(frame)) {
      const size = integral(frame)
      const source = image
      image = compose(size, 1, sheet => {
        sheet.draw(source, rect(0, 0, size.w, size.h))
        sheet.mode = 'in'
        sheet.draw(clip.image, rect(clip.area.x - frame.x, clip.area.y - frame.y, clip.area.w, clip.area.h))
      }) ?? image
    }
    const r = frame.intersection(this.limits(window))
    if (!(r.w >= 1 && r.h >= 1)) return
    const isCut = r.x !== frame.x || r.y !== frame.y || r.w !== frame.w || r.h !== frame.h
    const isTile = value(node, 'tile') === '1'
    if (isCut && !isTile && isStill) {
      const x = image.width / frame.w
      const y = image.height / frame.h
      image = image.crop(rect((r.x - frame.x) * x, (r.y - frame.y) * y, r.w * x, r.h * y)) ?? image
    }
    this.count++
    const name = `picture.p${this.count}`
    if (!this.put(name, window, place, node, options)) return
    this.pictures.push({ name, image, frame: r, options: { ...(isTile ? { tile: true } : {}), ...art } })
    if (window === 'player' && !this.attached) this.drawerTop = Math.max(this.drawerTop, r.maxY)
    if (options.when !== 'active' && options.when !== '!active') this.covered += r.w * r.h * opacity(image)
  }

  private async animation(window: SkinWindow, node: Node, parent: Place) {
    const sheet = await this.image(value(node, 'image'))
    if (!sheet) return
    const { width, height } = sheet
    const cell = {
      w: number(node, 'framewidth') ?? (flag(node, 'relatw') ? null : number(node, 'w')) ?? width,
      h: number(node, 'frameheight') ?? (flag(node, 'relath') ? null : number(node, 'h')) ?? height,
    }
    const across = cell.w < width
    const length = across ? cell.w : cell.h
    const frames = Math.trunc((across ? width : height) / Math.max(1, length))
    if (frames < 1 || frames > 600) return
    const trimmed = sheet.crop(across ? standard(0, 0, length * frames, height) : standard(0, 0, width, length * frames))
    if (!trimmed) return
    const art: Options = { frames }
    if (across) art.direction = 'across'
    const id = low(node, 'id')
    // Skins swap their level meter and analyzer in one place. Only one can show.
    if (id.includes('vu') && this.out.has('spectrum', window)) return
    if (flag(node, 'autoplay')) {
      art.fps = Math.min(40, Math.max(0.1, 1000 / Math.max(1, number(node, 'speed') ?? 200)))
    } else if (id.includes('vu') || id.includes('beat')) {
      art.follow = 'level'
    } else {
      Object.assign(art, { fps: 0.1, loop: false, while: 'playing' })
    }
    this.picture(window, trimmed, this.place(node, parent, cell), node, {}, frames > 1 ? art : {})
  }

  private action(node: Node) {
    const action = low(node, 'action')
    const target = `${low(node, 'param')} ${low(node, 'action_target')}`
    const simple = actions.get(action)
    if (simple) return simple
    const pick = (list: [string, string][], text: string) => list.find(([word]) => text.includes(word))?.[1]
    if (action === 'toggle') {
      const found = pick(toggles, target)
      if (found) return found
      if (['eq', 'equalizer', 'guid:eq'].includes(target.trim())) return 'drawer'
    }
    return pick(pickers, low(node, 'cfgattrib')) ?? pick(named, low(node, 'id')) ?? null
  }

  private async button(window: SkinWindow, node: Node, parent: Place) {
    const normal = await this.image(value(node, 'image'))
    const area = this.place(node, parent, normal && normal.size)
    const states: [string, Picture | null][] = [
      ['', normal], [':pressed', await this.image(value(node, 'downimage'))],
      [':hover', await this.image(value(node, 'hoverimage'))], [':on', await this.image(value(node, 'activeimage'))],
    ]
    let action = this.action(node)
    if (this.attached) {
      if (action === 'close') action = 'drawer'
      if (action === 'shade' || action === 'minimize') action = null
    }
    if (!action) {
      this.picture(window, normal, area, node)
      return
    }
    this.count++
    const name = `button.${action}${this.count}`
    const on = lit.get(action)
    if (!this.put(name, window, area, node, on ? { action, on } : { action })) return
    for (const [state, image] of states) this.out.add(name + state, image)
  }

  private async slider(window: SkinWindow, node: Node, parent: Place) {
    const param = low(node, 'param')
    const name = new Map([
      ['seek', 'seek'], ['volume', 'volume'], ['pan', 'balance'], ['eq_preamp', 'band.0'],
      ['eq_band', `band.${/^[+-]?\d{1,9}$/.test(param) ? Number(param) : 0}`],
    ]).get(low(node, 'action'))
    if (!name) return
    const thumb = await this.image(value(node, 'thumb'))
    const vertical = low(node, 'orientation').startsWith('v')
    const area = this.place(node, parent, thumb && thumb.size)
    const family = name.startsWith('band') ? 'band' : name
    const options: Options = {}
    const visible = area.frame.intersection(this.limits(window))
    if (thumb && thumb.width >= 2 && thumb.height >= 2 && (thumb.width <= visible.w || vertical)) {
      options.thumb = [thumb.width, thumb.height]
    }
    if (vertical && family !== 'band') options.vertical = true
    if (!this.put(name, window, area, node, options)) return
    this.out.add('thumb.' + family, thumb)
    this.out.add(`thumb.${family}:pressed`, await this.image(value(node, 'downthumb')))
    this.out.add('groove.' + family, await this.image(value(node, 'barmiddle')))
    for (const part of ['thumb.', 'groove.']) {
      if (!this.out.art.has(part + family)) this.out.art.set(part + family, 'none')
    }
  }

  private async font(name: string | undefined) {
    const id = name?.toLowerCase() ?? ''
    const node = this.letters.get(id)
    if (name === undefined || !node) return null
    const known = this.madeFonts.get(id)
    if (known) return known
    const made = `f${this.madeFonts.size}`
    const file = value(node, 'file')
    if (node.name === 'truetypefont') {
      const found = file === undefined ? null : this.find(file, this.root)
      const type = found?.split('.').pop()
      if (!found || (type !== 'ttf' && type !== 'otf')) return null
      const data = await this.source.read(this.files.get(found)!, fileLimit).catch(() => null)
      if (!data) return null
      const target = `images/${made}.${type}`
      this.out.files.set(target, new Blob([data], { type: 'font/' + type }))
      this.out.fonts.set(made, { file: target, scale: 0.8 })
    } else {
      const sheet = await this.image(file)
      const width = number(node, 'charwidth') ?? 0
      const height = number(node, 'charheight') ?? 0
      if (!sheet || width < 3 || width > 1000 || height < 3 || height > 1000) return null
      if ((sheet.width * sheet.height) / (width * height) >= 4096) return null
      this.out.fonts.set(made, {
        image: this.out.write(sheet), cell: [width, height], height,
        spacing: Math.max(-1000, Math.min(1000, number(node, 'hspacing') ?? 0)), characters,
      })
    }
    this.madeFonts.set(id, made)
    return made
  }

  private async text(window: SkinWindow, node: Node, parent: Place) {
    const display = node.name === 'songticker' ? 'songname' : low(node, 'display')
    const id = low(node, 'id')
    const height = number(node, 'fontsize') ?? 11
    const written = value(node, 'text') ?? value(node, 'default')
    const area = this.place(node, parent, {
      w: written ? this.words(written, height) : Math.max(40, parent.frame.w / 3), h: height + 2,
    })
    const options: Options = {}
    const made = await this.font(value(node, 'font'))
    if (made) options.font = made
    const color = this.color(value(node, 'color'), value(node, 'gammagroup'))
    if (color) options.color = color
    const align = low(node, 'align')
    options.align = align === 'center' || align === 'right' ? align : display === 'pe_info' ? 'center' : 'left'
    options.size = Math.min(200, Math.max(3, made ? height : height * 0.8))
    if (display === 'time' && this.put('clock', window, area, node, options)) return
    if (display === 'songname' || display === 'songinfo_localise') {
      if (this.put('title', window, area, node, options)) return
    }
    let line = templates.get(display)
    if (line === undefined && id.includes('bitrate')) line = '{kbps}'
    if (line === undefined && (id.includes('frequency') || id.includes('samplerate'))) line = '{khz}'
    if (line === undefined && written !== undefined && !written.startsWith(':') && !written.startsWith('(_')) {
      line = written
    }
    if (line === undefined && id === 'window.titlebar.title') line = windowName(window)
    if (!line) return
    this.count++
    this.put(`text.t${this.count}`, window, area, node, { ...options, text: line })
  }

  private holder(window: SkinWindow, area: Place) {
    const empty: Node = { name: '', values: new Map(), children: [] }
    const put = (name: string, frame: R, across: Anchor, down: Anchor) =>
      this.put(name, window, { frame, across, down }, empty, { layer: 95 })
    const { x, y, w, h } = area.frame
    if (window === 'playlist') put('list', area.frame, area.across, area.down)
    if (window === 'video') put('screen', area.frame, area.across, area.down)
    if (window !== 'library' || w <= 260 || h <= 90) return
    const side = 150
    put('search', rect(x + side + 3, y + 1, w - side - 4, 19), 'both', 'low')
    put('sidebar', rect(x, y, side, h - 22), 'low', 'both')
    put('list', rect(x + side + 3, y + 22, w - side - 3, h - 44), 'both', 'both')
    let left = x + 2
    for (const [name, width] of [
      ['libraryMenu', 68], ['play', 50], ['enqueue', 72], ['bookmark', 80], ['remove', 68], ['filter', 66],
    ] as const) {
      if (left + width >= x + w) continue
      put('cap.' + name, rect(left, y + h - 20, width, 18), 'low', 'high')
      left += width + 3
    }
  }
}

// A negative width or height counts from the other side.
const standard = (x: number, y: number, w: number, h: number) =>
  new R(Math.min(x, x + w), Math.min(y, y + h), Math.abs(w), Math.abs(h))
