import {
  cg, Color, drawLabel, fill, isVisible, line, Path, polygon, ramp, rounded,
  arial, arialBold, type Font,
} from './gfx'
import { pt, rect, type P, type R } from './geometry'
import { hardware } from './hardware'
import { app } from './state'
import { inks, shine, skin, theme, type ArtMatch, type SkinPart, type State } from './theme'
import { fontFor, type FontRole } from './skin/font'

export const metal = (path: Path, colors: number[], part: SkinPart = 'body', angle = 90) =>
  path.gradient(colors.map(c => skin(c, part)), angle)

export function gradient(r: R, first: number, last: number, part: SkinPart = 'body') {
  cg.fillStyle = ramp(r, [skin(first, part), skin(last, part)])
  cg.fillRect(r.x, r.y, r.w, r.h)
}

// Built-in corners are designed around a window radius of 9.1.
export const corner = (radius: number) => Math.max(0, radius + (theme.content.corners ?? 9.1) - 9.1)

interface Lettering {
  center?: boolean
  bold?: boolean
  font?: Font
  role?: FontRole
  as?: string
  on?: boolean
}

export function label(text: string, r: R, size = 11, color: Color = new Color(0, 0, 0), how: Lettering = {}) {
  if (how.as) {
    caption(how.as, text, r, { on: how.on, ink: color, size, center: how.center }, () =>
      label(text, r, size, color, { ...how, as: undefined }),
    )
    return
  }
  if (!isVisible(r.inset(-4))) return
  const font = how.font ?? fontFor(how.role ?? 'text', size) ?? (how.bold ? arialBold(size) : arial(size))
  drawLabel(text, r, font, color, !!how.center)
}

export function caption(
  id: string, text: string, r: R, how: { on?: boolean; ink: Color; size: number; center?: boolean }, standard: () => void,
) {
  const state = () => ({ text, size: how.size, align: how.center ? 'center' : 'left' })
  if (theme.paint('label', id, r, { on: how.on, ink: how.ink, state }) !== 'own') standard()
}

export function ornament(
  family: string, id: string | null, r: R, how: { on?: boolean; colors?: SkinPart[]; state?: () => State },
  standard: () => void,
) {
  if (theme.keepsStandard(theme.paint(family, id, r, how), family, id)) standard()
}

interface Touch {
  down?: boolean
  on?: boolean
  hot?: boolean
  off?: boolean
  ink?: Color
}

export function icon(id: string, center: P, size: number, touch: Touch, standard: () => void) {
  const r = rect(center.x - size / 2, center.y - size / 2, size, size)
  if (theme.paint('icon', id, r, { ...touch, ink: touch.ink ?? inks.key }) !== 'own') standard()
}

const caseTop = [0xe6eaf2, 0xcbd2df, 0xbac2d1, 0xb1baca, 0x9ca7ba, 0x919cb1]
const transportRoll = [0xa3adbf, 0xb6bdcd, 0x9da6b8, 0x7d879a, 0x636e82, 0x566075, 0x738095, 0xa2aabb]
const caseRoll = [0x9ca8bc, 0xb1bbce, 0xc8d1e1, 0xe0e5ef, 0xd6ddea, 0xc3ccdc, 0xafb9cc, 0x949eb2]

// A single vertical reflection runs through the frame, dividers and controls.
// Stretch the upper face on resize, keeping the bottom roll aligned with the keys.
export function caseMetal(r: R, controlHeight: number, transport = false) {
  if (r.h <= 0) return
  const roll = Math.min(controlHeight / r.h, 0.55)
  const face = 1 - roll
  const lower = transport ? transportRoll : caseRoll
  const stops = [0, face * 0.14, face * 0.37, face * 0.65, face * 0.87, face]
  lower.forEach((_, i) => stops.push(face + (roll * (i + 1)) / lower.length))
  cg.fillStyle = ramp(r, [...caseTop, ...lower].map(c => skin(c)), 90, stops)
  cg.fillRect(r.x, r.y, r.w, r.h)
}

export const recess = (r: R, radius: number) => hardware('socket', r, { radius })

export function metalKey(
  r: R, id: string | null, how: Touch & { family?: string; sunk?: boolean; radius?: number; state?: () => State } = {},
): ArtMatch {
  return hardware('key', r, { radius: 24, ...how, id })
}

export const lamp = (center: P, on: boolean) =>
  hardware(on ? 'ledOn' : 'ledOff', rect(center.x - 4.3, center.y - 4.3, 8.65, 8.65))

export const thumb = (r: R, id: string, down: boolean) => hardware('slider', r, { id, down })

export function groove(r: R, id: string, fillTo?: number) {
  const art = hardware('channel', r, { id })
  if (art === 'own') return
  const well = r.inset(1, 1.5)
  if (art === 'none') metal(rounded(well, 3.5), [0x121727, 0x394259, 0x9fa9bb])
  if (fillTo === undefined) return
  const width = Math.min(well.w, fillTo - well.x)
  if (width > 0) metal(rounded(rect(well.x, well.y, width, well.h), 2.5), [0x071945, 0x315694, 0x819ad0], 'progress')
}

export function grip(r: R) {
  if (theme.paint('grip', null, r, { colors: ['body'] }) !== 'none') return
  for (let i = 0; i < 4; i++) {
    const d = i * 3.7 + 2.5
    if (d >= Math.min(r.w, r.h) - 2.5) break
    const x = r.x + d
    const y = r.y + d
    line(x, r.maxY - 2.5, r.maxX - 2.5, y, shine(), 1.6)
    line(x, r.maxY - 3.25, r.maxX - 3.25, y, skin(0x3d485e), 0.72)
  }
}

export function checkMark(r: R, ink: Color) {
  new Path()
    .move(r.x + 2.4, r.midY)
    .line(r.midX - 1.2, r.midY + 2.65)
    .line(r.maxX - 2.15, r.midY - 2.9)
    .edge(ink, 1.7)
}

export function triangle(center: P, width: number, height: number, direction: P, ink: Color) {
  const point = (x: number, y: number): [number, number] => [
    center.x + x * direction.x - y * direction.y,
    center.y + x * direction.y + y * direction.x,
  ]
  polygon([point(-width / 2, -height / 2), point(width / 2, 0), point(-width / 2, height / 2)]).paint(ink)
}

export const directions: Record<string, P> = { up: pt(0, -1), down: pt(0, 1), left: pt(-1, 0), right: pt(1, 0) }

export function transportGlyph(
  id: string, center: P, how: { compact?: boolean; active: boolean; down?: boolean; hot?: boolean },
) {
  if (id === 'playPause') id = app.isStarted ? 'pause' : 'play'
  const ink = how.active ? skin(0x4488e0, 'active') : inks.key
  icon(id, center, how.compact ? 12 : 15, { down: how.down, on: how.active, hot: how.hot, ink }, () => {
    const scale = how.compact ? 0.78 : 1
    const point = (u: number, v: number): [number, number] => [center.x + u * scale, center.y + v * scale]
    const block = (u: number, v: number, w: number, h: number) => rect(...point(u, v), w * scale, h * scale)
    const shape = new Path()
    if (id === 'play') shape.add(polygon([point(-4.3, -5.8), point(6.85, 0), point(-4.3, 5.8)]))
    else if (id === 'pause') for (const dx of [-3, 0.5]) shape.rect(block(dx, -5, 2.5, 10))
    else if (id === 'stop') shape.rect(block(-4, -5, 8, 10))
    else {
      const way = id === 'previous' ? -1 : 1
      for (const u of [-5.4, 0.6]) {
        shape.add(polygon([point(u * way, -4.7), point((u + 4.9) * way, 0), point(u * way, 4.7)]))
      }
    }
    if (how.active) {
      metal(shape, [0x78b8ff, 0x4488e0, 0x2356ad, 0x4c7dc7], 'active')
      shape.edge(skin(0x143879, 'active'), 0.75 * scale)
    } else {
      shape.paint(inks.key)
    }
  })
}

export function speaker(center: P, muted: boolean, down = false, hot = false) {
  icon('mute', center, 14, { down, on: muted, hot }, () => {
    const { x, y } = center
    const ink = inks.key
    polygon([
      [x - 5.4, y - 1.8], [x - 3.1, y - 1.8], [x - 0.65, y - 4.6], [x - 0.65, y + 4.6], [x - 3.1, y + 1.8],
      [x - 5.4, y + 1.8],
    ]).paint(ink)
    for (const d of [-1.2, 1.2]) line(x + 1.15, y + 1.85 * d, x + 2.75, y + 3.2 * d, ink, 0.85)
    line(x + 1.8, y, x + 5, y, ink, 0.92)
    if (muted) {
      line(x - 5.5, y + 5.5, x + 5.5, y - 5.5, shine('key'), 2.75)
      line(x - 5.5, y + 5.5, x + 5.5, y - 5.5, ink, 1.5)
    }
  })
}

export function repeatGlyph(center: P, ink: Color, single: boolean, touch: Touch = {}) {
  icon(single ? 'repeatOne' : 'repeat', center, 16, { ...touch, ink }, () => {
    const { x, y } = center
    new Path()
      .move(x - 2.95, y + 2.4)
      .line(x - 4.8, y + 2.4)
      .curve(x - 6.6, y + 0.6, x - 6, y + 2.4, x - 6.6, y + 1.8)
      .line(x - 6.6, y - 1.8)
      .curve(x - 4.8, y - 3.6, x - 6.6, y - 3, x - 6, y - 3.6)
      .line(x + 4.8, y - 3.6)
      .curve(x + 6.6, y - 1.8, x + 6, y - 3.6, x + 6.6, y - 3)
      .line(x + 6.6, y + 0.6)
      .curve(x + 4.8, y + 2.4, x + 6.6, y + 1.8, x + 6, y + 2.4)
      .line(x + (single ? 2.15 : 1.2), y + 2.4)
      .edge(ink, 0.96)
    if (single) {
      line(x + 0.4, y - 0.35, x + 0.4, y + 1.25, ink, 1.25)
      triangle(pt(x + 0.4, y - 1.2), 3.25, 6, pt(0, -1), ink)
    } else {
      triangle(pt(x + 0.5, y + 2.4), 3.6, 6, pt(-1, 0), ink)
    }
  })
}

// Winamp Modern's shuffle emblem uses three staggered numbers and a curved arrow.
export function shuffleGlyph(center: P, ink: Color, touch: Touch = {}) {
  icon('shuffle', center, 16, { ...touch, ink }, () => {
    const { x, y } = center
    new Path()
      .move(x - 6.65, y - 2)
      .line(x - 5.35, y - 2.6)
      .line(x - 5.35, y + 2.35)
      .move(x - 1.8, y + 0.4)
      .curve(x + 0.65, y + 2, x - 0.8, y - 0.8, x + 1.8, y + 0.05)
      .line(x - 1.85, y + 4.4)
      .line(x + 1.1, y + 4.4)
      .move(x + 3.95, y - 1.3)
      .curve(x + 4.75, y + 1.05, x + 7.2, y - 2.25, x + 7.3, y + 0.65)
      .curve(x + 3.8, y + 3.45, x + 7.6, y + 0.9, x + 7, y + 4.4)
      .edge(ink, 0.86)
    new Path()
      .move(x - 3.1, y - 3.7)
      .curve(x + 2.35, y - 4.45, x - 1.9, y - 5.35, x + 0.9, y - 5.5)
      .edge(ink, 0.8)
    polygon([[x + 3.5, y - 6.05], [x + 3.4, y - 2.6], [x + 0.4, y - 3.5]]).paint(ink)
  })
}

export function windowSymbol(id: string, x: number, y: number, ink: Color) {
  if (id === 'system') {
    for (const d of [-1.2, 1.2]) {
      new Path()
        .move(x, y - 2.55 * d)
        .line(x, y - 1.2 * d)
        .line(x + 1.7 * d, y + 0.5 * d)
        .line(x + 3 * d, y + 0.5 * d)
        .edge(ink, 1)
    }
  } else if (id === 'minimize') {
    fill(rect(x - 3, y + 1, 6, 2), ink)
  } else if (id === 'shade') {
    fill(rect(x - 3, y - 1, 6, 1.5), ink)
    fill(rect(x - 2, y - 3.5, 4, 1), ink)
  } else {
    line(x - 2.7, y - 3.1, x + 2.7, y + 3.1, ink, 1.5)
    line(x - 2.7, y + 3.1, x + 2.7, y - 3.1, ink, 1.5)
  }
}

export function starPath(center: P, radius: number) {
  return polygon(
    Array.from({ length: 10 }, (_, i): [number, number] => {
      const reach = i % 2 ? radius * 0.42 : radius
      const angle = (i * Math.PI) / 5 - Math.PI / 2
      return [center.x + Math.cos(angle) * reach, center.y + Math.sin(angle) * reach]
    }),
  )
}

export function star(center: P, radius: number, on: boolean, ink: Color, dim: number) {
  const r = rect(center.x - radius - 1, center.y - radius - 1, 2 * radius + 2, 2 * radius + 2)
  const art = theme.paint('star', null, r, { on, ink })
  if (theme.keepsStandard(art, 'star')) starPath(center, radius).paint(on ? ink : ink.alpha(dim))
}

