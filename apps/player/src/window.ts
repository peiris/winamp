import { clamp, pt, rect, type P, type R, type Size } from './geometry'
import { isIdle } from './host'
import { app } from './state'
import type { Surface } from './surface'
import type { Press } from './view'

let front = 1

const isModified = (event: MouseEvent) => ({
  shift: event.shiftKey, ctrl: event.ctrlKey, alt: event.altKey, meta: event.metaKey,
})

export class AmpWindow {
  readonly element = document.createElement('div')
  surface!: Surface
  x = 0
  y = 0
  visible = false
  logicalSize: Size
  preferredSize: Size | null = null
  // The size to return to when a skin's own layout is no longer in use.
  standardSize: Size | null = null
  private layoutKey: string | null = null
  private presses = { time: 0, count: 0, place: pt(0, 0) }
  private held: number | null = null
  private longPress = 0

  constructor(readonly title: string, size: Size) {
    this.logicalSize = size
    this.element.className = 'window'
    this.element.hidden = true
    this.element.setAttribute('role', 'region')
    this.element.setAttribute('aria-label', title)
    document.body.append(this.element)
  }
  setSurface(view: Surface) {
    this.surface?.canvas.remove()
    this.surface = view
    view.window = this
    this.element.prepend(view.canvas)
    this.listen(view)
    this.resize(this.logicalSize)
  }
  get frame() {
    const { w, h } = this.surface.outer
    return rect(this.x, this.y, w, h)
  }
  get zoom() {
    const { left, right } = this.surface.skinMargins
    return Math.min(app.prefs.scale, app.viewport.w / (this.logicalSize.w + left + right)) * app.prefs.fit
  }
  moveTo(x: number, y: number) {
    this.x = Math.round(x * devicePixelRatio) / devicePixelRatio
    this.y = Math.round(y * devicePixelRatio) / devicePixelRatio
    this.element.style.transform = `translate(${this.x}px, ${this.y}px)`
  }
  show(inFront = true) {
    if (inFront || !this.visible) this.raise()
    this.visible = true
    this.element.hidden = false
    this.surface.invalidate()
  }
  hide() {
    this.visible = false
    this.element.hidden = true
    this.surface.hover = ''
    if (app.keyWindow === this) app.focus(null)
  }
  raise() {
    this.element.style.zIndex = String(++front)
  }
  resize(wanted: Size) {
    const view = this.surface
    const layout = view.skinPlan
    let size = wanted
    if (layout) {
      if (this.layoutKey === null) this.standardSize = wanted
      size = layout.clamp(wanted, view.drawerOpen)
      if (this.layoutKey === view.skinKey && (layout.wide || layout.tall)) {
        app.prefs.skinSizes[view.skinKey] = [size.w, size.h]
      }
    }
    this.logicalSize = size
    this.preferredSize = size
    this.applyZoom()
  }
  resizeToFit(size: Size) {
    const { viewport, prefs } = app
    this.resize({ w: Math.min(size.w, viewport.w / prefs.scale), h: Math.min(size.h, viewport.h / prefs.scale) })
    const { logicalSize: fitted } = this
    this.preferredSize = (fitted.w === size.w && fitted.h === size.h) || this.surface.skinPlan ? fitted : size
  }
  // Move between the standard size and the size of a skin's layout.
  adoptSkin(resizing: (size: Size) => void) {
    const view = this.surface
    const layout = view.skinPlan
    const key = layout ? view.skinKey : null
    if (key === this.layoutKey) {
      resizing(this.logicalSize)
      return
    }
    if (this.layoutKey === null) this.standardSize ??= this.logicalSize
    this.layoutKey = key
    if (key && layout) {
      const saved = app.prefs.skinSizes[key]
      resizing(saved ? { w: saved[0], h: saved[1] } : layout.base(view.drawerOpen))
    } else if (this.standardSize) {
      const size = this.standardSize
      this.standardSize = null
      resizing(size)
    }
  }
  applyZoom() {
    const { w, h } = this.logicalSize
    this.surface.fit(w, h, this.zoom, this.surface.skinMargins)
  }
  keepOnScreen({ x, y, maxX, maxY }: R = app.page) {
    const { w, h } = this.frame
    this.moveTo(clamp(this.x, x, Math.max(x, maxX - w)), clamp(this.y, y, Math.max(y, maxY - h)))
  }
  center() {
    const { x, y } = app.center(this.frame)
    this.moveTo(x, y)
  }

  private press(event: MouseEvent): Press {
    return {
      p: this.surface.point(event.clientX, event.clientY), screen: pt(event.clientX, event.clientY),
      clicks: this.presses.count, ...isModified(event),
    }
  }
  private count({ clientX, clientY, timeStamp, detail }: PointerEvent) {
    const { time, place, count } = this.presses
    const again = timeStamp - time < 400 && Math.hypot(clientX - place.x, clientY - place.y) < 5
    // WebKit can lose a press or a release inside a frame. detail still counts the lost press.
    this.presses = { time: timeStamp, count: Math.max(again ? count + 1 : 1, detail), place: pt(clientX, clientY) }
  }
  private listen(view: Surface) {
    const { canvas } = view
    const release = () => {
      clearTimeout(this.longPress)
      this.held = null
    }
    // Keeps the text field in use while its own window is clicked.
    canvas.onmousedown = event => event.preventDefault()
    canvas.oncontextmenu = event => {
      event.preventDefault()
      if ((event as PointerEvent).pointerType === 'touch') return
      app.focus(view)
      view.rightDown(this.press(event))
    }
    canvas.onpointerdown = event => {
      if (event.button !== 0 || (event.ctrlKey && /Mac/.test(navigator.platform))) return
      if (this.held !== null && this.held !== event.pointerId) return
      window.focus()
      this.held = event.pointerId
      canvas.setPointerCapture(event.pointerId)
      this.count(event)
      const press = this.press(event)
      view.moved(press.p)
      const field = document.activeElement
      if (field instanceof HTMLInputElement && !view.keepsFocus(view.target(press.p))) field.blur()
      view.down(press)
      if (event.pointerType !== 'touch' || view.stopsWhenHeld) return
      this.longPress = window.setTimeout(() => {
        release()
        view.pressed = ''
        view.rightDown(press)
      }, 550)
    }
    canvas.onpointermove = event => {
      if (this.held === null) {
        view.moved(view.point(event.clientX, event.clientY))
        return
      }
      if (event.pointerType === 'mouse' && event.buttons === 0) {
        release()
        view.up(this.press(event))
        return
      }
      const { place } = this.presses
      if (Math.hypot(event.clientX - place.x, event.clientY - place.y) > 6) clearTimeout(this.longPress)
      view.drag(this.press(event))
    }
    canvas.onpointerup = event => {
      if (event.pointerId !== this.held) return
      release()
      view.up(this.press(event))
    }
    canvas.onpointercancel = () => {
      release()
      view.pressed = ''
      view.invalidate()
    }
    canvas.onpointerleave = () => {
      if (this.held === null) view.exited()
    }
    canvas.onwheel = event => {
      if (isIdle()) return
      event.preventDefault()
      const unit = event.deltaMode === 1 ? 20 : 1
      view.wheel(view.point(event.clientX, event.clientY), event.deltaX * unit, event.deltaY * unit)
    }
  }
}
