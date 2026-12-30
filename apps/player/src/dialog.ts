import { Field } from './field'
import { footerHeight, footerSocket, footerTrim } from './footer'
import { clamp, rect, type R, type Size } from './geometry'
import { clipped, drawText, lineHeight, textWidth } from './gfx'
import { hardware } from './hardware'
import { groove, label } from './metalwork'
import { barWidth, ScrollBar } from './scrollbar'
import { drawGlass } from './searchbar'
import { app } from './state'
import { skinFont, Surface } from './surface'
import { inks } from './theme'
import type { Press } from './view'
import { AmpWindow } from './window'

export type Answer = 'ok' | 'secondary' | 'cancel'
export const open: DialogSurface[] = []

export abstract class DialogSurface extends Surface {
  fields: Field[] = []
  private grab = 0
  private shield: HTMLElement | null = null
  private finish: ((answer: Answer) => void) | null = null
  private before: AmpWindow | null = null

  constructor(
    readonly caption: string, readonly natural: Size, readonly primary: string, readonly secondary: string | null,
    readonly isModal = true,
  ) {
    super()
  }
  get skinWindow() {
    return 'dialog' as const
  }
  run() {
    app.popup.close()
    if (this.isModal) {
      this.shield = document.createElement('div')
      this.shield.className = 'shield'
      document.body.append(this.shield)
    }
    this.before = app.keyWindow
    const window = new AmpWindow(this.caption, this.natural)
    window.element.setAttribute('role', 'dialog')
    window.setSurface(this)
    if (this.shield) this.shield.style.zIndex = '500000'
    window.show()
    if (this.isModal) window.element.style.zIndex = String(500_001 + open.length)
    window.center()
    open.push(this)
    app.focus(this)
    this.draw()
    this.fields[0]?.focus(true)
    return new Promise<Answer>(resolve => (this.finish = resolve))
  }
  close(answer: Answer) {
    if (!this.finish) return
    open.splice(open.indexOf(this), 1)
    this.window.hide()
    this.window.element.remove()
    this.shield?.remove()
    app.focus(open.at(-1) ?? this.before?.surface ?? null)
    const { finish } = this
    this.finish = null
    finish(answer)
  }
  accept(): void {
    this.close('ok')
  }
  get scrollBar(): ScrollBar | null {
    return null
  }
  get lineHeight() {
    return 1
  }
  scroll(_position: number) {}
  key(event: KeyboardEvent) {
    const bar = this.scrollBar
    const isTyping = event.target instanceof HTMLInputElement
    switch (event.key) {
      case 'Enter':
        this.accept()
        return true
      case 'Escape':
        this.close('cancel')
        return true
      case 'Tab': {
        const { fields } = this
        if (!fields.length) return true
        const at = fields.findIndex(field => field.isFocused)
        fields[(at + fields.length + (event.shiftKey ? -1 : 1)) % fields.length].focus(true)
        return true
      }
      case 'Home':
      case 'End':
        if (isTyping || !bar) return false
        this.scroll(event.key === 'Home' ? 0 : bar.maximum)
        return true
      case 'PageUp':
      case 'PageDown':
      case 'ArrowUp':
      case 'ArrowDown': {
        if (!bar) return false
        const step = event.key.startsWith('Page') ? bar.page : this.lineHeight
        this.scroll(bar.position + (event.key.endsWith('Up') ? -step : step))
        return true
      }
    }
    return false
  }
  keepsFocus() {
    return true
  }
  protected started({ p }: Press) {
    const bar = this.scrollBar
    if (!bar) return
    if (this.pressed === 'thumb') this.grab = p.y - bar.thumb.y
    if (this.pressed === 'scroll') this.scroll(bar.pageTarget(p.y))
  }
  protected dragged({ p }: Press) {
    if (this.pressed === 'thumb' && this.scrollBar) this.scroll(this.scrollBar.dragTarget(p.y, this.grab))
  }
  wheel(_p: unknown, _dx: number, dy: number) {
    const bar = this.scrollBar
    if (bar && dy) this.scroll(bar.position + Math.sign(dy) * Math.max(1, Math.round(Math.abs(dy) / 24)) * this.lineHeight)
  }
  resizeWindow() {}
  protected paintContent() {}
  protected paintFooterSpace(space: R) {
    footerTrim(space.x, space.maxX, space.midY)
  }
  protected paint() {
    const { w, h } = this
    this.paintCase('dialog', 20.5, 57.5)
    this.titlebar(this.caption.toUpperCase(), 'cancel')
    this.paintContent()
    this.scrollBar?.draw(this)
    const tray = rect(5, h - footerHeight + 5, w - 9.5, 30)
    hardware('linkTray', tray, { radius: 11 })
    const key = rect(tray.maxX - 97, tray.y + 5, 91, 20.5)
    footerSocket(this, 'accept', this.primary, key)
    let lead = key.x
    if (this.secondary) {
      const cancel = key.offset(-96, 0)
      footerSocket(this, 'secondary', this.secondary, cancel)
      lead = cancel.x
    }
    this.paintFooterSpace(rect(tray.x + 6, key.y, lead - tray.x - 11, key.h))
  }
  clicked(id: string, event: Press) {
    const bar = this.scrollBar
    if (id === 'up' || id === 'down') {
      if (bar) this.scroll(bar.position + (id === 'down' ? this.lineHeight : -this.lineHeight))
    } else if (id === 'accept') this.accept()
    else if (id === 'secondary') this.close('secondary')
    else if (id === 'system' || id === 'cancel') this.close('cancel')
    else this.chosen(id, event)
  }
  protected chosen(_id: string, _event: Press) {}
  rightDown() {}
  protected well(field: Field, frame: R) {
    drawGlass(frame.inset(-7, -5.5))
    field.place(this, frame)
  }
}

const textSize = 14.5
const step = 17

function wrap(text: string, width: number) {
  const font = skinFont('text', textSize)
  return text.split('\n').flatMap(paragraph => {
    const lines: string[] = []
    let line = ''
    for (let word of paragraph.split(/(?<= )/)) {
      if (textWidth((line + word).trimEnd(), font) > width && line) {
        lines.push(line)
        line = ''
      }
      while (textWidth(word.trimEnd(), font) > width && word.length > 1) {
        let count = 1
        while (textWidth(word.slice(0, count + 1), font) <= width) count++
        lines.push(word.slice(0, count))
        word = word.slice(count)
      }
      line += word
    }
    return [...lines, line]
  })
}

export interface Ask {
  text?: string
  inputs?: [string, string][]
  primary?: string
  secondary?: string
  links?: [string, string][]
}

export class PlayerDialog extends DialogSurface {
  private readonly labels: string[]
  private readonly links: [string, string][]
  private readonly lines: string[]
  private readonly panel: R
  private readonly visible: number
  private offset = 0

  constructor(caption: string, { text = '', inputs = [], primary = 'OK', secondary, links = [] }: Ask) {
    const fieldHeight = inputs.length * 31
    const room = Math.floor(app.viewport.h / app.prefs.scale) - fieldHeight - 103
    const limit = Math.floor(clamp(room, 84, 360) / step) * step
    let lines = text ? wrap(text.trim(), 468) : []
    const hasScroll = lines.length * step > limit
    if (hasScroll) lines = wrap(text.trim(), 468 - barWidth)
    const shown = Math.min(limit, lines.length * step)
    const height = text ? shown + 14.5 : 0
    super(caption, { w: 504, h: 72 + height + fieldHeight }, primary, secondary ?? null)
    this.lines = lines
    this.visible = shown / step
    this.links = links
    this.panel = rect(9.5, 29, 485 - (hasScroll ? barWidth : 0), height)
    this.labels = inputs.map(([name]) => name)
    this.fields = inputs.map(([name, value]) => {
      const field = new Field(name, value)
      field.input.oninput = () => this.invalidate()
      return field
    })
  }
  get text() {
    return this.fields.map(field => field.text)
  }
  get scrollBar() {
    const maximum = this.lines.length - this.visible
    return maximum > 0 ? new ScrollBar(this.panel, this.visible, maximum, this.offset) : null
  }
  scroll(position: number) {
    this.offset = clamp(Math.round(position), 0, this.lines.length - this.visible)
    this.invalidate()
  }
  protected paintFooterSpace(space: R) {
    let { x } = space
    for (const [title] of this.links) {
      footerSocket(this, 'link:' + title, title, rect(x, space.y, 105.5, space.h))
      x += 110
    }
    footerTrim(x, space.maxX, space.midY)
  }
  protected chosen(id: string) {
    const link = this.links.find(([title]) => 'link:' + title === id)
    if (link) window.open(link[1], '_blank', 'noopener')
  }
  protected paintContent() {
    const { panel, fields } = this
    if (panel.h > 0) {
      this.paintList(panel, 'dialog')
      this.paintFrame(panel)
      const font = skinFont('text', textSize)
      const top = (step - lineHeight(font).height) / 2
      clipped(panel, () => {
        this.lines.slice(this.offset, this.offset + this.visible).forEach((text, i) =>
          drawText(text, panel.x + 8.5, panel.y + 7 + i * step + top, font, inks.row(false)))
      })
    }
    fields.forEach((field, i) => {
      const many = fields.length > 1
      const x = many ? 72 : 17
      const frame = rect(x, 35 + panel.h + i * 31, 487 - x, 15.5)
      if (many) label(this.labels[i], rect(14.5, frame.midY - 8.5, 50.5, 17), 12.5, inks.case, { bold: true, as: 'field' })
      this.well(field, frame)
      if (!many && !field.input.value) {
        label(this.labels[i], frame.inset(2, 0), 13, inks.lcd.alpha(0.8), { font: skinFont('text', 13), as: 'search' })
      }
    })
  }
}

export async function tell(caption: string, text: string, links?: [string, string][]) {
  await new PlayerDialog(caption, { text, links }).run()
}
export async function ask(caption: string, placeholder: string, value = '') {
  const dialog = new PlayerDialog(caption, { inputs: [[placeholder, value]], secondary: 'Cancel' })
  return (await dialog.run()) === 'ok' ? dialog.text[0] || null : null
}
export async function confirm(caption: string, text: string, primary: string) {
  return (await new PlayerDialog(caption, { text, primary, secondary: 'Cancel' }).run()) === 'ok'
}

export class Progress extends DialogSurface {
  private share = 0
  constructor(caption: string, private readonly name: string, private step: string) {
    super(caption, { w: 380, h: 130 }, 'Hide', null, false)
  }
  update(step: string, share: number) {
    this.step = step
    this.share = clamp(share, 0, 1)
    this.invalidate()
  }
  protected paintContent() {
    const { w } = this
    label(this.name, rect(17, 31, w - 34, 18), 14.5, inks.case, { bold: true, as: 'message' })
    label(this.step, rect(17, 51, w - 34, 16), 12.5, inks.case, { as: 'status' })
    const bar = rect(17, 74, w - 34, 10)
    groove(bar, 'progress', bar.x + 1 + (bar.w - 2) * this.share)
  }
}
