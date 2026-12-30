import { hardware } from './hardware'
import { pt, rect, type R } from './geometry'
import { cg, Color, fill, line, Path, polygon, rounded, saved, textWidth } from './gfx'
import { icon, label, metal, transportGlyph, triangle } from './metalwork'
import { lcdGrid } from './display'
import { alias } from './skin/art'
import { skinFont, type Surface } from './surface'
import { app } from './state'
import { inks, legible, shine, skin, theme, type ArtMatch } from './theme'
import { micro, TickerLine } from './type'

export const footerHeight = 41

// Shared tray, key sockets and LCD for the player windows and dialogs.
export class Footer {
  readonly left: R
  readonly actions: R
  constructor(w: number, h: number, leftWidth = 162) {
    this.left = rect(5, h - footerHeight + 5, leftWidth, 30)
    const start = this.left.maxX + 5
    this.actions = rect(start, this.left.y, w - start - 19, this.left.h)
  }
  draw() {
    for (const tray of [this.left, this.actions]) hardware('linkTray', tray, { radius: 11 })
  }
  leadingKey(width: number) {
    return rect(this.left.x + 6, this.left.y + 5, width, 20.5)
  }
  display(width: number) {
    const key = this.leadingKey(width)
    return rect(key.maxX + 3.5, key.y, this.left.maxX - key.maxX - 9.5, key.h)
  }
}

export function footerBank(
  view: Surface, bank: R, keys: [string, string, number][], how: { symbolsOnly?: boolean; enabled?: (id: string) => boolean } = {},
) {
  hardware('linkSocket', bank, { radius: 6.5 })
  const faces = bank.inset(2.05)
  const unit = (faces.w - (keys.length - 1)) / keys.reduce((sum, key) => sum + key[2], 0)
  let x = faces.x
  for (const [id, title, width] of keys) {
    const face = rect(x, faces.y, width * unit, faces.h)
    footerKey(view, id, how.symbolsOnly ? '' : title, face, how.enabled?.(id) ?? true)
    x = face.maxX + 1
  }
}

export function footerTrim(from: number, to: number, midY: number) {
  if (to - from > 29) hardware('trim', rect(from + 7, midY - 3, to - from - 14.5, 6))
}

export function footerDisplay(lcd: R, text: string, id = 'footer') {
  if (lcd.w < 24 || lcd.h <= 5) return
  const art = hardware('searchBezel', lcd, { id, radius: 6, state: () => ({ text }) })
  if (art === 'own' && theme.isScripted('miniDisplay', id)) return
  const inner = lcd.inset(2.5)
  const glass = rounded(inner, 3.5)
  if (art === 'none') metal(glass, [0x0f234e, 0x304f8d, 0x0a2050], 'display')
  glass.clipped(() => {
    if (art === 'none') lcdGrid(inner, 1)
    const legend = new TickerLine(text, true, { role: 'display' })
    if (legend.width <= inner.w - 2.5) legend.draw(lcd.midX - legend.width / 2, lcd.midY, inks.lcd)
    else micro(text, inner.inset(2.5, 1), inks.lcd)
  })
}

export function footerSocket(view: Surface, id: string, title: string, r: R, active = false) {
  hardware('linkSocket', r, { radius: 6.5 })
  footerKey(view, id, title, r.inset(2.05), true, active)
}

export function footerKey(view: Surface, id: string, title: string, face: R, enabled = true, active = false) {
  const menu = id === 'libraryMenu' || id === 'Manage'
  const down = view.pressed === id || (app.popup.owner === view && app.popup.title === id)
  const hot = enabled && view.hover === id
  const state = () => ({ text: title, menu })
  let art: ArtMatch = 'none'
  if (enabled) {
    art = hardware('linkCap', face, { id, radius: 4, down, on: active, hot, sunk: active, state })
    view.hit(id, face.inset(-0.5, -3.5))
  } else {
    const own = theme.hasArt('cap.' + alias(id)) && !theme.isScripted('cap', id)
    saved(() => {
      if (own) cg.globalAlpha = 0.5
      art = hardware('linkCap', face, { id, radius: 4, off: true, state })
    })
  }
  if (art === 'own') return
  const ink = enabled
    ? legible(skin(hot || active ? 0x123e89 : 0x080e1b, 'keyInk'), skin(0xe9edf5, 'key'))
    : inks.key.alpha(0.52)
  const size = Math.min(11.5, face.h * 0.7)
  const font = skinFont('buttons', size)
  const width = Math.ceil(textWidth(title, font))
  const plain = id === 'any' || id === 'find' || id.startsWith('Smart:')
  const hasIcon = !plain && face.w >= width + (menu ? 34 : 19)
  const extra = (hasIcon ? (title ? 14.5 : 9.5) : 0) + (menu ? 11 : 0)
  const y = face.midY + (down || active ? 0.6 : 0)
  if (hasIcon) {
    const place = pt(face.midX - (width + extra) / 2 + 5, y)
    if (['play', 'pause', 'playSelection'].includes(id)) {
      symbol(id, place.x, y, ink, enabled)
    } else {
      icon(id.startsWith('link:') ? 'external' : id, place, 12, { down, on: active, hot, off: !enabled, ink }, () =>
        symbol(id, place.x, y, ink, enabled))
    }
  }
  label(title, rect(face.x + (hasIcon ? 14.5 : 0), y - 8, face.w - extra, 15.5), size, ink, { center: true, font })
  if (menu) {
    const place = pt(face.midX + (width + extra) / 2 - 2.5, y + 0.3)
    icon('menuButton', place, 8, { down, hot, ink }, () => triangle(place, 3.5, 6, pt(0, 1), ink))
  }
}

function symbol(id: string, x: number, y: number, ink: Color, enabled: boolean) {
  const p = pt(x, y)
  switch (id.startsWith('link:') ? 'external' : id) {
    case 'accept':
      line(x - 4.8, y - 0.5, x - 1.2, y + 3.25, ink, 2)
      line(x - 1.2, y + 3.25, x + 4.8, y - 4.3, ink, 2)
      break
    case 'secondary':
      line(x - 3.6, y - 3.6, x + 3.6, y + 3.6, ink, 1.75)
      line(x - 3.6, y + 3.6, x + 3.6, y - 3.6, ink, 1.75)
      break
    case 'Sel':
      for (const d of [-3.6, 0, 3.6]) {
        fill(rect(x - 4.8, y + d - 0.7, 1.5, 1.45), ink)
        fill(rect(x - 1.8, y + d - 0.7, 6.6, 1.45), ink)
      }
      break
    case 'Misc':
      for (let n = 0; n < 8; n++) {
        const angle = (n * Math.PI) / 4
        fill(rect(x + 4.2 * Math.cos(angle) - 0.85, y + 4.2 * Math.sin(angle) - 0.85, 1.7, 1.7), ink)
      }
      rounded(rect(x - 2.4, y - 2.4, 4.8, 4.8), 2.4).edge(ink, 1.45)
      break
    case 'libraryMenu':
    case 'Manage':
    case 'newFolder':
      rounded(rect(x - 4.8, y - 3, 9.6, 6.6), 0.8).edge(ink, 1)
      fill(rect(x - 4.8, y - 4.8, 4.8, 1.8), ink)
      line(x - 3.6, y - 0.7, x + 3.6, y - 0.7, ink, 0.8)
      break
    case 'normalVideo':
    case 'doubleVideo': {
      const r = rect(x - 5.15, y - 3.85, 10.3, 7.7)
      rounded(r, 0.95).edge(ink, 1)
      fill(id === 'normalVideo' ? rect(x - 3.35, y - 0.6, 4.3, 2.9) : r.inset(1.75), ink)
      break
    }
    case 'fullscreen':
      for (const [dx, dy] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
        const cx = x + dx * 4.6
        const cy = y + dy * 3.8
        line(cx, cy, cx - dx * 3, cy, ink, 1.2)
        line(cx, cy, cx, cy - dy * 3, ink, 1.2)
      }
      break
    case 'external':
      new Path()
        .move(x - 0.6, y - 3.1).line(x - 4.8, y - 3.1).line(x - 4.8, y + 4.55).line(x + 3.25, y + 4.55)
        .line(x + 3.25, y + 0.5).edge(ink, 1)
      line(x - 1.2, y + 1.2, x + 4.45, y - 4.45, ink, 1.55)
      line(x + 0.95, y - 4.45, x + 4.45, y - 4.45, ink, 1.45)
      line(x + 4.45, y - 4.45, x + 4.45, y - 0.95, ink, 1.45)
      break
    case 'pause':
    case 'play':
      transportGlyph(id, p, { compact: true, active: true })
      break
    case 'playSelection':
      if (enabled) transportGlyph('play', p, { compact: true, active: true })
      else icon('play', p, 12, { off: true, ink }, () => triangle(p, 8.4, 9.6, pt(1, 0), ink))
      break
    case 'enqueue':
    case 'remove':
    case 'Add':
    case 'Rem':
      rounded(rect(x - 4.55, y - 4.55, 9.1, 9.1), 2.2).paint(ink)
      fill(rect(x - 3.1, y - 0.65, 6.25, 1.3), shine('key'))
      if (id === 'enqueue' || id === 'Add') fill(rect(x - 0.65, y - 3.1, 1.3, 6.25), shine('key'))
      break
    case 'bookmark':
      polygon([[x - 3.6, y - 4.8], [x + 3.6, y - 4.8], [x + 3.6, y + 4.8], [x, y + 2.15], [x - 3.6, y + 4.8]]).paint(ink)
      fill(rect(x - 2.4, y - 3, 4.8, 1), shine('key'))
      break
    case 'edit':
      line(x - 2.5, y + 2.5, x + 2.65, y - 2.65, ink, 3.1)
      line(x + 3.7, y - 4.55, x + 4.7, y - 3.6, ink, 1.45)
      fill(rect(x - 4.8, y + 3.6, 1.2, 1.2), ink)
      break
    case 'reload':
      cg.beginPath()
      cg.arc(x, y, 3.95, (25 * Math.PI) / 180, (309 * Math.PI) / 180)
      cg.strokeStyle = ink.css
      cg.lineWidth = 1.45
      cg.lineCap = 'round'
      cg.stroke()
      triangle(pt(x + 3.6, y - 3.1), 3.95, 4.8, pt(0.6, 0.8), ink)
      break
    case 'filter':
      polygon([
        [x - 5.4, y - 4.2], [x + 5.4, y - 4.2], [x + 1.2, y + 0.6], [x + 1.2, y + 3.6], [x - 1.2, y + 4.8], [x - 1.2, y + 0.6],
      ]).paint(ink)
  }
}
