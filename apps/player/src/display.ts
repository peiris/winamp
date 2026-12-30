import { pt, rect, type R } from './geometry'
import { cg, clipped, Color, fill, line, oval, polygon, rounded, saved } from './gfx'
import { hardware } from './hardware'
import { gradient, metal, ornament, repeatGlyph, shuffleGlyph, triangle } from './metalwork'
import { clockText, isFile, trackTime, youtube } from './model'
import type { PlayerView } from './player'
import { drawScope } from './scope'
import { LyricParts } from './lyrics'
import { face, SkinLine } from './skin/font'
import type { LayoutPart } from './skin/layout'
import { app } from './state'
import type { Surface } from './surface'
import { inks, legible, skin, theme } from './theme'
import { micro, TickerLine } from './type'

// Unlit cells visible through the glass of the player and library displays.
export function lcdGrid(r: R, inset: number) {
  const ink = skin(0x060b24, 'display').alpha(0.32).css
  cg.save()
  cg.beginPath()
  for (let y = r.y + inset; y <= r.maxY - inset + 0.6; y += 2.5) {
    cg.moveTo(r.x + inset, y)
    cg.lineTo(r.maxX - inset, y)
  }
  cg.setLineDash([0.1, 2.4])
  cg.lineCap = 'round'
  cg.lineWidth = 1.02
  cg.strokeStyle = ink
  cg.stroke()
  cg.restore()
}

export function paintDisplay(view: PlayerView) {
  const { w } = view
  const r = rect(7, 47, w - 61, 77)
  const art = theme.paint('display', null, r, { colors: ['display', 'digits'] }) !== 'none'
  const screen = rounded(r.inset(2.65), 11.75)
  if (!art) {
    metal(screen, [0x314e84, 0x31508a, 0x1a3872, 0x274584, 0x071b49], 'display')
    hardware('bezel', r, { radius: 14.5 })
  }
  screen.clipped(() => {
    if (!art) {
      const lower = rect(r.x, 97, r.w, 25)
      if (theme.isPreset) gradient(lower, 0x1d386d, 0x0b2046, 'ticker')
      else fill(lower, skin(0x000c2a).alpha(0.4))
      lcdGrid(r, 5.5)
      line(13, 96.85, r.maxX - 5, 96.85, skin(0x395991, 'display'), 0.6)
    }
    digits(view)
    paintFormat(view)
    const vis = rect(w - 168, 61, 89, 30)
    ornament('spectrumGrid', null, vis.inset(-3.5, -1), { colors: ['digits'] }, () => {
      for (let step = 0; step <= 5; step++) {
        const y = vis.y + step * 6
        line(vis.x - 3.5, y, vis.maxX + 3.5, y, skin(0x99b7ec, 'digits').alpha(0.15), 0.55)
        for (const x of [vis.x - 3.5, vis.maxX + 2.5]) line(x, y, x + 1, y, skin(0x90afe3, 'digits'), 0.8)
      }
    })
    drawScope(vis)
    view.hit('visual', vis.inset(-3.5))
    ticker(view, rect(18, 97, w - 78, 20.5))
    view.hit('info', rect(12, 96, w - 66, 25))
  })
}

function paintFormat(view: PlayerView) {
  const { deck, prefs, current } = app
  const rate = app.khz || '–'
  const kbps = app.kbps || '–'
  const tint = () => legible(skin(0x102653, 'display'), skin(0xe7f0ff, 'digits'))
  for (const [name, value, x] of [['KBPS', kbps, 122.5], ['KHZ', rate, 182.5]] as const) {
    const tag = rect(x + 25, 65, name === 'KHZ' ? 18 : 23, 8)
    const own = name.toLowerCase()
    const drawn = theme.paint('badge', own, rect(x, 65, tag.maxX - x, 8), {
      colors: ['digits', 'display'], ink: inks.lcd, state: () => ({ text: value, unit: name }),
    })
    if (!theme.keepsStandard(drawn, 'badge', own)) continue
    micro(name, rect(x, 65, 19, 8), skin(0xffffff, 'digits'))
    rounded(tag, 0.9).paint(skin(0xe7f0ff, 'digits'))
    micro(value, tag, tint())
  }
  const source = deck
    ? deck.isLive ? 'STREAM' : deck.source === 'youtube' ? 'YOUTUBE' : deck.channels === 1 ? 'MONO' : 'STEREO'
    : current && youtube(current.url) ? 'YOUTUBE' : current && !isFile(current) ? 'STREAM' : 'STEREO'
  const badge = rect(121, 77, 50.5, 11)
  ornament('badge', 'channels', badge, { colors: ['digits', 'display'], state: () => ({ text: source }) }, () => {
    const blue = tint()
    rounded(badge, 1.55).paint(skin(0xe1ebff, 'digits'))
    const stereo = source === 'STEREO'
    const round = stereo || source === 'MONO'
    if (round) for (const x of stereo ? [125.3, 129.5] : [129.5]) oval(rect(x, 79.85, 4.7, 4.7)).edge(blue, 0.8)
    micro(source, round ? rect(135.5, 77, 35, 11) : badge, blue)
  })
  const muted = skin(0x91b6fa, 'digits').alpha(0.18)
  const lit = skin(0xffffff, 'digits')
  const eq = rect(230.5, 65, 13, 8)
  ornament('badge', 'eq', eq, { on: prefs.eq, colors: ['digits'], state: () => ({ text: 'EQ' }) }, () =>
    micro('EQ', eq, prefs.eq ? lit : muted))
  const { loop, shuffle } = prefs.queue
  ornament(
    'badge', 'repeat', rect(213, 76.5, 16, 16),
    { on: loop > 0, colors: ['digits'], state: () => ({ single: loop === 2 }) },
    () => repeatGlyph(pt(221, 84.5), loop > 0 ? lit : muted, loop === 2, { on: loop > 0 }),
  )
  ornament('badge', 'shuffle', rect(231, 76.5, 16, 16), { on: shuffle, colors: ['digits'] }, () =>
    shuffleGlyph(pt(239, 84.5), shuffle ? lit : muted, { on: shuffle }))
  view.hit('eq', rect(230.5, 62.5, 18, 13))
  view.hit('repeat', rect(212.5, 75.5, 18, 14.5))
  view.hit('shuffle', rect(230.5, 75.5, 18, 14.5))
}

const isDim = () => app.status === 'paused' && (Date.now() / 1000) % 1 > 0.6
const counts = () => app.prefs.remaining && app.duration > 0
const shownTime = () => (counts() ? Math.max(0, app.duration - app.elapsed) : app.elapsed)
const shownClock = () => (counts() ? '-' : '') + clockText(shownTime())

function customClock(r: R, ink?: Color) {
  const art = theme.paint('clock', null, r, {
    colors: ['digits'], ink: ink ?? skin(0xffffff, 'digits'),
    state: () => ({ text: shownClock(), dim: isDim(), seconds: app.elapsed }),
  })
  return !theme.keepsStandard(art, 'clock')
}

// Any window of a skin can show the time and the title.
export function drawClock(view: Surface, frame: R, ink: Color | undefined, part: LayoutPart) {
  if (customClock(frame, ink)) {
    view.hit('time', frame)
    return
  }
  const font = (part.font && theme.content.fonts.get(part.font)) || face('clock')
  if (font) {
    const line = new SkinLine(shownClock(), font, part.size ?? frame.h * 0.8, frame.h)
    const room = frame.w - line.width
    const x = part.align === 'right' ? room : part.align === 'left' ? 0 : room / 2
    line.draw(frame.x + x, frame.midY, (ink ?? skin(0xeaf4ff, 'digits')).alpha(isDim() ? 0.28 : 1))
    view.hit('time', frame)
    view.mark(null, frame, ['digits'])
    return
  }
  const source = rect(19, 63.5, 98.5, 24)
  const scale = Math.min(frame.w / source.w, frame.h / source.h)
  saved(() => {
    cg.translate(frame.midX - source.midX * scale, frame.midY - source.midY * scale)
    cg.scale(scale, scale)
    digits(view, ink)
  })
  view.hits.pop()
  view.hit('time', frame)
}

function digits(view: Surface, custom?: Color) {
  const bright = custom ?? skin(0xffffff, 'digits')
  const time = shownTime()
  const text = clockText(time).slice(time < 600 ? -4 : -6)
  const ink = (custom ?? skin(0xeaf4ff, 'digits')).alpha(isDim() ? 0.28 : 1)
  const { status } = app
  const area = rect(31, 62.5, 84, 31)
  ornament('status', status, rect(28, 71, 11, 12), { colors: ['digits'] }, () => {
    if (status === 'playing') triangle(pt(33.5, 75), 7, 6.5, pt(1, 0), bright)
    else if (status === 'paused') for (const x of [30, 33.5]) fill(rect(x, 73, 2.15, 8.5), bright)
    else if (status === 'loading') for (const x of [29, 32.5, 36]) rounded(rect(x, 77, 2.15, 2.15), 1).paint(bright)
    else rounded(rect(30, 74, 6, 6), 0.55).paint(bright)
  })
  if (customClock(rect(40, 63.5, 78, 26), custom)) {
    view.hit('time', area)
    return
  }
  const font = face('clock')
  if (font) {
    const line = new SkinLine(shownClock(), font, 21.5, 21.5)
    line.draw(Math.max(41, 110.5 - line.width), 77, ink)
    view.hit('time', area)
    return
  }
  if (counts()) line(20.5, 77, 25, 77, ink, 1.6)
  let x = text.length > 5 ? 39.5 : text.length === 4 ? 43 : 41
  for (const c of text) {
    if (c === ':') {
      for (const y of [72, 81]) rounded(rect(x + 0.4, y, 2.65, 2.65), 1.3).paint(ink)
      x += 6
    } else {
      digit(Number(c), x, ink)
      x += text.length > 5 ? 14.15 : 15.5
    }
  }
  view.hit('time', area)
  view.mark(null, area, ['digits'])
}

const segments = [
  [1.45, 0, 11, 0], [11.3, 0.7, 11.3, 9.25], [11.3, 10.55, 11.3, 19.1], [1.45, 20, 11, 20], [0.95, 10.55, 0.95, 19.1],
  [0.95, 0.7, 0.95, 9.25], [1.45, 9.9, 11, 9.9],
]
const lit = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f]

function digit(n: number, x: number, ink: Color) {
  const dark = skin(0x91b6fa, 'digits').alpha(0.11)
  segments.forEach(([a, b, c, d], i) => {
    const horizontal = b === d
    const length = horizontal ? c - a : d - b
    const point = (u: number, v: number): [number, number] => [x + a + (horizontal ? u : v), 66 + b + (horizontal ? v : u)]
    polygon([
      point(0, 0), point(1.1, -1.1), point(length - 1.1, -1.1), point(length, 0), point(length - 1.1, 1.1), point(1.1, 1.1),
    ]).paint(lit[n] & (1 << i) ? ink : dark)
  })
}

const now = () => performance.now() / 1000

export function ticker(view: Surface, r: R, how: { compact?: boolean; ink?: Color; part?: LayoutPart } = {}) {
  const { part } = how
  const shaded = !!how.compact || (view === app.player && app.player.shaded)
  let title = app.nowPlaying ?? 'WINAMP'
  const length = app.current?.duration
  if (length) {
    const suffix = ` (${trackTime(length)})`
    if (!title.endsWith(suffix)) title += suffix
  }
  if (app.status === 'loading') title = 'Connecting: ' + title
  const look = `${theme.id} ${r.h} ${shaded}`
  const own = part?.font ? theme.content.fonts.get(part.font) : null
  const make = (text: string) => new TickerLine(text, shaded, { role: 'title', font: own, size: part?.size, height: r.h })
  if (app.messageUntil > now()) {
    title = app.message
  } else if (app.lyrics.showing) {
    const key = `${look} ${r.w} ${app.lyrics.edition}`
    if (view.lyricParts?.key !== key) view.lyricParts = new LyricParts(key, app.lyrics.lines, r.w, make)
    title = view.lyricParts.text(app.elapsed) ?? title
  }
  if (title !== view.tickerLine.title || look !== view.tickerLook) {
    view.titleStart = now()
    view.tickerLook = look
    view.tickerLine = make(title)
  }
  const line = view.tickerLine
  view.tickerOverflows = line.width > r.w
  const color = how.ink ?? skin(0xffffff, shaded ? 'shadeInk' : 'tickerInk')
  const drawn = theme.paint('title', null, r, {
    colors: shaded ? ['shadeInk'] : ['tickerInk', 'ticker'], ink: color,
    state: () => ({ text: title, scroll: app.prefs.scrollTitle }),
  })
  if (!theme.keepsStandard(drawn, 'title')) return
  const scroll = view.tickerOverflows && app.prefs.scrollTitle
  const span = line.width + (shaded ? 29 : 43)
  const shift = scroll ? Math.max(0, now() - view.titleStart - 1.1) * 36 : 0
  const x = r.x + (part?.align === 'left' ? 0 : Math.max(0, (r.w - line.width) / 2)) - (shift % span)
  clipped(r, () => {
    line.draw(x, r.midY, color)
    if (scroll && x + span < r.maxX) line.draw(x + span, r.midY, color)
  })
}
