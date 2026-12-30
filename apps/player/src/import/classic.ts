import { rect, type R, type Size } from '../geometry'
import { average, Builder, characters, color, hex, type Options, type SkinWindow, type Source } from './builder'
import { handleOutline, smooth } from './outline'
import {
  compose, decode, Fault, fileLimit, pixelLimit, Pixels, type Loop, type Picture, type Sheet,
} from './picture'

const clockDigits = [48, 60, 78, 90]
const isSame = (a: Float32Array, i: number, b: Float32Array, j: number) =>
  [0, 1, 2, 3].every(c => Math.abs(a[i * 4 + c] - b[j * 4 + c]) < 0.08)
const lines = (text: string) => text.split(/[\r\n\v\f\u0085\u2028\u2029]+/).filter(line => line)
const digits = (text: string) => (text.match(/\d+/g) ?? []).map(Number)

type Edge = [id: string, image: Picture | null, frame: R, anchor: string, tile: boolean]

export class Classic {
  private sheets = new Map<string, Picture>()
  private regions = new Map<string, Loop[]>()
  private outlines = new Map<string, Loop[]>()
  private constructor(
    private readonly texts: Map<string, string>,
    private readonly out: Builder,
  ) {}

  static async read(source: Source, isLarge: boolean, progress: (share: number) => void) {
    const files = new Map<string, Uint8Array<ArrayBuffer>>()
    let remaining = 128 << 20
    for (const name of source.names) {
      const file = name.split('/').pop()!.toLowerCase()
      // Winamp unpacks everything into one folder, so the last of several files with one name wins.
      if (!/.\.(bmp|png|webp|txt)$/.test(file) || name.startsWith('__MACOSX')) continue
      const data = await source.read(name, Math.min(remaining, fileLimit))
      remaining -= data.length
      files.set(file, data)
    }
    const sheets = new Map<string, Picture>()
    const texts = new Map<string, string>()
    let pixels = pixelLimit
    for (const [file, data] of files) {
      if (file.endsWith('.txt')) {
        texts.set(file, new TextDecoder().decode(data))
        continue
      }
      const sheet = await decode(data)
      if (!sheet) continue
      pixels -= sheet.width * sheet.height
      if (pixels < 0) throw new Fault('The pictures in this skin are too large')
      sheets.set(file.slice(0, file.lastIndexOf('.')), sheet)
    }
    const main = sheets.get('main')
    if (!main) throw new Fault('This is not a classic Winamp skin')
    const density = isLarge ? Math.floor(main.width / 275) : 1
    if (isLarge && (density < 2 || density > 8 || main.width !== 275 * density || main.height !== 116 * density)) {
      throw new Fault('This is not a MacAmp HD skin')
    }
    const classic = new Classic(texts, new Builder(1.5, density, progress))
    classic.sheets = sheets
    classic.readRegions()
    if (density === 1) classic.clearClock()
    return classic
  }

  convert(name: string) {
    this.readColors()
    this.readFonts()
    this.main()
    this.shade()
    this.playlist()
    this.frames()
    this.labels()
    return this.out.finish(name, '')
  }

  private readRegions() {
    let section = ''
    const counts = new Map<string, number[]>()
    const points = new Map<string, number[]>()
    for (const raw of lines(this.texts.get('region.txt') ?? '')) {
      const line = raw.trim()
      if (line.startsWith(';')) continue
      const equals = line.indexOf('=')
      if (line.startsWith('[')) {
        section = line.replace(/^[[\] ]+|[[\] ]+$/g, '').toLowerCase()
      } else if (equals >= 0) {
        const key = line.slice(0, equals).trim().toLowerCase()
        const numbers = line.slice(equals + 1).split(/[^-.\d]+/)
        if (key === 'numpoints' && !counts.has(section)) {
          counts.set(section, numbers.filter(number => /^-?\d+$/.test(number)).map(Number))
        }
        if (key === 'pointlist' && !points.has(section)) {
          points.set(section, numbers.filter(number => /^-?(\d+\.?\d*|\.\d+)$/.test(number)).map(Number))
        }
      }
    }
    for (const section of ['normal', 'windowshade', 'equalizer', 'equalizerws']) {
      const list = points.get(section)
      if (!list || list.length > 20_000 || list.some(value => Math.abs(value) > 10_000)) continue
      const path: Loop[] = []
      let at = 0
      for (const count of counts.get(section) ?? []) {
        if (count <= 2 || count >= 10_000 || at + count * 2 > list.length) continue
        path.push(list.slice(at, at + count * 2))
        at += count * 2
      }
      if (path.length === 0) continue
      this.regions.set(section, path)
      this.outlines.set(section, smooth(path))
    }
  }
  private sprite(
    sheet: string, x: number, y: number, w: number, h: number, inWindow = false, region = 'normal',
  ): Picture | null {
    const part = this.crop(sheet, rect(x, y, w, h))
    if (!part) return null
    const { density } = this.out
    const mask = inWindow ? this.regions.get(region) : undefined
    if (!mask && part.width === Math.floor(w) * density && part.height === Math.floor(h) * density) return part
    const outline = mask && this.outlines.get(region)
    const image = this.compose({ w, h }, sheet => {
      const shape = density > 1 ? outline : mask
      if (shape) sheet.clip(shape, density > 1)
      sheet.draw(part, rect(0, 0, part.width / density, part.height / density))
    })
    if (image && outline && density === 1) this.out.shape(image, outline)
    return image
  }
  private compose(size: Size, body: (sheet: Sheet) => void) {
    return compose(size, this.out.density, body)
  }
  private crop(sheet: string, { x, y, w, h }: R) {
    const { density } = this.out
    return this.sheets.get(sheet)?.crop(rect(x * density, y * density, w * density, h * density)) ?? null
  }
  private extent(image: Picture): Size {
    return { w: Math.floor(image.width / this.out.density), h: Math.floor(image.height / this.out.density) }
  }
  private column(count: number, w: number, h: number, cell: (i: number) => Picture | null) {
    if (!cell(0)) return null
    return this.compose({ w, h: h * count }, sheet => {
      for (let i = 0; i < count; i++) {
        const image = cell(i)
        if (image) sheet.draw(image, rect(0, i * h, w, h))
      }
    })
  }

  private picture(id: string, window: SkinWindow, image: Picture | null, r: R, options: Options = {}, tile = false) {
    if (!image) return
    this.out.add('picture.' + id, image, tile ? { tile: true } : {})
    this.out.place('picture.' + id, window, r, options)
  }
  private handle(name: string, image: Picture | null) {
    const outline = image && this.out.density === 1 ? handleOutline(Pixels.of(image)) : null
    if (image && outline) this.out.shape(image, outline)
    this.out.add('thumb.' + name, image)
  }
  private button(
    id: string, window: SkinWindow, action: string, r: R, images: (Picture | null)[] = [], options: Options = {},
  ) {
    const name = 'button.' + id
    images.forEach((image, i) => this.out.add(name + ['', ':pressed', ':on'][i], image))
    this.out.place(name, window, r, { action, ...options })
  }

  private readColors() {
    const { colors } = this.out
    colors.case = average(this.sheets.get('main')!)
    const entries = new Map<string, string>()
    for (const line of lines(this.texts.get('pledit.txt') ?? '')) {
      const equals = line.indexOf('=')
      if (equals < 1) continue
      const digits = line.slice(equals + 1).replace(/[^0-9a-f]/gi, '')
      if (digits.length >= 6) entries.set(line.slice(0, equals).trim().toLowerCase(), '#' + digits.slice(0, 6))
    }
    const back = entries.get('normalbg') ?? '#000000'
    const text = entries.get('normal') ?? '#00FF00'
    Object.assign(colors, {
      list: back, listText: text, listPlayingText: entries.get('current') ?? '#FFFFFF',
      selection: entries.get('selectedbg') ?? '#0000C6', selectionText: text, display: back, displayText: text,
      lamp: text,
    })
    const bars = lines(this.texts.get('viscolor.txt') ?? '')
      .map(line => digits(line.split('/')[0])).filter(numbers => numbers.length >= 3)
    if (bars.length >= 18) colors.spectrum = bars.slice(2, 18).map(hex)
  }

  private get digitSheet() {
    return this.sheets.has('nums_ex') ? 'nums_ex' : 'numbers'
  }
  // Some skins have 00:00 painted under the clock, which shows around the digits above it.
  private clearClock() {
    const zero = this.sprite(this.digitSheet, 0, 0, 9, 13)
    const blank = this.sprite(this.digitSheet, 90, 0, 9, 13)
    if (!zero || !blank) return
    const ink = Pixels.of(zero).values
    const empty = Pixels.of(blank).values
    const all = Array.from({ length: 9 * 13 }, (_, i) => i)
    if (all.every(i => isSame(ink, i, empty, i))) return
    for (const x of clockDigits) {
      const main = this.sheets.get('main')!
      const under = this.sprite('main', x, 26, 9, 13)
      if (!under) return
      const below = Pixels.of(under).values
      if (all.filter(i => isSame(ink, i, below, i)).length * 10 < all.length * 9) continue
      const cleared = compose(main.size, 1, sheet => {
        sheet.draw(main, rect(0, 0, main.width, main.height))
        sheet.draw(blank, rect(x, 26, 9, 13))
      })
      if (cleared) this.sheets.set('main', cleared)
    }
  }
  private hideDisplay(image: Picture) {
    const main = this.sheets.get('main')!
    if (main.width < 99 || main.height < 39) return
    const above = Pixels.of(image).values
    const below = Pixels.of(main).values
    const { width, height } = image
    const isPlain = Array.from({ length: width * height }, (_, i) =>
      clockDigits.every(x =>
        isSame(above, i, below, (26 + Math.floor(i / width)) * main.width + x + ((i % width) % 9))))
    this.out.hide(image, isPlain.map((_, i) => {
      const x = i % width
      const y = Math.floor(i / width)
      const cell = Math.floor(x / 9) * 9
      for (let row = Math.max(0, y - 1); row <= Math.min(height - 1, y + 1); row++) {
        for (let column = Math.max(cell, x - 1); column <= Math.min(cell + 8, x + 1); column++) {
          if (!isPlain[row * width + column]) return false
        }
      }
      return true
    }))
  }

  private readFonts() {
    const { out } = this
    const image = this.sprite('text', 0, 0, 155, 18)
    if (image) {
      const font = { image: out.write(image), cell: [5, 6], height: 6 * out.scale, characters }
      out.fonts.set('pixel', font)
      out.fonts.set('title', { ...font })
    }
    const sheet = this.digitSheet
    if (!this.sheets.has(sheet)) return
    const numbers = this.compose({ w: 108, h: 13 }, target => {
      const digits = this.sprite(sheet, 0, 0, 99, 13)
      if (digits) target.draw(digits, rect(0, 0, 99, 13))
      const isLong = sheet === 'nums_ex'
      const minus = isLong ? this.sprite(sheet, 99, 0, 9, 13) : this.sprite(sheet, 20, 6, 5, 1)
      if (minus) target.draw(minus, isLong ? rect(99, 0, 9, 13) : rect(101, 6, 5, 1))
    })!
    if (out.density === 1) this.hideDisplay(numbers)
    out.fonts.set('digits', {
      image: out.write(numbers), cell: [9, 13], spacing: 3, widths: { ':': 3 }, height: 13 * out.scale,
      characters: ['0123456789 -'],
    })
  }
  private get pixel(): Options {
    return this.out.fonts.has('pixel') ? { font: 'pixel' } : {}
  }

  private main() {
    const { out } = this
    const window = 'player'
    const size = rect(0, 0, 275, 116)
    const title = rect(0, 0, 275, 14)
    out.open(window, size, this.sheets.has('eqmain') ? { drawer: 116 } : {})
    this.picture('main', window, this.sprite('main', 0, 0, 275, 116, true), size)
    this.picture('title', window, this.sprite('titlebar', 27, 0, 275, 14, true), title, { when: 'active' })
    this.picture('titleOff', window, this.sprite('titlebar', 27, 15, 275, 14, true), title, { when: '!active' })
    this.picture('side', window, this.sprite('titlebar', 304, 0, 8, 43), rect(10, 22, 8, 43))
    for (const [id, x, sx, sy] of [['menu', 6, 0, 0], ['minimize', 244, 9, 0], ['shade', 254, 0, 18],
      ['close', 264, 18, 0]] as const) {
      const down = id === 'shade' ? this.sprite('titlebar', 9, 18, 9, 9) : this.sprite('titlebar', sx, 9, 9, 9)
      this.button(id, window, id, rect(x, 3, 9, 9), [this.sprite('titlebar', sx, sy, 9, 9), down])
    }
    for (const [action, i] of [['menu', 0], ['onTop', 1], ['info', 2], ['visualization', 4]] as const) {
      this.button('side' + action, window, action, rect(10, 24 + i * 8, 8, 8))
    }
    for (const [id, x, w] of [['previous', 0, 23], ['play', 23, 23], ['pause', 46, 23], ['stop', 69, 23],
      ['next', 92, 22]] as const) {
      this.button(id, window, id, rect(16 + x, 88, w, 18),
        [this.sprite('cbuttons', x, 0, w, 18), this.sprite('cbuttons', x, 18, w, 18)])
    }
    this.button('open', window, 'open', rect(136, 89, 22, 16),
      [this.sprite('cbuttons', 114, 0, 22, 16), this.sprite('cbuttons', 114, 16, 22, 16)])
    for (const [id, r, x] of [['shuffle', rect(164, 89, 47, 15), 28], ['repeat', rect(210, 89, 28, 15), 0]] as const) {
      this.button(id, window, id, r, [0, 15, 30].map(y => this.sprite('shufrep', x, y, r.w, r.h)), { on: id })
    }
    for (const [id, action, x, sx] of [['eq', 'drawer', 219, 0], ['playlist', 'playlist', 242, 23]] as const) {
      this.button(id, window, action, rect(x, 58, 23, 12), [
        this.sprite('shufrep', sx, 61, 23, 12), this.sprite('shufrep', sx + 46, 61, 23, 12),
        this.sprite('shufrep', sx, 73, 23, 12),
      ], { on: action })
    }
    this.button('about', window, 'about', rect(253, 91, 13, 15))
    for (const [id, frames, x, w, sx, follow] of [
      ['volume', 'volume', 107, 68, 0, 'volume'],
      ['balance', this.sheets.has('balance') ? 'balance' : 'volume', 177, 38, 9, 'offcenter'],
    ] as const) {
      if (!this.sheets.has(frames)) continue
      out.add('groove.' + id, this.column(28, w, 13, i => this.sprite(frames, sx, i * 15, w, 13)),
        { frames: 28, follow })
      this.handle(id, this.sprite(frames, 15, 422, 14, 11))
      this.handle(id + ':pressed', this.sprite(frames, 0, 422, 14, 11))
      if (!out.art.has('thumb.' + id)) out.art.set('thumb.' + id, 'none')
      out.place(id, window, rect(x, 57, w, 13), { thumb: [14, 11], track: 13 })
    }
    out.add('groove.seek', this.sprite('posbar', 0, 0, 248, 10))
    this.handle('seek', this.sprite('posbar', 248, 0, 29, 10))
    this.handle('seek:pressed', this.sprite('posbar', 278, 0, 29, 10))
    out.place('seek', window, rect(16, 72, 248, 10), { thumb: [29, 10], track: 10 })
    for (const [id, x, sx, w] of [['mono', 212, 29, 27], ['stereo', 239, 0, 29]] as const) {
      const r = rect(x, 41, w, 12)
      this.picture(id, window, this.sprite('monoster', sx, 0, w, 12), r, { when: id })
      this.picture(id + 'Off', window, this.sprite('monoster', sx, 12, w, 12), r, { when: '!' + id })
    }
    for (const [i, state] of ['playing', 'paused', 'stopped'].entries()) {
      this.picture(state, window, this.sprite('playpaus', i * 9, 0, 9, 9), rect(26, 28, 9, 9), { when: state })
    }
    out.place('clock', window, rect(36, 26, 63, 13), out.fonts.has('digits') ? { font: 'digits', align: 'right' } : {})
    out.place('title', window, rect(111, 25, 154, 10), { ...this.pixel, align: 'left' })
    out.place('text.kbps', window, rect(111, 43, 15, 6), { ...this.pixel, text: '{kbps}', align: 'right' })
    out.place('text.khz', window, rect(156, 43, 10, 6), { ...this.pixel, text: '{khz}', align: 'right' })
    out.place('spectrum', window, rect(24, 43, 76, 16))
    if (this.sheets.has('eqmain')) this.equalizer()
  }

  private equalizer() {
    const { out } = this
    const window = 'player'
    const y = 116
    const cut = (x: number, top: number, w: number, h: number) => this.sprite('eqmain', x, top, w, h)
    this.picture('eq', window, this.sprite('eqmain', 0, 0, 275, 116, true, 'equalizer'), rect(0, y, 275, 116))
    for (const [id, top, when] of [['eqTitle', 134, 'active'], ['eqTitleOff', 149, '!active']] as const) {
      this.picture(id, window, this.sprite('eqmain', 0, top, 275, 14, true, 'equalizer'), rect(0, y, 275, 14), { when })
    }
    this.button('eqClose', window, 'drawer', rect(264, y + 3, 9, 9), [cut(0, 116, 9, 9), cut(0, 125, 9, 9)])
    this.button('eqOn', window, 'eq', rect(14, y + 18, 26, 12),
      [cut(10, 119, 26, 12), cut(128, 119, 26, 12), cut(69, 119, 26, 12)], { on: 'eq' })
    this.button('eqAuto', window, 'autoEQ', rect(40, y + 18, 32, 12),
      [cut(36, 119, 32, 12), cut(154, 119, 32, 12), cut(95, 119, 32, 12)], { on: 'autoEQ' })
    this.button('eqPresets', window, 'presets', rect(217, y + 18, 44, 12), [cut(224, 164, 44, 12), cut(224, 176, 44, 12)])
    out.add('groove.band',
      this.column(28, 14, 63, i => cut(13 + (i % 14) * 15, 164 + Math.floor(i / 14) * 65, 14, 63)),
      { frames: 28, follow: 'band' })
    // Winamp draws these one pixel in from the left of the slider. The clear column keeps them there.
    const grip = (top: number) => {
      const image = cut(0, top, 11, 11)
      return image && this.compose({ w: 12, h: 11 }, sheet => sheet.draw(image, rect(0, 0, 11, 11)))
    }
    this.handle('band', grip(164))
    this.handle('band:pressed', grip(176))
    for (let i = 0; i <= 10; i++) {
      out.place(`band.${i}`, window, rect(i === 0 ? 21 : 60 + i * 18, y + 38, 14, 63), { thumb: [12, 11], track: 14 })
    }
    const graph = cut(0, 294, 113, 19)
    if (!graph) return
    this.picture('eqGraph', window, graph, rect(86, y + 17, 113, 19))
    const line = cut(115, 303, 1, 1)
    out.place('curve', window, rect(86, y + 17, 113, 19), { color: line ? average(line) : '#FFFFFF' })
  }

  // Where Winamp's own skin has its lettering. Most skins keep it there.
  private labels() {
    const { out } = this
    for (const [id, words, x, y, w, h] of [
      ['previous', 'PREV,BACK,PREVIOUS,REW,RWD', 3, 5, 15, 11], ['play', 'PLAY,START', 3, 5, 15, 11],
      ['pause', 'PAUSE,HOLD,WAIT,PAUS', 3, 5, 15, 11], ['stop', 'STOP', 3, 5, 15, 11],
      ['next', 'NEXT,FWD,SKIP,FF', 3, 5, 14, 11], ['open', 'OPEN,EJECT,LOAD,NEW,FILE', 3, 4, 15, 10],
      ['repeat', 'REPEAT,REP,LOOP,RPT', 6, 4, 17, 10], ['shuffle', 'SHUFFLE,SHUF,RANDOM,RAND', 12, 4, 17, 10],
      ['eq', 'EQ', 6, 0, 13, 6], ['playlist', 'PL', 6, 0, 13, 6], ['eqOn', 'ON,PWR,POWER,EQ', 10, 2, 15, 8],
      ['eqAuto', 'AUTO', 17, 2, 15, 8], ['eqPresets', 'PRESET,PRESETS', 11, 2, 23, 8],
    ] as const) out.label(words, ['', ':pressed', ':on'].map(state => `button.${id}${state}`), rect(x, y, w, h))
    out.label('KBPS,RATE,BITRATE,KB/S,kbps', ['picture.main'], rect(128, 41, 20, 11))
    out.label('KHZ,FREQUENCY,FREQ,kHz', ['picture.main'], rect(168, 41, 36, 11))
    out.label('NASA', ['picture.main'], rect(243, 94, 19, 9))
    out.label('PREAMP,PRE-AMP,PRE AMP', ['picture.eq'], rect(15, 103, 28, 6))
    for (const [y, words] of [[45, '20,+20,12,+12'], [70, '0'], [96, '20,-20,12,-12']] as const) {
      out.label(words, ['picture.eq'], rect(51, y, 12, y === 96 ? 5 : 6))
    }
    for (const [i, name] of ['60,70', '170,180', '310,320', '600,610'].entries()) {
      out.label(name, ['picture.eq'], rect(83 + i * 18, 103, 19, 6))
    }
    for (const [i, name] of ['1', '3', '6', '12', '14', '16'].entries()) {
      out.label(`${name}K,${name}k,${name} k,${name} K`, ['picture.eq'], rect(155 + i * 18, 103, 19, 6), { row: 'bands' })
    }
    for (const [i, words] of ['ADD', 'REM,SUB,DEL', 'SEL', 'MISC,OPT,OPTS'].entries()) {
      out.label(words, ['picture.playlistBottomLeft'], rect([16, 45, 74, 102][i], 12, 15, 10))
    }
    out.label('LIST,LST,LOAD', ['picture.playlistBottomRight'], rect(110, 13, 14, 9))
    for (const [i, icon] of ['⏮', '▶', '⏸', '⏹', '⏭', '⏏,▲'].entries()) {
      out.label(icon, ['picture.playlistBottomRight'], rect(6 + i * 9, 27, 9, 4), { isIcon: true })
    }
    for (const [id, x, w] of [['title', 60, 155], ['eqTitle', 60, 155], ['playlistName', 0, 100]] as const) {
      out.label(
        'WINAMP,EQUALIZER,WINAMP EQUALIZER,WINAMP PLAYLIST,PLAYLIST,PLAYLIST EDITOR',
        ['picture.' + id, `picture.${id}Off`], rect(x, 0, w, 14), { isTitle: true },
      )
    }
  }

  private shade() {
    const { out } = this
    const window = 'windowshade'
    const on = this.sprite('titlebar', 27, 29, 275, 14, true, window)
    if (!on) return
    const bar = rect(0, 0, 275, 14)
    out.open(window, bar)
    this.picture('shadeOn', window, on, bar, { when: 'active' })
    this.picture('shadeOff', window, this.sprite('titlebar', 27, 42, 275, 14, true, window), bar, { when: '!active' })
    this.button('menu', window, 'menu', rect(6, 3, 9, 9))
    this.button('minimize', window, 'minimize', rect(244, 3, 9, 9))
    this.button('unshade', window, 'shade', rect(254, 3, 9, 9),
      [this.sprite('titlebar', 0, 27, 9, 9), this.sprite('titlebar', 9, 27, 9, 9)])
    this.button('close', window, 'close', rect(264, 3, 9, 9))
    for (const [action, x, w] of [['previous', 169, 8], ['play', 177, 10], ['pause', 187, 10], ['stop', 197, 9],
      ['next', 206, 9], ['open', 216, 9]] as const) this.button('small' + action, window, action, rect(x, 4, w, 7))
    out.place('spectrum', window, rect(79, 5, 38, 5))
    out.place('text.time', window, rect(127, 4, 30, 6), { ...this.pixel, text: '{elapsed}', align: 'right' })
    out.place('seek', window, rect(226, 4, 17, 7), { thumb: [3, 7], track: 7 })
  }

  private edges(window: SkinWindow, pieces: Edge[]) {
    for (const [id, image, r, place, tile] of pieces) {
      const [anchor, when] = place.split('|')
      this.picture(window + id, window, image, r, when ? { anchor, when } : { anchor }, tile)
    }
  }

  private playlist() {
    const { out } = this
    if (!this.sheets.has('pledit')) return
    const window = 'playlist'
    const [w, h] = [275, 232]
    out.open(window, { w, h }, { resize: 'both', min: [275, 116] })
    const cut = (x: number, y: number, width: number, height: number) => this.sprite('pledit', x, y, width, height)
    const pieces: Edge[] = []
    for (const [suffix, y, when] of [['', 0, 'active'], ['Off', 21, '!active']] as const) {
      pieces.push(
        ['Top' + suffix, cut(127, y, 25, 20), rect(25, 0, w - 50, 20), 'left right top|' + when, true],
        ['Name' + suffix, cut(26, y, 100, 20), rect((w - 100) / 2, 0, 100, 20), 'center top|' + when, false],
        ['TopLeft' + suffix, cut(0, y, 25, 20), rect(0, 0, 25, 20), 'left top|' + when, false],
        ['TopRight' + suffix, cut(153, y, 25, 20), rect(w - 25, 0, 25, 20), 'right top|' + when, false],
      )
    }
    pieces.push(
      ['Left', cut(0, 42, 12, 29), rect(0, 20, 12, h - 58), 'left top bottom', true],
      ['Right', cut(31, 42, 20, 29), rect(w - 20, 20, 20, h - 58), 'right top bottom', true],
      ['Bottom', cut(179, 0, 25, 38), rect(125, h - 38, w - 250, 38), 'left right bottom', true],
      ['BottomLeft', cut(0, 72, 125, 38), rect(0, h - 38, 125, 38), 'left bottom', false],
      ['BottomRight', cut(126, 72, 150, 38), rect(w - 150, h - 38, 150, 38), 'right bottom', false],
    )
    this.edges(window, pieces)
    out.art.set('scrollTrack', 'none')
    for (const [state, x] of [['', 52], [':pressed', 61]] as const) {
      const image = this.compose({ w: 13, h: 18 }, sheet => {
        const thumb = cut(x, 53, 8, 18)
        if (thumb) sheet.draw(thumb, rect(5, 0, 8, 18))
      })!
      out.add('scrollKey.thumb' + state, image, { whole: true })
      if (!this.sheets.has('genex')) out.add('scrollKey.thumbAcross' + state, lying(image), { whole: true })
    }
    out.place('list', window, rect(12, 20, w - 19, h - 58),
      { anchor: 'left right top bottom', row: 13 / out.scale + 1, scrollbar: 13, arrows: false })
    for (const [action, x, anchor] of [
      ['playlistAdd', 14, 'left bottom'], ['playlistRemove', 43, 'left bottom'], ['playlistSelect', 72, 'left bottom'],
      ['playlistMisc', 101, 'left bottom'], ['playlistManage', w - 44, 'right bottom'],
    ] as const) this.button(action, window, action, rect(x, h - 30, 22, 18), [], { anchor })
    for (const [i, action] of ['previous', 'play', 'pause', 'stop', 'next', 'open'].entries()) {
      this.button('small' + action, window, action, rect(w - 147 + i * 10, h - 16, 10, 10), [],
        { anchor: 'right bottom' })
    }
    out.place('text.total', window, rect(w - 143, h - 28, 90, 6),
      { ...this.pixel, text: '{selected}/{total}', anchor: 'right bottom' })
    out.place('text.time', window, rect(w - 84, h - 15, 30, 6),
      { ...this.pixel, text: '{elapsed}', anchor: 'right bottom', align: 'right' })
    this.button('plClose', window, 'close', rect(w - 11, 3, 9, 9), [null, cut(52, 42, 9, 9)], { anchor: 'right top' })
    out.place('resize', window, rect(w - 20, h - 20, 20, 20), { anchor: 'right bottom' })
  }

  // The alphabet for window titles has letters of different widths with a line between them.
  private heading(title: string, y: number) {
    const sheet = this.sheets.get('gen')
    if (!sheet || this.extent(sheet).h < y + 7) return null
    const { density } = this.out
    const line = this.crop('gen', rect(0, y, this.extent(sheet).w, 1))
    if (!line) return null
    const row = Array.from({ length: this.extent(line).w }, (_, x) => pixel(line, x * density))
    if (row.length <= 1) return null
    const cells: { x: number; w: number }[] = []
    let start = 1
    for (let x = 1; x < row.length; x++) {
      if (row[x] !== row[0]) continue
      if (x > start) cells.push({ x: start, w: x - start })
      start = x + 1
    }
    if (cells.length < 26) return null
    const letters = [...title.toUpperCase()].map(letter =>
      /[A-Z]/.test(letter) ? cells[letter.charCodeAt(0) - 65] : null)
    const last = this.crop('gen', rect(cells[0].x, y + 6, 1, 1))
    const h = last && pixel(last, 0) === row[0] ? 6 : 7
    return this.compose({ w: letters.reduce((sum, cell) => sum + (cell?.w ?? 5), 0), h }, target => {
      let x = 0
      for (const cell of letters) {
        const image = cell && this.crop('gen', rect(cell.x, y, cell.w, h))
        if (image) target.draw(image, rect(x, 0, cell.w, h))
        x += cell?.w ?? 5
      }
    })
  }

  // The library and video windows share one frame in every classic skin that draws them.
  private frames() {
    const { out } = this
    if (!this.sheets.has('gen')) return
    for (const [i, name] of ['up', 'down', 'left', 'right'].entries()) {
      const x = (i % 2) * 14
      const y = i < 2 ? 31 : 45
      out.add('scrollKey.' + name, this.sprite('genex', x, y, 14, 14))
      out.add(`scrollKey.${name}:pressed`, this.sprite('genex', x + 28, y, 14, 14))
    }
    out.add('scrollKey.thumbAcross', this.sprite('genex', 84, 31, 28, 14), { slice: [2, 4, 2, 4] })
    out.add('scrollKey.thumbAcross:pressed', this.sprite('genex', 84, 45, 28, 14), { slice: [2, 4, 2, 4] })
    for (const [window, w, h, title] of [['library', 470, 230, 'Media Library'], ['video', 290, 220, 'Video']] as const) {
      out.open(window, { w, h }, { resize: 'both', min: [275, 145] })
      const cut = (x: number, y: number, width: number, height: number) => this.sprite('gen', x, y, width, height)
      const sample = this.crop('genex', rect(52, 0, 1, 1))
      const face = sample ? average(sample) : (out.colors.case as string)
      const fill = this.compose({ w: 4, h: 4 }, sheet => sheet.fill(color(face) ?? 0))
      // Some skins leave the last row of this piece empty.
      const [low, edge] = [cut(127, 85, 1, 1), cut(126, 72, 1, 1)]
      const isShort = low && edge ? pixel(low, 0) === pixel(edge, 0) : low === edge
      const bottom = this.compose({ w: 25, h: 14 }, sheet => {
        const piece = cut(127, 72, 25, isShort ? 13 : 14)
        if (!piece) return
        sheet.draw(piece, rect(0, 0, 25, 14))
        sheet.draw(piece, rect(0, 0, this.extent(piece).w, this.extent(piece).h))
      })
      const pieces: Edge[] = [['Fill', fill, rect(8, 18, w - 14, h - 28), 'left right top bottom', false]]
      const names = [this.heading(title, 88), this.heading(title, 96)]
      const half = (names[0] ? this.extent(names[0]).w : 100) > 60 ? 50 : 25
      for (const [suffix, y, when] of [['', 0, 'active'], ['Off', 21, '!active']] as const) {
        const place = 'center top|' + when
        pieces.push(
          ['Top' + suffix, cut(104, y, 25, 20), rect(25, 0, w - 50, 20), 'left right top|' + when, true],
          ['Name' + suffix, cut(52, y, 25, 20), rect(w / 2 - half, 0, half * 2, 20), place, true],
          ['NameLeft' + suffix, cut(26, y, 25, 20), rect(w / 2 - half - 25, 0, 25, 20), place, false],
          ['NameRight' + suffix, cut(78, y, 25, 20), rect(w / 2 + half, 0, 25, 20), place, false],
          ['TopLeft' + suffix, cut(0, y, 25, 20), rect(0, 0, 25, 20), 'left top|' + when, false],
          ['TopRight' + suffix, cut(130, y, 25, 20), rect(w - 25, 0, 25, 20), 'right top|' + when, false],
        )
      }
      pieces.push(
        ['Left', cut(127, 42, 11, 29), rect(0, 20, 11, h - 34), 'left top bottom', true],
        ['Right', cut(139, 42, 8, 29), rect(w - 8, 20, 8, h - 34), 'right top bottom', true],
        ['Bottom', bottom, rect(125, h - 14, w - 250, 14), 'left right bottom', true],
        ['BottomLeft', cut(0, 42, 125, 14), rect(0, h - 14, 125, 14), 'left bottom', false],
        ['BottomRight', cut(0, 57, 125, 14), rect(w - 125, h - 14, 125, 14), 'right bottom', false],
      )
      this.edges(window, pieces)
      names.forEach((image, i) => {
        if (!image) return
        const size = this.extent(image)
        this.picture(window + (i === 0 ? 'Heading' : 'HeadingOff'), window, image,
          rect(Math.round((w - size.w) / 2), 4, size.w, size.h),
          { anchor: 'center top', when: i === 0 ? 'active' : '!active' })
      })
      if (!names[0]) {
        out.place('text.name', window, rect(w / 2 - half, 4, half * 2, 10),
          { text: title, align: 'center', size: 7, anchor: 'center top' })
      }
      this.button(window + 'Close', window, 'close', rect(w - 11, 3, 9, 9), [null, cut(148, 42, 9, 9)],
        { anchor: 'right top' })
      const row = h - 28
      let x = 13
      const caps = (list: [string, number][]) => {
        for (const [name, width] of list) {
          out.place('cap.' + name, window, rect(x, row, width, 12), { anchor: 'left bottom' })
          x += width + 2
        }
      }
      if (window === 'library') {
        out.place('search', window, rect(108, 21, w - 118, 12), { anchor: 'left right top' })
        out.place('sidebar', window, rect(13, 21, 92, row - 23), { anchor: 'left top bottom' })
        out.place('list', window, rect(108, 35, w - 118, row - 37), { anchor: 'left right top bottom' })
        caps([['libraryMenu', 44], ['play', 34], ['enqueue', 48], ['bookmark', 54], ['remove', 46], ['filter', 44]])
      } else {
        out.place('screen', window, rect(11, 20, w - 19, row - 22), { anchor: 'left right top bottom' })
        caps([['play', 40], ['normalVideo', 24], ['doubleVideo', 24], ['external', 92]])
      }
    }
  }
}

const pixel = ({ data }: Picture, i: number) =>
  data[i * 4] * 2 ** 24 + data[i * 4 + 1] * 2 ** 16 + data[i * 4 + 2] * 2 ** 8 + data[i * 4 + 3]

function lying(image: Picture) {
  const { width, height, data } = image
  return compose({ w: height, h: width }, 1, ({ picture }) => {
    for (let y = 0; y < width; y++) {
      for (let x = 0; x < height; x++) {
        const from = (x * width + width - 1 - y) * 4
        picture.data.set(data.subarray(from, from + 4), (y * height + x) * 4)
      }
    }
  })
}
