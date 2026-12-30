import { cg, drawText, lineHeight, saved, shrunk, snapped, textWidth, type Color, type Font } from '../gfx'
import { rect, type Size } from '../geometry'
import { theme } from '../theme'
import { SkinError } from './art'

export type FontRole = 'text' | 'list' | 'menu' | 'buttons' | 'title' | 'clock' | 'display'

// Letters cut from one picture, the way classic skins store them.
export class SkinGlyphs {
  private cells = new Map<string, [number, number]>()
  private made = new Map<string, HTMLCanvasElement>()

  constructor(
    private readonly sheet: ImageBitmap,
    rows: string[],
    readonly cell: Size,
    private readonly spacing: number,
    private readonly widths: Map<string, number>,
    readonly height: number | null,
    private readonly tint: boolean,
  ) {
    rows.forEach((row, y) =>
      [...row].forEach((c, x) => {
        if (!this.cells.has(c)) this.cells.set(c, [x * cell.w, y * cell.h])
      }),
    )
  }
  private advance(c: string) {
    return (this.widths.get(c) ?? this.cell.w) + this.spacing
  }
  width(text: string) {
    return Math.max(0, [...text].reduce((sum, c) => sum + this.advance(c), 0) - this.spacing)
  }
  private glyph(letter: string, ink: Color, width: number, height: number) {
    const c = [letter, letter.toUpperCase(), letter.toLowerCase()].find(c => this.cells.has(c))
    if (!c) return null
    const key = `${c} ${width} ${height} ${this.tint ? ink.css : ''}`
    const known = this.made.get(key)
    if (known) return known
    const [x, y] = this.cells.get(c)!
    const w = Math.min(this.cell.w, this.sheet.width - x)
    const h = Math.min(this.cell.h, this.sheet.height - y)
    if (w <= 0 || h <= 0) return null
    const glyph = shrunk(this.sheet, x, y, w, h, width, height)
    if (this.tint) {
      const context = glyph.getContext('2d')!
      context.globalCompositeOperation = 'source-in'
      context.fillStyle = ink.css
      context.fillRect(0, 0, glyph.width, glyph.height)
    }
    if (this.made.size > 600) this.made.clear()
    this.made.set(key, glyph)
    return glyph
  }
  draw(text: string, x: number, y: number, scale: number, ink: Color) {
    const m = cg.getTransform()
    const zoom = scale * Math.hypot(m.a, m.b)
    saved(() => {
      cg.imageSmoothingEnabled = false
      const start = snapped(rect(x, y, this.cell.w * scale, this.cell.h * scale))
      cg.translate(start.x, start.y)
      cg.scale(scale, scale)
      let at = 0
      for (const c of text) {
        const glyph = this.glyph(c, ink, this.cell.w * zoom, this.cell.h * zoom)
        if (glyph) {
          const r = snapped(rect(at, 0, this.cell.w, this.cell.h))
          cg.drawImage(glyph, r.x, r.y, r.w, r.h)
        }
        at += this.advance(c)
      }
    })
  }
}

export type SkinFont = { family: string; scale: number } | SkinGlyphs

let count = 0

export async function loadLetters(data: ArrayBuffer, scale: number): Promise<SkinFont> {
  const family = `skin${++count}`
  try {
    document.fonts.add(await new FontFace(family, data).load())
  } catch {
    throw new SkinError('is not a readable font')
  }
  return { family, scale }
}

export function sized(font: SkinFont | null | undefined, size: number): Font | null {
  return font && !(font instanceof SkinGlyphs)
    ? { family: `${font.family}, Arial, sans-serif`, size: size * font.scale }
    : null
}

export function face(role: FontRole): SkinFont | null {
  const { fonts } = theme.content
  return fonts.get(role) ?? (['list', 'menu', 'buttons'].includes(role) ? (fonts.get('text') ?? null) : null)
}
export const fontFor = (role: FontRole, size: number) => sized(face(role), size)

// A wide typeface shrinks to stay inside a control made for the standard one.
export function fitted(text: string, role: FontRole, size: number, room: number) {
  const font = fontFor(role, size)
  if (!font) return undefined
  const width = Math.ceil(textWidth(text, font)) + 1
  return (width > room ? fontFor(role, Math.max(4, (size * room) / width)) : font) ?? undefined
}

// One line in a skin's own typeface, measured once.
export class SkinLine {
  readonly width: number
  private readonly size: number
  private readonly scale: number

  constructor(
    readonly text: string,
    readonly font: SkinFont,
    size: number,
    height: number,
  ) {
    if (font instanceof SkinGlyphs) {
      this.scale = (font.height ?? height) / font.cell.h
      this.size = font.cell.h * this.scale
      this.width = font.width(text) * this.scale
    } else {
      this.scale = 1
      this.size = size
      this.width = Math.ceil(textWidth(text, sized(font, size)!))
    }
  }
  draw(x: number, midY: number, ink: Color) {
    if (this.font instanceof SkinGlyphs) {
      this.font.draw(this.text, x, midY - this.size / 2, this.scale, ink)
    } else {
      const font = sized(this.font, this.size)!
      drawText(this.text, x, midY - lineHeight(font).height / 2, font, ink)
    }
  }
}
