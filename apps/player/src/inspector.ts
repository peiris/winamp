import { rect } from './geometry'
import { Color, drawText, lineHeight, rounded, textWidth, white } from './gfx'
import { pt } from './geometry'
import { app } from './state'
import type { Mark, Surface } from './surface'
import { parts, theme } from './theme'

const accent = Color.hex(0xff2d95)
const font = { family: 'system-ui, sans-serif', size: 9, weight: '600' }
const titleOf = (mark: Mark) => mark.art ?? (mark.colors[0] ? parts[mark.colors[0]].name : '')
const quoted = (text: string) => `"${text}"`

// Lets someone click a part of the player and hand its skin name to an agent.
export class SkinInspector {
  isOn = false
  private surface: Surface | null = null
  private mark: Mark | null = null
  private isSwallowing = false

  constructor() {
    for (const name of ['pointerdown', 'pointermove', 'pointerup'] as const) {
      document.addEventListener(name, event => {
        if (!this.isOn || !this.handle(name, event)) return
        event.preventDefault()
        event.stopPropagation()
      }, true)
    }
  }
  toggle() {
    this.isOn = !this.isOn
    this.mark = null
    for (const view of app.surfaces) view.invalidate()
    app.flash(this.isOn ? 'Click a part to copy its name. Esc to finish' : 'Done picking', 4)
  }
  private handle(name: string, event: PointerEvent) {
    if (this.isSwallowing && name !== 'pointerdown') {
      this.isSwallowing = name !== 'pointerup'
      return true
    }
    const view = app.surfaces.find(view => view.canvas === event.target)
    if (!view || name === 'pointerup') return false
    const p = view.point(event.clientX, event.clientY)
    this.surface?.invalidate()
    this.surface = view
    const size = ({ rect: r }: Mark) => r.w * r.h
    this.mark = view.marks.filter(mark => mark.rect.contains(p)).sort((a, b) => size(a) - size(b))[0] ?? null
    view.invalidate()
    if (name !== 'pointerdown' || event.button !== 0 || !this.mark || view.target(pt(p.x, p.y)).startsWith('menu:')) return false
    this.isSwallowing = true
    const title = titleOf(this.mark)
    navigator.clipboard.writeText(this.describe(this.mark, view)).then(
      () => app.flash('Copied ' + title, 2.5), () => app.flash('The browser did not allow copying', 4))
    return true
  }
  private describe({ rect: r, art, colors }: Mark, view: Surface) {
    const number = (value: number) => String(Math.round(value * 10) / 10)
    const lines = [
      `In my Winamp for Mac skin I'm pointing at a part of the ${view.window.title} window, ` +
        `${number(r.w)} x ${number(r.h)} units at x ${number(r.x)}, y ${number(r.y)} ` +
        `(window ${number(view.w)} x ${number(view.h)}).`,
    ]
    if (art) {
      const [family] = art.split('.')
      lines.push(`Art name: ${quoted(art)}` + (family === art ? '' : `, or ${quoted(family)} for all of them`))
    }
    if (colors.length) lines.push('Colors: ' + colors.map(color => quoted(parts[color].name)).join(', '))
    if (theme.isInstalled) lines.push('Skin: ' + theme.name)
    return lines.join('\n') + '\n'
  }
  draw(view: Surface) {
    if (!this.isOn || view !== this.surface || !this.mark) return
    const { rect: r } = this.mark
    rounded(r.inset(0.5), 1.5).edge(accent, 1.2)
    const title = titleOf(this.mark)
    const width = Math.ceil(textWidth(title, font)) + 8
    const below = r.maxY + 2
    const y = below + 13 < view.h ? below : Math.max(1, r.y - 15)
    const tag = rect(Math.max(1, Math.min(r.x, view.w - width - 1)), Math.min(y, view.h - 14), width, 13)
    rounded(tag, 3).paint(accent)
    drawText(title, tag.x + 4, tag.midY - lineHeight(font).height / 2, font, white)
  }
}
