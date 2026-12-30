import { lcdGrid } from './display'
import { pt, rect, type R } from './geometry'
import { cg, line, Path, rounded, type Color } from './gfx'
import { hardware } from './hardware'
import { icon, label, metal, ornament } from './metalwork'
import type { MusicFilter } from './online'
import { skinFont, type Surface } from './surface'
import { inks, legible, skin, theme } from './theme'
import { TickerLine } from './type'

const padding = 8.5
const editorInset = 2.5
const modeInset = 5
const dividerWidth = 2.5
const lensWidth = 12
const clearWidth = 8.5
const kinds: MusicFilter[] = ['Songs', 'Videos']
const modes = () => kinds.map(kind => [kind, new TickerLine(kind, true)] as const)

export function drawGlass(bounds: R, id = 'field') {
  if (hardware('searchBezel', bounds, { id, radius: 8 }) !== 'none') return
  const inner = bounds.inset(2.5)
  const glass = rounded(inner, 5.3)
  metal(glass, [0x142851, 0x385998, 0x294980, 0x18376b, 0x0b2050, 0x1a3971], 'display')
  glass.clipped(() => lcdGrid(inner, 1))
}

export function magnifier(r: R, ink: Color, hot = false) {
  const { x, y } = pt(r.x + padding + lensWidth / 2, r.midY)
  icon('search', pt(x, y), 13, { hot, ink }, () => {
    cg.beginPath()
    cg.arc(x - 1.5, y - 1.5, 3.65, 0, 7)
    cg.moveTo(x + 1, y + 1)
    cg.lineTo(x + 5, y + 5)
    cg.strokeStyle = ink.css
    cg.lineWidth = 1.6
    cg.stroke()
  })
}

// The search display sits in the metal above the results.
export class SearchBar {
  readonly submit: R
  readonly field: R
  readonly clear: R
  readonly showsModes: boolean
  constructor(readonly bounds: R, readonly prompt: string, wantsModes: boolean, private readonly inset = false) {
    const width = modes().reduce((sum, [, title]) => sum + title.width + 2 * padding, 0)
    this.showsModes = wantsModes && bounds.w > width + 108
    const y = bounds.midY - 11
    const start = this.showsModes ? modeInset + width + dividerWidth : 3.5
    const extra = 2 * padding - editorInset
    this.submit = rect(bounds.x + start, y, lensWidth + extra, 20.5)
    const clearKey = clearWidth + extra
    this.clear = rect(bounds.maxX - 3.5 - clearKey, y, clearKey, 20.5)
    this.field = rect(this.submit.maxX - 1, y + 1, Math.max(5, this.clear.x - this.submit.maxX + 2.5), 18)
  }
  static above(left: number, width: number, prompt: string, wantsModes: boolean) {
    const x = Math.round(Math.max(139, left - 1))
    return new SearchBar(rect(x, 22, Math.max(0, width - 7 - x), 23), prompt, wantsModes, true)
  }
  get editor() {
    return this.field.inset(1)
  }
  get text() {
    return this.editor.inset(editorInset, 0)
  }
  draw(view: Surface, filter: MusicFilter, value: string) {
    if (this.inset) this.drawInset(view)
    drawGlass(this.bounds, 'search')
    if (this.showsModes) this.drawModes(view, filter)
    const ink = (id: string) =>
      inks.lcd.alpha(view.pressed === id ? 0.6 : view.hover === id ? 1 : 0.92)
    magnifier(this.submit, ink('searchSubmit'), view.hover === 'searchSubmit')
    view.hit('searchSubmit', this.submit)
    if (!value) {
      const { text } = this
      label(text.w < 108 ? 'Search' : this.prompt, text, 13, inks.lcd.alpha(0.9), { font: skinFont('text', 13), as: 'search' })
      return
    }
    const stroke = ink('searchClear')
    const center = pt(this.clear.maxX - padding - clearWidth / 2, this.clear.midY)
    icon('clear', center, 11, { hot: view.hover === 'searchClear', ink: stroke }, () => {
      for (const dx of [-3.25, 3.25]) line(center.x - dx, center.y - 3.25, center.x + dx, center.y + 3.25, stroke, 1.75)
    })
    view.hit('searchClear', this.clear)
  }
  private drawInset(view: Surface) {
    const { bounds } = this
    const area = rect(bounds.x - 18, 38.5, view.w - bounds.x + 17, 8)
    if (theme.paint('searchLip', null, area, { colors: ['menu'] }) !== 'none') return
    // Continue the lower edge of the menu around the inset, down to the table.
    const { x } = bounds
    const lip = () => new Path()
      .move(x - 18, 41.6).curve(x + 5, 45.85, x - 7, 41.6, x - 7, 45.85).line(bounds.maxX - 3.5, 45.85)
      .curve(view.w - 1, 41.6, bounds.maxX + 1, 45.85, bounds.maxX + 2.5, 41.6)
    metal(lip().line(view.w - 1, 38.5).line(x - 18, 38.5).close(), [0xfafafc, 0xffffff, 0xc6cddc, 0x939bae], 'menu')
    lip().edge(skin(0x32394c), 0.75)
  }
  private drawModes(view: Surface, filter: MusicFilter) {
    const { submit } = this
    let left = this.bounds.x + modeInset
    for (const [kind, title] of modes()) {
      const key = rect(left, submit.y, title.width + 2 * padding, 20.5)
      left = key.maxX
      const id = 'music:' + kind
      const on = kind === filter
      const down = view.pressed === id
      const hot = view.hover === id
      view.hit(id, key)
      const art = theme.paint('segment', kind.toLowerCase(), key, {
        down, on, hot, colors: ['key', 'keyInk', 'digits'], ink: inks.lcd, state: () => ({ text: kind }),
      })
      if (art === 'own') continue
      if (art === 'none' && (on || down)) {
        metal(rounded(key.inset(1, 3.5), 1.9), down ? [0x749bde, 0xbdd9ff] : [0xf7fcff, 0xdceaff, 0xbad5ff], 'key')
      }
      const ink = on || down
        ? legible(skin(0x122d62, 'keyInk'), skin(0xdceaff, 'key'))
        : hot ? inks.lcd : inks.lcd.alpha(0.86)
      title.draw(key.x + padding, key.midY, ink)
    }
    const seam = submit.x - dividerWidth / 2
    ornament('segmentLine', null, rect(seam - 1, submit.y + 2.5, 2, submit.h - 5), { colors: ['display'] }, () => {
      line(seam - 0.5, submit.y + 3, seam - 0.5, submit.maxY - 3, skin(0x091d42), 0.85)
      line(seam + 0.4, submit.y + 3, seam + 0.4, submit.maxY - 3, skin(0x6a90cb), 0.65)
    })
  }
}
