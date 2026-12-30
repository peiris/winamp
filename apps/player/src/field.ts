import { css } from './gfx'
import type { R } from './geometry'
import { skinFont, type Surface } from './surface'
import { inks } from './theme'

// A native text field lying on a display that the canvas draws.
export class Field {
  readonly input = document.createElement('input')
  frame: R | null = null
  constructor(name: string, value = '') {
    this.input.type = 'text'
    this.input.autocomplete = 'off'
    this.input.spellcheck = false
    this.input.setAttribute('aria-label', name)
    this.input.value = value
  }
  get text() {
    return this.input.value.trim()
  }
  get isFocused() {
    return document.activeElement === this.input
  }
  focus(select = false) {
    this.input.focus({ preventScroll: true })
    if (select) this.input.select()
  }
  place(view: Surface, frame: R | null) {
    this.frame = frame
    const { input } = this
    input.hidden = !frame
    if (!frame) return
    if (input.parentElement !== view.window.element) view.window.element.append(input)
    const { zoom, margins } = view
    const font = skinFont('text', 13)
    Object.assign(input.style, {
      left: (frame.x + margins.left) * zoom + 'px',
      top: (frame.y + margins.top) * zoom + 'px',
      width: frame.w * zoom + 'px',
      height: frame.h * zoom + 'px',
      font: css({ ...font, size: font.size * zoom }),
      color: inks.lcd.css,
    })
    input.style.setProperty('--ink', inks.row(true).css)
    input.style.setProperty('--face', inks.selectedFace.css)
  }
}
