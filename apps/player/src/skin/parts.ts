import { pt, rect, clamp, type R } from '../geometry'
import {
  arial, cg, Color, fill, layer, line, oval, Path, rounded, sample, saved, textWidth, clipped,
} from '../gfx'
import { hardware, type HardwareKind } from '../hardware'
import { frequencies } from '../deck'
import { drawClock, ticker } from '../display'
import { footerKey } from '../footer'
import {
  caseMetal, corner, groove, icon, label, ornament, repeatGlyph, shuffleGlyph, speaker, thumb, transportGlyph, triangle,
} from '../metalwork'
import { clockText } from '../model'
import { paintCover } from '../cover'
import { drawScope } from '../scope'
import { bands } from '../spectrum'
import { app } from '../state'
import type { Surface } from '../surface'
import { inks, skin, theme, type ArtMatch } from '../theme'
import type { Press } from '../view'
import { face, fitted, SkinLine } from './font'
import { controls, footers, type LayoutPart, type SkinLayout, type SkinWindow } from './layout'
import type { RowKind } from './rows'

const toggles: Record<string, string> = {
  play: 'playing', pause: 'paused', stop: 'stopped', mute: 'muted', eq: 'eq', autoEQ: 'autoEQ', video: 'video',
  repeat: 'repeat', shuffle: 'shuffle', pl: 'playlist', ml: 'library', config: 'drawer',
}
const isOn = (view: Surface, id: string) => {
  if (id === 'shade') return view === app.player && app.player.shaded
  if (id === 'playPause') return app.isStarted
  return !!toggles[id] && app.skinCondition(toggles[id], view)
}

export function paintLayout(view: Surface, layout: SkinLayout) {
  const { content, skinWindow } = view
  let match: ArtMatch
  if (skinWindow === 'player') match = theme.paint('player', null, content, { colors: ['body'] })
  else if (skinWindow === 'windowshade') match = theme.paint('windowshade', 'player', content, { colors: ['body'] })
  else match = theme.paint('window', skinWindow, content, { colors: ['body'] })
  if (match === 'none' && !layout.parts.some(part => part.family === 'picture')) {
    rounded(content.inset(0.5), corner(7.4)).clipped(() => caseMetal(content, 41))
  }
  view.hit('drag', content)
  for (const part of layout.parts) paintPart(view, part)
  if ((layout.wide || layout.tall) && !layout.names.has('resize')) {
    view.hit('resize', rect(view.w - 14, view.h - 14, 14, 14))
  }
}

export function paintPart(view: Surface, part: LayoutPart) {
  if (!part.when.every(name => app.skinCondition(name, view))) return
  const opacity = part.change.opacity ?? 1
  if (opacity <= 0) return
  if (opacity < 1) layer(opacity, () => paint(view, part))
  else saved(() => paint(view, part))
}

const closers: Partial<Record<SkinWindow, string>> = { playlist: 'pl', library: 'ml', video: 'video', visualizer: 'video' }

function paint(view: Surface, part: LayoutPart) {
  const window = view.skinWindow
  const footer = window && footers[window]?.[part.name]
  if (footer) {
    paintFooter(view, part, footer.id, footer.title)
    return
  }
  const id = controls[part.name]
  if (id) paintControl(view, part, id === 'quit' ? ((window && closers[window]) ?? id) : id)
  else paintDisplay(view, part)
}

function paintFooter(view: Surface, part: LayoutPart, id: string, title: string) {
  let enabled = true
  let active = false
  if (view === app.library) {
    const { library } = app
    if (id === 'bookmark' && library.section === 'Bookmarks') [id, title] = ['edit', 'Edit']
    if (id === 'remove' && library.isDirectory) [id, title] = ['reload', 'Reload']
    if (['playSelection', 'enqueue', 'bookmark', 'edit', 'remove'].includes(id)) enabled = library.selected.size > 0
    if (id === 'filter' && library.filter) [title, active] = ['Clear filter', true]
  }
  if (id === 'play' && app.status !== 'paused') [id, title] = ['pause', 'Pause']
  if (id === 'normalVideo' || id === 'doubleVideo') active = app.isVideoSize(id)
  footerKey(view, id, part.label ?? title, part.frame, enabled, active)
}

const models: Record<string, HardwareKind> = {
  transport: 'transport', panelKey: 'panelKey', cap: 'linkCap', windowKey: 'windowKey',
}
const words: Record<string, string> = {
  eq: 'ON', autoEQ: 'AUTO', presets: 'PRESETS', video: 'VIDEO', config: 'CONFIG', open: 'OPEN', pl: 'PL', ml: 'ML',
  system: 'MENU', minimize: '-', shade: '=', quit: 'X', about: '',
}

function paintControl(view: Surface, part: LayoutPart, id: string) {
  const r = part.frame
  const own = part.own || null
  const down = view.pressed === id
  const hot = view.hover === id
  view.hit(id, r)
  const on = part.on.length ? part.on.every(name => app.skinCondition(name, view)) : isOn(view, id)
  const art = hardware(models[part.family] ?? 'key', r, {
    id: own, family: part.family, down, on, hot, state: () => ({ text: part.label ?? '' }),
  })
  if (art === 'own') return
  const zero = pt(0, 0)
  const lit = on ? skin(0x4488e0, 'active') : inks.key
  saved(() => {
    cg.translate(r.midX, r.midY + (down ? 0.6 : 0))
    const unit = Math.min(r.w, r.h)
    const scale = (size: number) => cg.scale(unit / size, unit / size)
    if (part.label !== null) {
      paintLabel(part, inks.key, r.offset(-r.midX, -r.midY))
    } else if (part.family === 'transport') {
      scale(35)
      transportGlyph(id, zero, { active: on, down, hot })
    } else if (id === 'mute') {
      scale(21.5)
      speaker(zero, app.prefs.muted, down, hot)
    } else if (id === 'repeat') {
      scale(20.5)
      repeatGlyph(zero, lit, app.prefs.queue.loop === 2, { on, down, hot })
    } else if (id === 'shuffle') {
      scale(20.5)
      shuffleGlyph(zero, lit, { on, down, hot })
    } else if (id === 'back' || id === 'forward') {
      scale(12)
      icon(id, zero, 10, { down, hot }, () => triangle(zero, 4, 6, pt(id === 'back' ? -1 : 1, 0), inks.key))
    } else {
      const text = part.own === 'close' ? 'X' : (words[id] ?? '')
      const ink = part.family === 'windowKey' ? inks.windowKey : inks.key
      const size = Math.min(8, r.h * 0.6)
      icon(part.own, zero, unit * 0.8, { down, on, hot, ink }, () =>
        label(text, rect(-r.w / 2, -r.h / 2, r.w, r.h), size, ink, {
          center: true, bold: true, font: fitted(text, 'buttons', size, r.w - 3),
        }))
    }
  })
}

const inkOf = (part: LayoutPart, standard: Color) => (part.color === null ? standard : Color.hex(part.color))
const fontOf = (part: LayoutPart) => (part.font && theme.content.fonts.get(part.font)) || null

function paintLabel(part: LayoutPart, standard: Color, r: R) {
  if (part.label === null) return
  const size = part.size ?? 9
  const font = fontOf(part)
  if (font) {
    const line = new SkinLine(part.label, font, size, Math.min(size, r.h))
    line.draw(r.midX - line.width / 2, r.midY, inkOf(part, standard))
  } else {
    label(part.label, r, Math.min(size, r.h * 0.8), inkOf(part, standard), { center: true, role: 'buttons' })
  }
}

function paintDisplay(view: Surface, part: LayoutPart) {
  const r = part.frame
  const { row } = view
  const custom = (mode: string, standard: () => void) => {
    if (app.prefs.visual === 2) return
    ornament('spectrum', null, r, { colors: ['spectrum'], state: () => ({ mode }) }, standard)
  }
  switch (part.family) {
    case 'picture':
      theme.paint('picture', part.own, r, { change: part.change })
      break
    case 'button': {
      const id = row ? `item:${row.index}:${part.name}` : part.name
      const down = view.pressed === id
      const on = part.on.length > 0 && part.on.every(name => app.skinCondition(name, view))
      const face = theme.paint('button', part.own, r, {
        down, on, hot: view.hover === id, change: part.change, track: row?.track, state: () => ({ text: part.label ?? '' }),
      })
      if (face !== 'own' || !theme.isScripted('button', part.own)) paintLabel(part, inks.key, r.offset(0, down ? 0.7 : 0))
      view.hit(id, r)
      break
    }
    case 'cover':
      paintCover(view.subject, r)
      break
    case 'stars': {
      const ink = inkOf(part, inks.row(!!row?.selected, !!row?.playing))
      const rating = view.subject ? app.catalog.rating(view.subject) : 0
      view.stars(r, rating, ink, row ? `item:${row.index}:stars:` : 'stars:')
      break
    }
    case 'text':
      paintText(view, part)
      break
    case 'canvas': {
      view.mark(part.name, r, [])
      const state = row ? { ...row.state, selected: row.selected, playing: row.playing, hover: row.hovered } : {}
      app.script?.paint(part.name, r, state, view.subject)
      if (!row) view.hit(part.name, r)
      break
    }
    case 'seek':
      slide(view, part, app.player.seekFraction, true, app.duration > 0)
      break
    case 'volume':
      slide(view, part, app.prefs.volume / 100, true)
      break
    case 'balance':
      slide(view, part, (app.prefs.balance + 1) / 2, false)
      break
    case 'preamp':
      band(view, 0, r, part)
      break
    case 'band':
      band(view, Number(part.own) || 0, r, part)
      break
    case 'equalizer':
      frequencies.forEach((hz, i) => {
        const column = part.column(i)
        band(view, i + 1, column, part)
        if (!part.labels) return
        const text = hz >= 1000 ? `${hz / 1000}K` : String(hz)
        label(
          text, rect(column.x - 2, column.maxY + 1, column.w + 4, 7), Math.min(6, column.w * 0.48),
          inkOf(part, skin(0xffffff, 'scale')), { center: true, as: 'field' })
      })
      break
    case 'curve':
      paintCurve(part)
      break
    case 'spectrum':
      if (part.style === 'fan') custom('fan', () => drawFan(view, r))
      else if (part.style === 'dots') custom('dots', () => drawDots(view, r))
      else drawScope(r, part.style === 'wave' ? 1 : part.style === 'bars' ? 0 : undefined, part.color)
      view.hit('visual', r)
      break
    case 'title':
      ticker(view, r, { compact: r.h < 15, ink: part.color === null ? undefined : Color.hex(part.color), part })
      view.hit('info', r)
      break
    case 'clock':
      drawClock(view, r, part.color === null ? undefined : Color.hex(part.color), part)
      break
    case 'resize':
      view.hit('resize', r)
      break
    case 'list':
      if (view === app.player) app.player.paintQueue(part)
      else if (view === app.library || view === app.playlist) (view === app.library ? app.library : app.playlist).paintTable()
      break
    case 'sidebar':
      if (view === app.library) app.library.paintSidebar()
      break
    case 'search':
      if (view === app.library) app.library.paintSearch()
      break
    case 'screen':
      ornament('screen', null, r, {}, () => fill(r, Color.hex(0)))
  }
}

function slide(view: Surface, part: LayoutPart, value: number, fills: boolean, shown = true) {
  const r = part.frame
  const id = part.name
  const down = view.pressed === id
  if (part.style === 'knob') {
    saved(() => {
      cg.translate(r.midX, r.midY)
      cg.rotate((value - 0.5) * 1.5 * Math.PI)
      cg.translate(-r.midX, -r.midY)
      if (thumb(r, id, down) !== 'own') line(r.midX, r.y + r.h * 0.12, r.midX, r.y + r.h * 0.38, inks.key, 2)
    })
    view.hit(id, r)
    return
  }
  const cap = part.handle
  const depth = part.track ?? (part.vertical ? r.w : r.h)
  if (part.vertical) {
    const y = r.maxY - cap.h / 2 - value * (r.h - cap.h)
    hardware('channel', rect(r.midX - depth / 2, r.y, depth, r.h), { id })
    if (shown) thumb(rect(r.midX - cap.w / 2, y - cap.h / 2, cap.w, cap.h), id, down)
  } else {
    const x = r.x + cap.w / 2 + value * (r.w - cap.w)
    groove(rect(r.x, r.midY - depth / 2, r.w, depth), id, fills && shown ? x : undefined)
    if (shown) thumb(rect(x - cap.w / 2, r.midY - cap.h / 2, cap.w, cap.h), id, down)
  }
  view.hit(id, r.inset(0, part.vertical ? 0 : -Math.max(2, (cap.h - r.h) / 2)))
}

function band(view: Surface, i: number, column: R, part: LayoutPart) {
  const id = 'band' + i
  const cap = part.handle
  view.bandValue = (app.prefs.gains[i] + 12) / 24
  const width = part.track ?? cap.w
  hardware('channel', rect(column.midX - width / 2, column.y, width, column.h), { id: 'band' })
  const y = column.y + (1 - view.bandValue) * (column.h - cap.h)
  thumb(rect(column.midX - cap.w / 2, y, cap.w, cap.h), 'band', view.pressed === id)
  view.hit(id, column)
}

function paintText(view: Surface, part: LayoutPart) {
  const text = app.skinText(part.text ?? '')
  view.shown[part.name] = text
  const r = part.frame
  const { row } = view
  const color = inkOf(part, row ? inks.row(row.selected, row.playing) : skin(0xffffff, 'digits'))
  if (row && /\{(elapsed|remaining)\}/.test(part.text ?? '')) view.animate(r, 0.25, true)
  const drawn = theme.paint('text', part.own, r, {
    ink: color, track: row?.track, state: () => ({ text, size: part.size ?? 9 }),
  })
  if (drawn === 'own') return
  const font = fontOf(part) ?? face('text')
  const size = part.size ?? 9
  clipped(r, () => {
    if (font) {
      const line = new SkinLine(text, font, size, r.h)
      line.draw(offset(view, line.width, part), r.midY, color)
      return
    }
    const width = Math.ceil(textWidth(text, arial(size)))
    const x = offset(view, width, part)
    label(text, rect(x, r.y, part.scroll ? width + 2 : r.maxX - x, r.h), size, color, { font: arial(size) })
  })
}
// A line that does not fit moves back and forth when the skin lets it scroll.
function offset(view: Surface, width: number, part: LayoutPart) {
  const { frame } = part
  const room = frame.w - width
  if (room < 0) {
    if (!part.scroll) return frame.x
    view.animate(frame, 1 / 30)
    const share = Math.abs((((performance.now() / 1000) * 20) / -room) % 2 - 1)
    return frame.x + room * (1 - share)
  }
  return frame.x + (part.align === 'center' ? room / 2 : part.align === 'right' ? room : 0)
}

function paintCurve(part: LayoutPart) {
  const r = part.frame
  const gains = app.prefs.gains.slice(1)
  const art = theme.paint('curve', null, r, { colors: ['spectrum'], state: () => ({ gains: gains.map(g => g / 12) }) })
  if (!theme.keepsStandard(art, 'curve')) return
  const points = gains.map((gain, i) =>
    pt(r.x + 1 + (i * (r.w - 2)) / 9, r.midY - (gain / 12) * (r.h / 2 - 1)))
  const path = new Path().move(points[0].x, points[0].y)
  points.slice(1).forEach((b, i) => {
    const middle = (points[i].x + b.x) / 2
    path.curve(b.x, b.y, middle, points[i].y, middle, b.y)
  })
  path.edge(inkOf(part, skin(0xffffff, 'spectrum')), Math.max(1, r.h / 20))
}

function spectrumRamp() {
  const { meter } = theme.content
  const colors = (meter.length ? meter : [theme.rgb(0xffffff, 'spectrum')]).map(c => Color.hex(c))
  return colors.length > 1 ? colors : [colors[0], colors[0]]
}
function drawDots(view: Surface, r: R) {
  view.mark(null, r, ['spectrum'])
  const ramp = spectrumRamp()
  const step = r.w / bands
  const rows = Math.max(3, Math.floor(Math.min(64, r.h / step)))
  const size = step * 0.72
  for (let column = 0; column < bands; column++) {
    const level = app.spectrum.levels[column] * rows
    for (let row = 0; row < rows && row < level; row++) {
      const x = r.x + (column + 0.5) * step - size / 2
      const y = r.maxY - ((row + 0.5) * r.h) / rows - size / 2
      oval(rect(x, y, size, size)).paint(sample(ramp, 1 - row / (rows - 1)))
    }
  }
}
function drawFan(view: Surface, r: R) {
  view.mark(null, r, ['spectrum'])
  if (app.prefs.visual === 1) {
    drawScope(r)
    return
  }
  const ramp = spectrumRamp()
  const count = 34
  clipped(r, () => {
    for (const row of [0, 1]) {
      const levels = row === 0 ? app.spectrum.peaks : app.spectrum.levels
      for (let i = 0; i < count; i++) {
        const t = i / (count - 1)
        const spread = Math.abs(2 * t - 1)
        const position = spread * (bands - 1)
        const low = Math.floor(position)
        const high = Math.min(bands - 1, low + 1)
        const mix = position - low
        const level = levels[low] * (1 - mix) + levels[high] * mix
        if (level <= 0.02) continue
        const angle = (2 * t - 1) * 0.72
        const length = level * r.h * (row === 0 ? 0.62 : 0.4)
        const x = r.x + r.w * (0.14 + 0.72 * t)
        const y = r.maxY - r.h * (row === 0 ? 0.24 : 0.05) - spread * spread * r.h * 0.1
        const hue = row === 0 ? 0.25 + 0.6 * t : t < 0.5 ? 0.3 * t : 0.7 + 0.3 * t
        const color = sample(ramp, clamp(hue, 0, 1)).alpha(row === 0 ? 0.95 : 0.8)
        line(x, y, x + Math.sin(angle) * length, y - Math.cos(angle) * length, color, 1)
      }
    }
  })
}

// Returns false when the press belongs to something other than a slider.
export function dragPart(view: Surface, event: Press) {
  const layout = view.skinLayout
  if (!layout) return false
  const { p } = event
  const { pressed } = view
  const reset = event.clicks === 2
  if (/^band\d+$/.test(pressed)) {
    const i = Number(pressed.slice(4))
    const part = layout.part('band.' + i) ?? layout.part(i === 0 ? 'preamp' : 'equalizer')
    if (!part) return false
    app.player.setGain(i, reset ? 0 : part.gain(p))
    return true
  }
  const part = ['volume', 'seek', 'balance'].includes(pressed) ? layout.part(pressed) : null
  if (!part) return false
  let value = part.fraction(p)
  if (part.style === 'knob') {
    const [last, before] = view.knob ?? [p, app.skinValue(pressed)]
    value = clamp(before + part.turn(last, p), 0, 1)
    view.knob = [p, value]
  }
  if (pressed === 'volume') {
    app.changeVolume(Math.round(value * 100))
  } else if (pressed === 'balance') {
    app.player.setBalance(reset ? 0 : value * 2 - 1)
  } else if (app.duration > 0) {
    app.player.slider = value
    app.flash('Seek to ' + clockText(value * app.duration))
  }
  view.invalidate()
  return true
}

export function clickItem(view: Surface, id: string) {
  const [, number, ...rest] = id.split(':')
  const name = rest.join(':')
  const list = view === app.library ? app.library : app.playlist
  const index = Number(number)
  const track = list.rows[index]
  if (!track) return
  if (name.startsWith('stars:')) {
    const stars = Number(name.slice(6))
    app.catalog.rate([track], app.catalog.rating(track) === stars ? 0 : stars)
    return
  }
  const kind: RowKind = view === app.player ? 'player' : list.isQueue ? 'playlist' : 'library'
  const action = theme.content.rows[kind]?.part(name)?.action
  if (!action) return
  list.select([index])
  list.anchor = index
  switch (action) {
    case 'playRow':
      if (list.isQueue) app.prepareTransport()
      list.perform('playSelection')
      break
    case 'enqueueRow':
      list.perform('enqueue')
      break
    case 'removeRow':
      list.perform('remove')
      break
    case 'bookmarkRow':
      list.perform('bookmark')
      break
    case 'infoRow':
      app.showInfo([track])
      break
    default:
      app.skinAction(action, view)
  }
  app.refresh()
}
