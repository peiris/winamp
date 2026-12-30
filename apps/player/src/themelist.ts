import { barWidth, ScrollBar } from './scrollbar'
import { clamp, pt, rect, type P } from './geometry'
import { arialBlack, arialBold, clipped, drawSpaced, fill, line, Path, textWidth, white, black } from './gfx'
import { caption, icon, label, metal, metalKey, ornament, triangle } from './metalwork'
import type { PlayerView } from './player'
import { app } from './state'
import { inks, legible, skin, theme, themes } from './theme'

const page = 4
const rowHeight = 22

export class ThemeList {
  selection = 0
  private first = 0
  private grab = 0
  private wheel = 0

  private get limit() {
    return Math.max(0, themes.length - page)
  }
  private bar(view: PlayerView) {
    return new ScrollBar(rect(view.eqLeft + 12, 200.5, 230.5, 97), page, this.limit, this.first)
  }
  contains(p: P, view: PlayerView) {
    return rect(view.eqLeft + 7, 195.5, 257, 107).contains(p)
  }
  select(index: number) {
    this.selection = clamp(index, 0, themes.length - 1)
    this.first = Math.min(this.selection, Math.max(this.first, this.selection - page + 1))
  }
  private move(index: number) {
    this.select(index)
    void app.selectTheme(themes[this.selection])
  }
  click(id: string) {
    const current = app.themeIndex
    switch (id) {
      case 'up':
        this.first = Math.max(0, this.first - 1)
        break
      case 'down':
        this.first = Math.min(this.limit, this.first + 1)
        break
      case 'scroll':
      case 'thumb':
        break
      case 'themeSwitch':
        this.move(this.selection)
        break
      case 'themePrevious':
      case 'themeNext':
        this.move((current + (id === 'themeNext' ? 1 : -1) + themes.length) % themes.length)
        break
      default: {
        const index = /^theme(\d+)$/.exec(id)
        if (!index) return false
        this.move(Number(index[1]))
      }
    }
    return true
  }
  key(code: string) {
    const steps: Record<string, number> = {
      ArrowDown: this.selection + 1, ArrowUp: this.selection - 1, PageUp: this.selection - page,
      PageDown: this.selection + page, Home: 0, End: themes.length - 1, Enter: this.selection,
    }
    if (steps[code] === undefined) return false
    this.move(steps[code])
    return true
  }
  scroll(dy: number) {
    this.wheel += dy / rowHeight
    const steps = Math.trunc(this.wheel)
    this.wheel -= steps
    this.first = clamp(this.first + steps, 0, this.limit)
  }
  start(p: P, view: PlayerView) {
    const bar = this.bar(view)
    if (view.pressed === 'thumb') this.grab = p.y - bar.thumb.y
    else if (view.pressed === 'scroll') this.first = Math.floor(bar.pageTarget(p.y))
    else return false
    return true
  }
  drag(p: P, view: PlayerView) {
    this.first = Math.round(this.bar(view).dragTarget(p.y, this.grab))
  }

  draw(view: PlayerView) {
    const bar = this.bar(view)
    const list = bar.viewport
    const edge = list.maxX + barWidth
    const x = view.eqLeft
    ornament('themesPanel', null, rect(x + 6, 195.5, 372, 108), { colors: ['body'] }, () => {
      // The recessed list continues around the curved shoulder under the legend.
      const well = new Path()
        .move(edge - 7, 195.5).curve(edge + 6, 207.5, edge + 2.5, 195.5, edge + 6, 198).line(edge + 6, 241)
        .curve(edge + 38.5, 273.5, edge + 6, 260.5, edge + 18, 273.5).line(x + 362.5, 273.5)
        .arc(x + 362.5, 288.5, 15, -90, 90).line(x + 14.5, 303.5).curve(x + 6, 294, x + 8.5, 303.5, x + 6, 300)
        .line(x + 6, 206.5).curve(x + 15.5, 195.5, x + 6, 199, x + 9.5, 195.5).close()
      metal(well, [0x47546d, 0x8693ad, 0x6a7890, 0x94a1b9])
      well.edge(skin(0x616b84), 0.8)
      fill(list, theme.isInstalled ? inks.listFace : black)
    })
    const highlight = legible(skin(0x637fc1, 'selection'), black, 1.9)
    for (let row = 0; row < page && this.first + row < themes.length; row++) {
      const index = this.first + row
      const id = 'theme' + index
      const { name } = themes[index]
      const r = rect(list.x + 3, list.y + 3.5 + row * rowHeight, list.w - 6, rowHeight)
      const selected = index === this.selection
      const hot = view.hover === id
      view.hit(id, r)
      const done = view.paintLine('themes', r, name, { on: selected, hot, index }, () => {
        if (selected || hot) fill(r, highlight.alpha(selected ? 1 : 0.32))
      })
      if (done) continue
      const ink = theme.isInstalled ? inks.row(selected) : selected ? legible(white, highlight) : white
      label(name, r.inset(2.5, 0), 14, ink, { bold: selected })
    }
    bar.draw(view)
    const ink = legible(skin(0x233053), skin(0xe3e7f0))
    caption('themes', 'COLOR THEMES', rect(x + 276, 212, 94, 38), { ink, size: 19 }, () => {
      const title = arialBlack(19)
      const small = arialBold(12.5)
      drawSpaced('COLOR', x + 369.5 - textWidth('COLOR', title) - 5 * 2.1, 212.5, title, ink, 2.1)
      drawSpaced('THEMES', x + 368.5 - textWidth('THEMES', small) - 6 * 1.45, 233.5, small, ink, 1.45)
    })
    const arrows = rect(x + 266.5, 279.5, 30, 18)
    ;['themePrevious', 'themeNext'].forEach((id, i) => {
      const half = rect(arrows.x + (i * arrows.w) / 2, arrows.y, arrows.w / 2, arrows.h)
      const touch = { down: view.pressed === id, hot: view.hover === id }
      view.hit(id, half.inset(0, -3.5))
      if (theme.hasArt('key.' + id)) {
        metalKey(half, id, touch)
        return
      }
      clipped(half, () => void metalKey(arrows, null, touch))
      const center = pt(half.midX + (i === 0 ? 1 : -1), half.midY)
      icon(id, center, 9, touch, () => triangle(center, 4, 6.5, pt(i === 0 ? -1 : 1, 0), inks.key))
    })
    if (!theme.hasArt('key') && !theme.hasArt('key.themeNext')) {
      line(arrows.midX, arrows.y + 1, arrows.midX, arrows.maxY - 1, ink, 0.8)
    }
    view.button('themeSwitch', 'Switch', rect(x + 306, 279.5, 62.5, 18))
  }
}
