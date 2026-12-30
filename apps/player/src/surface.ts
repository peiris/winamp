import { app } from './state'
import { arial, cg, Color, fill, line, outline, rounded, saved, tahoma } from './gfx'
import { pt, rect, type P, type R, type Size } from './geometry'
import { hardware } from './hardware'
import {
  caseMetal, corner, directions, gradient, icon, label, metal, ornament, star, triangle, windowSymbol,
} from './metalwork'
import { painting } from './painting'
import type { AmpWindow } from './window'
import type { LyricParts } from './lyrics'
import { partFor, type SkinArt } from './skin/art'
import { fontFor } from './skin/font'
import type { SkinLayout, SkinWindow } from './skin/layout'
import { clickItem, dragPart, paintLayout, paintPart } from './skin/parts'
import type { RowKind, SkinRow } from './skin/rows'
import { inks, legible, skin, theme, type ArtMatch, type SkinPart, type State } from './theme'
import { heading, TickerLine } from './type'
import type { Track } from './model'
import { View, type Press } from './view'

export interface Mark {
  art: string | null
  rect: R
  colors: readonly SkinPart[]
}

interface Sample {
  time: number
  value: number | null
}

interface Live {
  rect: R
  art: SkinArt | null
  every: number
  playing: boolean
  last: number
  due: boolean
  sample: Sample
}

const now = () => performance.now() / 1000
// Frames come a little early or late, so a tick counts from half a tick before it is due.
const slack = 0.5 / 40
const menuWidths: Record<string, number> = {
  File: 37, Play: 42, View: 45.5, Help: 44.5, Options: 61, Playlist: 57.5, Sort: 41,
}
const colorsOfList: SkinPart[] = ['list', 'listInk', 'playing', 'selection', 'selectedInk']

const isDisplay = (id: string) => ['visual', 'info', 'time', 'details'].includes(id) || id.startsWith('canvas.')

export const skinFont = (role: Parameters<typeof fontFor>[0], size: number, name = 'Arial') =>
  fontFor(role, size) ?? (name === 'Tahoma' ? tahoma(size) : arial(size))

export abstract class Surface extends View {
  window!: AmpWindow
  row: SkinRow | null = null
  hits: [string, R][] = []
  marks: Mark[] = []
  pressed = ''
  hover = ''
  openHeading: string | null = null
  tickerLine = new TickerLine('', false)
  titleStart = now()
  tickerLook = ''
  tickerOverflows = false
  lyricParts: LyricParts | null = null
  bandValue = 0.5
  knob: [P, number] | null = null
  lastPressed = ''
  private hold = 0
  private pressStart: Press | null = null
  shown: Record<string, string> = {}
  private live: Live[] = []
  private fitted: [string, SkinLayout] | null = null

  get size(): Size {
    return { w: this.w, h: this.h }
  }
  get skinWindow(): SkinWindow | null {
    return null
  }
  get drawerOpen() {
    return false
  }
  get subject(): Track | null {
    return this.row?.track ?? app.current
  }
  get skinPlan(): SkinLayout | null {
    return (this.skinWindow && theme.content.layouts[this.skinWindow]) || null
  }
  get skinMargins() {
    const none = { top: 0, right: 0, bottom: 0, left: 0 }
    return this.skinPlan || !this.skinWindow ? none : (theme.content.margins[this.skinWindow] ?? none)
  }
  get skinKey() {
    return `${theme.key ?? ''}/${this.skinWindow ?? ''}${this.drawerOpen ? '+drawer' : ''}`
  }
  get skinLayout(): SkinLayout | null {
    const plan = this.skinPlan
    if (!plan) return null
    const key = `${theme.id} ${this.w} ${this.h} ${this.skinKey} ${app.script?.version ?? 0}`
    if (this.fitted?.[0] === key) return this.fitted[1]
    const layout = plan.fitted(this.size, this.drawerOpen, app.script?.changes[this.skinWindow!] ?? {})
    this.fitted = [key, layout]
    return layout
  }
  get clipRadius() {
    return corner(9.1)
  }
  get isActive() {
    return app.keyWindow === this.window
  }

  animate(
    r: R, every: number, playing = false, sample: Sample = { time: now(), value: null }, art: SkinArt | null = null,
  ): Sample {
    const item = this.live.find(
      ({ rect: o, art: other }) => other === art && o.x === r.x && o.y === r.y && o.w === r.w && o.h === r.h)
    if (!item) {
      this.live.push({ rect: r, art, every, playing, last: now(), due: false, sample })
      return sample
    }
    item.every = every
    item.playing = playing
    if (item.due || (playing && app.status !== 'playing')) item.sample = sample
    item.due = false
    return item.sample
  }
  animateArt(area: R, art: SkinArt, sample: Sample) {
    const reach = art.reach(area) + 1
    return this.animate(this.placed(area.inset(-reach)), art.interval, art.needsPlaying, sample, art)
  }
  refreshLive() {
    const time = now()
    for (const item of this.live) {
      if ((item.playing && app.status !== 'playing') || time - item.last < item.every - slack) continue
      item.last = time
      item.due = true
      this.invalidate(item.rect)
    }
    const layout = this.skinLayout
    if (!layout) return
    const { status } = app
    for (const part of layout.parts) {
      if (part.family === 'text') {
        if (part.text?.includes('{') && this.shown[part.name] !== app.skinText(part.text)) this.invalidate(part.frame)
      } else if (['title', 'spectrum', 'clock', 'seek'].includes(part.family)) {
        const moves =
          status === 'playing' || (part.family === 'title' && this.tickerOverflows) ||
          (part.family === 'clock' && status === 'paused')
        if (moves) this.invalidate(part.frame.inset(-2, -Math.max(2, part.handle.h / 2)))
      }
    }
  }

  protected render() {
    this.hits = []
    this.marks = []
    if (this.isWhole) this.live = []
    const old = painting.view
    painting.view = this
    const { bounds, content, w, h, margins } = this
    if (bounds.w !== content.w || bounds.h !== content.h) {
      theme.paint('frame', this.skinWindow, bounds)
      this.hit('drag', rect(bounds.x, bounds.y, bounds.w, margins.top))
      this.hit('drag', rect(bounds.x, h, bounds.w, margins.bottom))
      this.hit('drag', rect(bounds.x, 0, margins.left, h))
      this.hit('drag', rect(w, 0, margins.right, h))
    }
    const layout = this.skinLayout
    if (layout) {
      paintLayout(this, layout)
      this.paintOver()
    } else {
      rounded(content, this.clipRadius).clipped(() => this.paint())
    }
    painting.view = old
    app.inspector?.draw(this)
  }
  protected paint() {}
  protected paintOver() {}

  mark(art: string | null, r: R, colors: readonly SkinPart[]) {
    if (app.inspector?.isOn) this.marks.push({ art, rect: r, colors })
  }
  hit(id: string, r: R) {
    this.hits.push([id, r])
  }
  target(p: P) {
    for (let i = this.hits.length - 1; i >= 0; i--) if (this.hits[i][1].contains(p)) return this.hits[i][0]
    return ''
  }

  exited() {
    this.hover = ''
    this.invalidate()
  }
  moved(p: P) {
    const id = this.target(p)
    if (id === this.hover) return
    this.hover = id
    this.canvas.title = app.hint(id) ?? ''
    this.canvas.style.cursor = this.cursor(id)
    this.invalidate()
    const name = partFor(id)
    if (name) app.playSound(name + ':hover', 'hover')
  }
  keepsFocus(_id: string) {
    return false
  }
  cursor(id: string) {
    if (id === 'resize') return 'nwse-resize'
    return id === 'divider' || id === 'sidebar' || id.startsWith('col:') ? 'col-resize' : ''
  }
  down(event: Press) {
    app.focus(this)
    this.pressed = this.target(event.p)
    this.lastPressed = this.pressed
    this.pressStart = event
    this.knob = null
    const name = partFor(this.pressed)
    if (name) app.playSound(name, 'click')
    if (this.pressed === 'drag' || this.pressed === '') {
      if (event.clicks === 2) {
        this.doubleTitle()
        return
      }
      app.beginDrag(this.window, event)
    } else if (this.pressed === 'resize') {
      app.beginDrag(this.window, event)
    } else if (this.pressed.startsWith('menu:')) {
      this.showHeading(this.pressed)
    } else if (!dragPart(this, event)) {
      this.started(event)
      if (this.stopsWhenHeld) this.stopWhenHeld()
    }
    this.invalidate()
  }
  get stopsWhenHeld() {
    const { pressed } = this
    return pressed === 'playPause' ||
      (pressed.startsWith('button.') && this.skinLayout?.part(pressed)?.action === 'playPause')
  }
  private stopWhenHeld() {
    const id = this.pressed
    this.hold = window.setTimeout(() => {
      if (this.pressed !== id || app.status === 'stopped') return
      this.pressed = 'inactive'
      app.stop()
      this.invalidate()
    }, 500)
  }
  protected started(event: Press) {
    this.dragged(event)
  }
  protected dragged(_event: Press) {}
  doubleTitle() {}
  drag(event: Press) {
    if (this.target(event.p) !== this.pressed) clearTimeout(this.hold)
    const { pressStart } = this
    if (pressStart && isDisplay(this.pressed)) {
      const { screen } = pressStart
      if (Math.hypot(event.screen.x - screen.x, event.screen.y - screen.y) < 4) return
      this.pressed = 'drag'
      app.beginDrag(this.window, pressStart)
    }
    if (this.pressed === 'drag' || this.pressed === '') {
      app.drag(this.window, event)
      return
    }
    if (this.pressed === 'resize') {
      const [width, height] = app.resized(this.window, event)
      if (this.skinPlan) app.resizeLayout(this, { w: width, h: height })
      else this.resizeWindow(width, height)
    } else if (!dragPart(this, event)) {
      this.dragged(event)
    }
    this.invalidate()
  }
  resizeWindow(width: number, height: number) {
    this.window.resize({ w: Math.max(516, width), h: Math.max(228, height) })
  }
  up(event: Press) {
    clearTimeout(this.hold)
    const id = this.pressed
    this.pressed = ''
    this.invalidate()
    if (app.player.slider !== null) {
      app.seek(app.player.slider * app.duration)
      app.player.slider = null
    }
    if (!id || id !== this.target(event.p)) return
    const name = partFor(id)
    if (name) app.script?.fire('click', name)
    if (id.startsWith('item:')) {
      clickItem(this, id)
    } else if (id.startsWith('stars:')) {
      const stars = Number(id.slice(6))
      if (app.current) app.catalog.rate([app.current], app.catalog.rating(app.current) === stars ? 0 : stars)
    } else if (id.startsWith('button.')) {
      const action = this.skinLayout?.part(id)?.action
      if (action) app.skinAction(action, this)
    } else if (!id.startsWith('canvas.')) {
      this.clicked(id, event)
    }
  }
  clicked(id: string, event: Press) {
    if (id === 'system' || id === 'presets') {
      app.popup.open(id === 'system' ? 'System' : 'Presets', this, event.p)
    } else if (id === 'info') {
      app.lyrics.toggle()
      if (event.clicks === 2) app.action(id)
    } else {
      app.action(id)
    }
  }
  rightDown(event: Press) {
    app.popup.open('System', this, event.p)
  }
  wheel(_p: P, _dx: number, _dy: number) {}
  key(_event: KeyboardEvent) {
    return false
  }

  button(id: string, text: string, r: R, enabled = true): ArtMatch {
    const down = this.pressed === id
    const hot = this.hover === id
    if (enabled) this.hit(id, r)
    const art = text
      ? hardware('panelKey', r, { id, radius: Math.min(9.5, r.h / 2), down, hot })
      : hardware('key', r, { id, radius: 1.5, down, hot, material: 'scroll' })
    if (art === 'own') return art
    const ink = enabled ? inks.key : inks.key.alpha(0.52)
    if (directions[id]) {
      const center = pt(r.midX, r.midY + (down ? 0.8 : 0))
      icon(id, center, 10, { down, hot, off: !enabled, ink }, () => triangle(center, 5.15, 7, directions[id], ink))
    } else if (text) {
      label(text, r.offset(0, down ? 1 : 0), 12.5, ink, { center: true, font: skinFont('buttons', 12.5, 'Tahoma') })
    }
    return art
  }
  windowKey(id: string, r: R) {
    const down = this.pressed === id
    const hot = this.hover === id
    const face = r.inset(0.55, 0.7)
    const name = ['quit', 'pl', 'ml', 'video', 'cancel'].includes(id) ? 'close' : id
    const art = hardware('windowKey', face, { id: name, radius: 1.45, down, hot })
    this.hit(id, r.inset(-0.6, -2.4))
    if (art === 'own') return
    if (art === 'none') rounded(face.inset(0.6), 0.8).edge(skin(0x090c16), 0.82)
    const y = r.midY + (down ? 0.7 : 0)
    const ink = inks.windowKey
    icon(name, pt(r.midX, y), 10, { down, hot, ink }, () => windowSymbol(id, r.midX, y, ink))
  }
  paintCase(id: string, top: number, controls: number) {
    if (theme.paint('window', id, this.content, { colors: ['body'] }) !== 'none') return
    const shell = rounded(this.content.inset(0.45), corner(8.65))
    shell.clipped(() => caseMetal(rect(0, top, this.w, this.h - top), controls))
    hardware('casing', this.content, { radius: corner(9.1) })
    shell.edge(skin(0x161e2e), 0.9)
  }
  titlebar(title: string, close: string, controls = false) {
    const { w } = this
    const active = this.isActive
    const names: Record<string, string> = { quit: 'player', pl: 'playlist', ml: 'library', video: 'video' }
    const bounds = rect(0, 0, w, 21.5)
    const art = theme.paint('titlebar', names[close] ?? 'dialog', bounds, {
      on: active, colors: ['title', 'titleInk'], state: () => ({ text: title }),
    })
    if (art === 'none') {
      saved(() => {
        cg.beginPath()
        cg.rect(0, 0, w, 21.5)
        cg.clip()
        const bar = rounded(rect(0.45, 0.45, w - 0.9, 36), corner(9.1))
        bar.clipped(() => metal(rounded(bounds, 0), [0x737f99, 0x33446b, 0x23365c, 0x132448, 0x304366], 'title'))
        bar.edge(skin(0x090e1d), 0.95)
        rounded(rect(1.6, 1.6, w - 3.25, 36), corner(8.05)).edge(skin(0x95a1bc).alpha(0.64), 0.65)
        line(0.5, 21.1, w - 0.5, 21.1, skin(0x0c1426), 0.8)
      })
    }
    this.hit('drag', bounds)
    const length = Math.ceil(title.length * 9) + 11
    const x = Math.round((w - length) / 2)
    const right = controls ? 55 : close === 'pl' ? 41 : 26.5
    if (art === 'none') {
      for (const r of [rect(24, 6, x - 24, 11), rect(x + length, 6, w - right - x - length, 11)]) {
        if (r.w > 20) hardware('trim', r.inset(2.5, 2), { hot: active, material: 'trim' })
      }
      label(title, rect(x + 0.35, 1.2, length, 21.5), 13, skin(0x060b19), { center: true, bold: true })
    }
    if (art !== 'own') {
      const ink = legible(skin(active ? 0xe1e5ed : 0x9da4b3, 'titleInk'), skin(0x23365c, 'title'))
      label(title, rect(x, 0.3, length, 21.5), 13, ink, { center: true, bold: true })
    }
    this.windowKey('system', rect(6.5, 3.5, 14.5, 14.5))
    if (controls) this.windowKey('minimize', rect(w - 50, 3.5, 14.5, 14.5))
    if (controls || close === 'pl') this.windowKey('shade', rect(w - 35.5, 3.5, 14.5, 14.5))
    this.windowKey(close, rect(w - 21, 3.5, 14.5, 14.5))
  }
  showHeading(id: string) {
    const r = this.hits.find(([name]) => name === id)?.[1]
    if (r) app.popup.open(id.slice(5), this, pt(r.x, r.maxY), true)
  }
  menubar(names: string[]) {
    const { w } = this
    if (theme.paint('menubar', null, rect(0, 21.5, w, 20.5), { colors: ['menu', 'menuInk'] }) === 'none') {
      fill(rect(0, 21.5, w, 20.5), skin(0x191f2e))
      gradient(rect(0.9, 21.5, w - 2.15, 19.6), 0xdce0e8, 0xffffff, 'menu')
    }
    let left = 1
    for (const name of names) {
      const text = name.split('.').pop()!
      const r = rect(left, 21.5, menuWidths[text] ?? 50.5, 19)
      left = r.maxX
      const id = 'menu:' + name
      const own = text.toLowerCase()
      const down = this.openHeading === id
      const hot = down || (this.openHeading === null && this.hover === id)
      let art: ArtMatch = 'none'
      if (hot || theme.isScripted('menuTitle', own) || theme.content.art.has('menuTitle.' + own)) {
        art = theme.paint('menuTitle', own, r, {
          down, hot, colors: ['menu', 'menuInk'], ink: inks.menu, state: () => ({ text }),
        })
      }
      if (hot && art === 'none') {
        gradient(r, down ? 0x929db1 : 0xe4ecf9, down ? 0xe1e5ed : 0xb6c8e2, 'menu')
        outline(r, skin(0x748095))
      }
      if (art !== 'own') heading(text, r)
      this.hit(id, r)
    }
  }

  paintSong(kind: RowKind, r: R, song: SkinRow, more?: () => State) {
    const face = theme.paint('row', kind, r, {
      hot: song.hovered, selected: song.selected, playing: song.playing, alternate: song.index % 2 === 1,
      colors: colorsOfList, ink: inks.row(song.selected, song.playing), track: song.track,
      state: () => ({ ...song.state, ...more?.() }),
    })
    if (face === 'none' && song.selected) fill(r, inks.selectedFace)
    const plan = theme.content.rows[kind]
    if (!plan) return face === 'own' && theme.isScripted('row', kind)
    this.row = song
    saved(() => {
      cg.beginPath()
      cg.rect(r.x, r.y, r.w, r.h)
      cg.clip()
      for (const part of plan.fitted({ w: r.w, h: r.h }, false, {}).parts) {
        paintPart(this, part.copy(part.frame.offset(r.x, r.y)))
      }
    })
    this.row = null
    return true
  }
  isHovering(id: string, index: number) {
    return this.hover === id || this.hover.startsWith(`item:${index}:`)
  }
  paintLine(
    kind: RowKind, r: R, text: string,
    how: { on?: boolean; hot?: boolean; down?: boolean; playing?: boolean; index?: number; more?: State },
    standard: () => void,
  ) {
    const { on, hot, down, playing, index = 0, more } = how
    const face = theme.paint('row', kind, r, {
      down, hot, selected: on, playing, alternate: index % 2 === 1, colors: colorsOfList,
      ink: inks.row(!!on, !!playing), state: () => ({ ...more, text, index }),
    })
    if (face === 'none') standard()
    return face === 'own' && theme.isScripted('row', kind)
  }
  stars(r: R, rating: number, ink: Color, id: string) {
    const step = r.w / 5
    for (let n = 1; n <= 5; n++) {
      const area = rect(r.x + (n - 1) * step, r.y, step, r.h)
      star(pt(area.midX, area.midY), Math.min(step, r.h) * 0.4, n <= rating, ink, 0.26)
      this.hit(id + n, area)
    }
  }

  paintList(r: R, id: string) {
    if (theme.paint('list', id, r, { colors: colorsOfList }) === 'none') fill(r, inks.listFace)
  }
  // A drawn window already shows its own list background.
  paintLayoutList(area: R, id: string) {
    const art: Record<string, string> = { player: 'player', library: 'window.library', playlist: 'window.playlist' }
    const window = art[this.skinWindow ?? ''] ?? ''
    if (this.skinLayout && theme.hasArt(window) && !theme.hasArt('list') && !theme.hasArt('list.' + id)) {
      this.mark('list', area, colorsOfList)
    } else {
      this.paintList(area, id)
    }
  }
  paintDropLine(r: R) {
    ornament('dropLine', null, r, {}, () => fill(r, Color.hex(0xffffff)))
  }
  paintFrame(list: R, color = skin(0x191b20)) {
    const r = list.inset(-1)
    ornament('listFrame', null, r, {}, () => outline(r, color))
  }
  paintHeader(id: string, r: R) {
    const art = theme.paint('header', id, r, { colors: ['body', 'text'] })
    if (!theme.keepsStandard(art, 'header', id)) return false
    gradient(r, 0xdce0e8, 0xbac0cc)
    outline(r, skin(0x292938))
    return true
  }
}

