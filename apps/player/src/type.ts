import { cg, drawText, isVisible, lineHeight, polygon, saved, system, textWidth, white, Path, type Color } from './gfx'
import { rect, type R } from './geometry'
import { caption, label } from './metalwork'
import { face, fitted, SkinLine, type FontRole, type SkinFont } from './skin/font'
import { inks } from './theme'

// Winamp Modern's menu face: capitals are nine cells tall, with two more for descenders.
// The column masks describe vertical strokes, with the low bit at the top.
const menuLetters: Record<string, number[]> = {
  F: [511, 17, 17, 17, 1], P: [511, 17, 17, 17, 17, 14], O: [254, 257, 257, 257, 257, 254],
  V: [3, 28, 96, 384, 96, 28, 3], H: [511, 16, 16, 16, 16, 511], S: [142, 273, 273, 273, 273, 226],
  a: [192, 296, 296, 296, 496], e: [240, 296, 296, 296, 176], i: [505], l: [511], n: [504, 16, 8, 8, 496],
  o: [240, 264, 264, 264, 240], p: [2040, 264, 264, 264, 240], r: [504, 16, 8, 8], s: [144, 296, 328, 144],
  t: [254, 264], w: [120, 384, 96, 24, 96, 384, 120], y: [1024, 1144, 896, 128, 120],
}

// Digits give the cell columns for each row, two cells apart.
const mainRows: Record<string, string> = {
  A: '35 17 1357 17 17', B: '135 15 1357 17 1357', C: '357 1 1 1 357', D: '135 17 17 17 135', E: '1357 1 135 1 1357',
  F: '1357 1 135 1 1', G: '357 1 157 17 357', H: '17 17 1357 17 17', I: '246 4 4 4 246', J: '57 7 7 17 35',
  K: '17 15 135 17 17', L: '1 1 1 1 1357', M: '17 1357 147 17 17', N: '17 137 157 17 17', O: '35 17 17 17 35',
  P: '135 17 135 1 1', Q: '35 17 17 157 357', R: '135 17 135 17 17', S: '35 - 35 - 35', T: '1357 4 4 4 4',
  U: '17 17 17 17 35', V: '17 17 17 35 4', W: '147 147 147 147 357', X: '17 35 4 35 17', Y: '17 17 35 4 4',
  Z: '1357 5 4 3 1357', '0': '35 17 17 17 35', '1': '35 5 5 5 5', '2': '35 - 35 1 1357', '3': '135 7 35 7 135',
  '4': '17 17 1357 7 7', '5': '1357 1 135 - 135', '6': '357 1 1357 17 35', '7': '1357 17 5 5 5', '8': '35 - 35 - 35',
  '9': '35 17 1357 7 135', ' ': '', '-': '- - 246', '(': '4 3 3 3 4', ')': '4 5 5 5 4', "'": '', '.': '- - - - 2',
  ',': '- - - - 4 4', ':': '- 4 - 4', ';': '- 4 - 4 3', '!': '4 4 4 - 4', '?': '1357 7 357 - 3', '+': '- 4 246 4',
  '=': '- 246 - 246', '/': '6 5 4 3 2', '\\': '2 3 4 5 6', '[': '35 3 3 3 35', ']': '35 5 5 5 35',
  '_': '- - - - 1357', '<': '6 4 2 4 6', '>': '2 4 6 4 2', '%': '136 135 4 357 257', '#': '35 1357 35 1357 35',
  '&': '35 15 35 157 357', '$': '35 13 35 57 35', '@': '35 17 157 15 357', '"': '25 25', '•': '- - 35',
  '*': '- 26 4 26', '|': '4 4 4 4 4', '^': '4 26', '~': '- - 35 57', 'Ä': '- 17 1357 17 17', 'Ö': '- 17 17 17 35',
  'Ü': '- 17 17 17 35',
}
// Extra rows between the normal rows form diagonals and punctuation.
const betweenRows: Record<string, string> = {
  S: '- 17 1 7 17', '0': '- - 3 5', '2': '- 17 7', '5': '- - - 7 7', '8': '- 17 17 17 17', '(': '6 - - - - 6',
  ')': '2 - - - - 2', "'": '4 4', '$': '4 - - - - 4', 'Ä': '26 35', 'Ö': '26 35', 'Ü': '26',
}
const compactColumns: Record<string, number[]> = {
  A: [126, 17, 17, 17, 126], B: [127, 73, 73, 73, 54], C: [62, 65, 65, 65, 34], D: [127, 65, 65, 65, 62],
  E: [127, 73, 73, 73, 65], F: [127, 9, 9, 9, 1], G: [62, 65, 65, 81, 50], H: [127, 8, 8, 8, 127],
  I: [0, 65, 127, 65], J: [32, 64, 64, 64, 63], K: [127, 8, 20, 34, 65], L: [127, 64, 64, 64, 64],
  M: [127, 2, 4, 2, 127], N: [127, 2, 4, 8, 127], O: [62, 65, 65, 65, 62], P: [127, 9, 9, 9, 6],
  Q: [62, 65, 81, 33, 94], R: [127, 9, 25, 41, 70], S: [38, 73, 73, 73, 50], T: [1, 1, 127, 1, 1],
  U: [63, 64, 64, 64, 63], V: [31, 32, 64, 32, 31], W: [127, 32, 16, 32, 127], X: [99, 20, 8, 20, 99],
  Y: [3, 4, 120, 4, 3], Z: [97, 81, 73, 69, 67], '0': [62, 81, 73, 69, 62], '1': [0, 66, 127, 64],
  '2': [98, 81, 73, 73, 70], '3': [34, 65, 73, 73, 54], '4': [24, 20, 18, 127, 16], '5': [39, 69, 69, 69, 57],
  '6': [62, 73, 73, 73, 50], '7': [1, 113, 9, 5, 3], '8': [54, 73, 73, 73, 54], '9': [38, 73, 73, 73, 62], ' ': [],
  '-': [0, 8, 8, 8], "'": [0, 0, 3], '(': [0, 28, 34, 65], ')': [0, 65, 34, 28], '.': [0, 0, 64], ',': [0, 128, 96],
  ':': [0, 0, 36], '!': [0, 0, 95], '?': [2, 1, 81, 9, 6], '/': [32, 16, 8, 4, 2], '+': [8, 8, 62, 8, 8],
  '•': [0, 8, 28, 8], '[': [0, 127, 65, 65], ']': [0, 65, 65, 127], '&': [54, 73, 85, 34, 80],
  '%': [35, 19, 8, 100, 98], '_': [64, 64, 64, 64, 64], '#': [20, 127, 20, 127, 20], '"': [0, 3, 0, 3],
}
// Five-cell legends used by the format badges and the playlist time display.
const microLetters: Record<string, number[]> = {
  '0': [31, 17, 31], '1': [2, 31], '2': [29, 21, 23], '3': [21, 21, 31], '4': [7, 4, 31], '5': [23, 21, 29],
  '6': [31, 21, 29], '7': [1, 1, 31], '8': [31, 21, 31], '9': [23, 21, 31], ':': [10], '/': [16, 12, 3],
  '+': [4, 14, 4], '-': [4, 4, 4], '–': [4, 4, 4], K: [31, 4, 27], B: [31, 21, 10], P: [31, 5, 7], S: [23, 21, 29],
  H: [31, 4, 31], Z: [25, 21, 19], T: [1, 31, 1], E: [31, 21, 17], R: [31, 5, 27], O: [31, 17, 31],
  M: [31, 2, 4, 2, 31], N: [31, 2, 4, 31], Q: [15, 9, 31], Y: [3, 28, 3], U: [31, 16, 31], A: [30, 5, 30],
  V: [7, 24, 7], I: [17, 31, 17], D: [31, 17, 14], C: [31, 17, 17], F: [31, 5, 1], G: [31, 17, 29],
}

// Whole Retina pixels, mirrored around the middle so that symmetric letters stay symmetric.
function positions(count: number) {
  const last = count - 1
  // An odd number of cells needs an even length, so that the middle stroke has its own pixels.
  const end = count === 3 ? 6 : last % 2 === 0 ? 2 * Math.round(last * 1.2) : Math.round(last * 2.4)
  return Array.from({ length: count }, (_, i) => {
    const near = Math.round(Math.min(i, last - i) * 2.4)
    return (2 * i === last ? end / 2 : 2 * i < last ? near : end - near) / 2
  })
}

// Strokes stay one point thick while the letter around them grows by a fifth.
function strokes(columns: number[], x: number, tall: number, path: Path) {
  if (!columns.length) return 0
  const across = positions(columns.length)
  const down = positions(tall)
  for (let i = 1; i <= 3; i++) down.push(down[tall - 1] + i + 0.5 * Math.floor(i / 2))
  const lit = (column: number, row: number) => row >= 0 && ((columns[column] ?? 0) & (1 << row)) !== 0
  columns.forEach((_, column) => {
    down.forEach((top, row) => {
      if (!lit(column, row)) return
      const left = x + across[column]
      path.rect(rect(left, top, 1, 1))
      if (lit(column, row + 1)) path.rect(rect(left, top, 1, down[row + 1] - top + 1))
      if (column + 1 >= columns.length) return
      const right = x + across[column + 1]
      if (lit(column + 1, row)) path.rect(rect(left, top, right - left + 1, 1))
      if (lit(column + 1, row + 1) && !lit(column, row + 1) && !lit(column + 1, row)) {
        const low = down[row + 1]
        path.add(
          polygon([
            [left, top], [left + 1, top], [right + 1, low], [right + 1, low + 1], [right, low + 1], [left, top + 1],
          ]),
        )
      }
      if (lit(column + 1, row - 1) && !lit(column, row - 1) && !lit(column + 1, row)) {
        const high = down[row - 1]
        path.add(
          polygon([
            [right, high], [right + 1, high], [right + 1, high + 1], [left + 1, top + 1], [left, top + 1], [left, top],
          ]),
        )
      }
    })
  })
  return across[columns.length - 1] + 1
}

const headings: Record<string, Path> = {}
for (const word of ['File', 'Play', 'Options', 'View', 'Help', 'Playlist', 'Sort']) {
  const path = new Path()
  let x = 0
  ;[...word].forEach((c, index) => {
    if (c === 'y') x -= 1
    const width = strokes(menuLetters[c], x, 9, path)
    if (index === (word === 'View' ? 1 : 0)) {
      const pad = c === 'i' ? 1 : 0
      path.rect(rect(x - pad, 12, width + 2 * pad, 1))
    }
    x += width + 1.5
  })
  headings[word] = path
}

export function heading(name: string, r: R) {
  const font = fitted(name, 'menu', 13, r.w)
  if (font) {
    label(name, r, 13, inks.menu, { center: true, font })
    return
  }
  const path = headings[name]
  if (!path) return
  saved(() => {
    cg.translate(Math.floor(r.midX - path.bounds.w / 2), r.y + 3.5)
    path.paint(inks.menu)
  })
}

export function micro(text: string, r: R, ink: Color, name?: string) {
  if (name) {
    caption(name, text, r, { ink, size: r.h, center: true }, () => micro(text, r, ink))
    return
  }
  const font = face('display')
  if (font) {
    const line = new SkinLine(text, font, r.h, r.h)
    const scale = Math.min(1, r.w / Math.max(1, line.width))
    saved(() => {
      cg.translate(r.midX - (line.width * scale) / 2, r.midY)
      cg.scale(scale, scale)
      line.draw(0, 0, ink)
    })
    return
  }
  if (!isVisible(r)) return
  const path = new Path()
  let x = 0
  for (const c of text) x += strokes(microLetters[c] ?? [0, 0], x, 5, path) + 1
  const scale = Math.min(1, r.w / Math.max(1, x - 1))
  saved(() => {
    cg.translate(Math.round(r.midX - ((x - 1) * scale) / 2), Math.round(r.midY - 3))
    cg.scale(scale, 1)
    path.paint(ink)
  })
}

// Two cells are 2.5 points, which is a whole number of Retina pixels.
const dot = (cell: number) => Math.floor(cell * 2.5) / 2
const mainFace = new Map<string, Path>()
for (const [c, pattern] of Object.entries(mainRows)) {
  const path = new Path()
  for (const [offset, lines] of [[0, pattern], [-1, betweenRows[c] ?? '']] as const) {
    lines.split(' ').filter(Boolean).forEach((columns, row) => {
      for (const x of columns.match(/\d/g) ?? []) path.rect(rect(dot(Number(x)), dot(2 * row + offset), 1.5, 1.5))
    })
  }
  mainFace.set(c, path)
}
const compactFace = new Map<string, Path>()
for (const [c, columns] of Object.entries(compactColumns)) {
  const path = new Path()
  strokes(columns, 0, 7, path)
  compactFace.set(c, path)
}
const substitutes: Record<string, string> = {
  '‘': "'", '’': "'", '“': '"', '”': '"', '–': '-', '—': '-', '−': '-', '‑': '-', '\u00a0': ' ', '\n': ' ', '\t': ' ',
}

interface Lettering {
  role?: FontRole
  font?: SkinFont | null
  size?: number | null
  height?: number
}

// A title is laid out once, even when it scrolls. Each lit cell is a vector square.
export class TickerLine {
  readonly width: number
  private readonly path = new Path()
  private readonly fallback: [number, string][] = []
  private readonly custom: SkinLine | null = null

  constructor(
    readonly title: string,
    readonly shaded: boolean,
    how: Lettering = {},
  ) {
    const font = how.font ?? (how.role ? face(how.role) : null)
    if (font) {
      const size = how.size ?? (shaded ? 11 : 14.5)
      this.custom = new SkinLine(title, font, size, how.height ?? size)
      this.width = this.custom.width
      return
    }
    const letters = shaded ? compactFace : mainFace
    let x = 0
    let run = ''
    const flush = () => {
      if (!run) return
      this.fallback.push([x, run])
      x += Math.ceil(textWidth(run, this.face))
      run = ''
    }
    for (const c of title.toUpperCase()) {
      const glyph = letters.get(substitutes[c] ?? c)
      if (glyph) {
        flush()
        this.path.add(glyph, x, 0)
        x += shaded ? 7 : 11.5
      } else {
        run += c
      }
    }
    flush()
    this.width = x
  }
  private get face() {
    return system(this.shaded ? 11 : 13)
  }
  draw(x: number, midY: number, ink: Color = white) {
    if (this.custom) {
      this.custom.draw(x, midY, ink)
      return
    }
    saved(() => {
      cg.translate(Math.round(x), Math.floor(midY - (this.shaded ? 4 : 5.5)))
      this.path.paint(ink)
    })
    for (const [offset, text] of this.fallback) {
      drawText(text, Math.round(x) + offset, midY - lineHeight(this.face).height / 2, this.face, ink)
    }
  }
}
