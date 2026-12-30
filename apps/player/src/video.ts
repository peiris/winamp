import icon from './bolt.svg?url'
import { drawScope } from './scope'
import { Footer, footerDisplay, footerHeight, footerKey, footerSocket } from './footer'
import { clamp, rect, type P, type R } from './geometry'
import { black, fill, rounded } from './gfx'
import { hardware } from './hardware'
import { corner, grip, groove, metal, ornament, thumb } from './metalwork'
import { trackTime } from './model'
import { app } from './state'
import { Surface } from './surface'
import { skin, theme } from './theme'
import type { Press } from './view'
import type { SkinVisualizer } from './visual/shader'
import { VisualView, type VisualHost } from './visual/view'

export const normalSize = { w: 614, h: 378 }
export const doubleSize = { w: 1162, h: 692 }
export const leastVideo = { w: 586, h: 369 }
export const leastVisual = { w: 220, h: 120 }

const bolt = new Image()
bolt.crossOrigin = 'anonymous'
bolt.src = icon

export const visualHost = (): VisualHost => {
  const { spectrum, current } = app
  const { meter } = theme.content
  return {
    levels: spectrum.levels, peaks: spectrum.peaks, fine: spectrum.fine, sides: spectrum.sides, wave: spectrum.wave,
    isPlaying: app.status === 'playing', position: app.elapsed, duration: app.duration,
    ...(meter.length && { colors: meter }), ...(spectrum.measured && { samples: spectrum.recent }),
    cover: current ? app.catalog.art(current) : null, icon: bolt.complete && bolt.naturalWidth ? bolt : null,
  }
}

// Pictures that lie over a window, and fill the screen in fullscreen.
export class Stage {
  readonly element = document.createElement('div')
  private readonly caption = document.createElement('div')
  private idle = 0
  private place = { time: 0, clicks: 0 }

  constructor() {
    this.element.className = 'stage idle'
    this.caption.className = 'caption'
    this.element.append(this.caption)
    this.element.onpointermove = () => {
      if (this.element.classList.contains('idle')) this.say()
    }
    this.element.onpointerdown = event => {
      const again = event.timeStamp - this.place.time < 400
      this.place = { time: event.timeStamp, clicks: again ? this.place.clicks + 1 : 1 }
      if (this.isFull && this.place.clicks === 2) app.leaveFullscreen()
    }
    this.element.onwheel = event => {
      if (!this.isFull || !event.deltaY) return
      app.changeVolume(app.prefs.volume + (event.deltaY < 0 ? 2 : -2))
      this.say(`Volume: ${app.prefs.volume}%`)
    }
  }
  get isFull() {
    return app.fullscreen === this
  }
  show(child: HTMLElement) {
    if (child.parentElement === this.element) return
    for (const old of [...this.element.children]) if (old !== this.caption) old.remove()
    this.element.prepend(child)
  }
  say(text?: string) {
    if (!this.isFull) return
    const time = trackTime(app.elapsed) + (app.duration > 0 ? ' / ' + trackTime(app.duration) : '')
    this.caption.textContent = text ?? (app.nowPlaying === null ? '' : `${app.nowPlaying}     ${time}`)
    this.element.classList.remove('idle')
    clearTimeout(this.idle)
    this.idle = window.setTimeout(() => this.element.classList.add('idle'), 2200)
  }
  cover(view: Surface, area: R | null) {
    const { zoom, margins } = view
    this.element.hidden = !area
    if (!area) return
    if (!this.element.isConnected) view.window.element.append(this.element)
    Object.assign(this.element.style, {
      left: (area.x + margins.left) * zoom + 'px', top: (area.y + margins.top) * zoom + 'px',
      width: area.w * zoom + 'px', height: area.h * zoom + 'px',
    })
  }
}

export class ScopeView extends Surface {
  readonly stage = new Stage()
  private visual: VisualView | null = null
  private area: R | null = null

  get skinWindow() {
    return 'visualizer' as const
  }
  get isRunning() {
    return this.visual !== null && (this.window.visible || this.stage.isFull)
  }
  // Called for every frame, because the scenes move on their own.
  run(now: number) {
    const wanted = (app.wantsVisuals || this.stage.isFull) && VisualView.isAvailable
    if (!wanted || !(this.window.visible || this.stage.isFull)) {
      if (this.visual) {
        this.visual.canvas.remove()
        this.visual.dispose()
        this.visual = null
        this.stage.cover(this, null)
        this.invalidate()
      }
      return
    }
    if (!this.visual) {
      this.visual = new VisualView(visualHost, problem => app.flash('Skin: ' + problem, 8))
      this.visual.onScene = scene => app.chooseScene(scene, false)
      this.stage.element.classList.add('clear')
      this.stage.show(this.visual.canvas)
      this.invalidate()
    }
    this.stage.cover(this, this.area)
    const { width, height } = this.stage.element.getBoundingClientRect()
    if (width < 1 || height < 1) return
    this.visual.resize(width, height, devicePixelRatio)
    const { skinVisual } = app
    this.visual.show(skinVisual ? { visual: skinVisual } : { scene: app.prefs.scene })
    this.visual.draw(now)
  }
  ready(visual: SkinVisualizer) {
    this.visual?.ready(visual)
  }
  protected paintOver() {
    this.area = this.hits.findLast(([id]) => id === 'visual')?.[1] ?? null
  }
  down(event: Press) {
    if (event.clicks === 2 && this.target(event.p) === 'visual') app.toggleFullscreen()
    else super.down(event)
  }
  rightDown(event: Press) {
    if (this.target(event.p) === 'visual') app.popup.open('Visualization', this, event.p)
    else super.rightDown(event)
  }
  resizeWindow(width: number, height: number) {
    this.window.resize({ w: Math.max(leastVisual.w, width), h: Math.max(leastVisual.h, height) })
  }
  protected paint() {
    const { w, h, content } = this
    const window = theme.hasArt('window.visualizer') ? 'visualizer' : 'video'
    if (theme.paint('window', window, content, { colors: ['display'] }) === 'none') {
      const enclosure = rounded(content.inset(0.45), corner(8.65))
      metal(enclosure, [0x0d1f49, 0x163268, 0x132958], 'display')
      enclosure.edge(skin(0x0a1326), 0.9)
      hardware('glass', content, { radius: corner(9.1) })
    }
    this.titlebar('VISUALIZATION', 'video')
    const area = rect(9, 27, w - 18, h - 43)
    this.area = area
    if (!this.visual) {
      ornament('visualizer', null, area, {}, () => drawScope(rect(14.5, 31, w - 29, h - 48)))
    }
    this.hit('visual', rect(0, 21.5, w, h - 21.5))
    grip(rect(w - 20.5, h - 20.5, 20.5, 20.5))
    this.hit('resize', rect(w - 20.5, h - 20.5, 20.5, 20.5))
  }
}

export class VideoView extends Surface {
  readonly stage = new Stage()
  private preview: number | null = null
  private travel: [number, number] = [0, 1]

  constructor(readonly pictures: HTMLElement) {
    super()
    this.stage.show(pictures)
  }
  get skinWindow() {
    return 'video' as const
  }
  get isYouTube() {
    return this.pictures instanceof HTMLIFrameElement
  }
  get screen() {
    const layout = this.skinLayout
    if (layout) return layout.part('screen')?.frame ?? rect(0, 0, 0, 0)
    return rect(7, 26.5, Math.max(1, this.w - 14.5), Math.max(1, this.h - 26.5 - footerHeight))
  }
  place() {
    this.stage.cover(this, this.screen)
  }
  protected paint() {
    const { w, h, screen } = this
    this.paintCase('video', 20.5, 57.5)
    this.titlebar(this.isYouTube ? 'VIDEO: YOUTUBE' : 'VIDEO', 'video')
    hardware('searchBezel', screen.inset(-2.5), { id: 'socket', radius: 5 })
    ornament('screen', null, screen, {}, () => fill(screen, black))
    this.paintFooter()
    grip(rect(w - 21.5, h - 21.5, 20.5, 20.5))
    this.hit('resize', rect(w - 20.5, h - 20.5, 20.5, 20.5))
  }
  refreshLive() {
    super.refreshLive()
    if (!this.skinLayout) this.invalidate(rect(0, this.h - footerHeight, this.w, footerHeight))
  }
  private paintFooter() {
    const { duration } = app
    const footer = new Footer(this.w, this.h)
    footer.draw()
    const key = footer.leadingKey(67)
    const paused = app.status === 'paused'
    footerSocket(this, paused ? 'play' : 'pause', paused ? 'Play' : 'Pause', key)
    const elapsed = this.preview === null ? app.elapsed : this.preview * duration
    const display = footer.display(key.w)
    footerDisplay(display, app.prefs.remaining && duration > 0 ? '-' + trackTime(duration - elapsed) : trackTime(elapsed))
    this.hit('time', display)

    const actions = footer.actions.inset(6, 5)
    const sizes = rect(actions.x, actions.y, 140, actions.h)
    hardware('linkSocket', sizes, { radius: 6.5 })
    const face = sizes.inset(2.05)
    const third = (face.w - 2) / 3
    const size = (id: string, title: string, x: number) =>
      footerKey(this, id, title, rect(x, face.y, third, face.h), true, app.isVideoSize(id))
    size('normalVideo', '1×', face.x)
    size('doubleVideo', '2×', face.x + third + 1)
    footerKey(this, 'fullscreen', 'Full', rect(face.maxX - third, face.y, third, face.h))
    let end = actions.maxX
    if (this.isYouTube) {
      const external = rect(actions.maxX - 128.5, actions.y, 128.5, actions.h)
      footerSocket(this, 'external', 'Open on YouTube', external)
      end = external.x
    }
    const rail = rect(sizes.maxX + 8.5, key.midY - 3.5, end - sizes.maxX - 17, 7)
    if (rail.w < 34) return
    this.travel = [rail.x + 11, rail.maxX - 11]
    if (duration <= 0) {
      hardware('trim', rail)
      return
    }
    const x = this.travel[0] + (this.preview ?? app.player.seekFraction) * (this.travel[1] - this.travel[0])
    groove(rail, 'seek', x)
    thumb(rect(x - 11, key.midY - 5.5, 21.5, 11), 'seek', this.pressed === 'seek')
    this.hit('seek', rail.inset(0, -8.5))
  }
  down(event: Press) {
    if (event.clicks === 2 && this.screen.contains(event.p)) app.toggleFullscreen()
    else super.down(event)
  }
  protected dragged({ p }: { p: P }) {
    if (this.pressed !== 'seek' || app.duration <= 0) return
    const [from, to] = this.travel
    this.preview = clamp((p.x - from) / (to - from), 0, 1)
  }
  up(event: Press) {
    if (this.preview !== null) app.seek(this.preview * app.duration)
    this.preview = null
    super.up(event)
  }
  resizeWindow(width: number, height: number) {
    this.window.resize({ w: Math.max(leastVideo.w, width), h: Math.max(leastVideo.h, height) })
  }
}
