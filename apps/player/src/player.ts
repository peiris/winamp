import { paintDisplay } from './display'
import { paintDrawer, eqZero } from './drawer'
import { clamp, pt, rect, type P, type R } from './geometry'
import { cg, clipped, line, oval, Path, polygon, rounded, saved, textWidth } from './gfx'
import { frequencies } from './deck'
import { hardware } from './hardware'
import {
  caseMetal, corner, grip, groove, icon, label, lamp, metal, metalKey, repeatGlyph, shuffleGlyph, speaker, thumb,
  transportGlyph, triangle,
} from './metalwork'
import { clockText, trackTime } from './model'
import { ScrollBar } from './scrollbar'
import { paintShade, shadeDisplay } from './shade'
import type { LayoutPart, SkinWindow } from './skin/layout'
import { SkinRow } from './skin/rows'
import { app, startWidth } from './state'
import { skinFont, Surface } from './surface'
import { ThemeList } from './themelist'
import { inks, legible, shine, skin, theme } from './theme'
import { micro } from './type'
import type { Press } from './view'

const fiveKeys: [number, string][] = [[0, 'previous'], [1, 'play'], [2, 'pause'], [3, 'stop'], [4, 'next']]
const threeKeys: [number, string][] = [[0, 'previous'], [2, 'playPause'], [4, 'next']]
export const commands = () => (theme.content.onePlayButton ? threeKeys : fiveKeys)

export class PlayerView extends Surface {
  shaded = false
  readonly themes = new ThemeList()
  configTab = 0
  eqFocused = false
  slider: number | null = null
  queueOffset = 0
  private queueCurrent = -1
  private queueGrab = 0

  get showingThemes() {
    return app.prefs.showEQ && !this.shaded && !this.skinLayout && this.configTab === 2
  }
  get bodyHeight() {
    return this.shaded ? 30 : app.prefs.showEQ ? 336 : 197
  }
  get skinWindow(): SkinWindow {
    return this.shaded ? 'windowshade' : 'player'
  }
  get canOpenDrawer() {
    return this.shaded || !this.skinPlan || this.skinPlan.drawer > 0
  }
  get drawerOpen() {
    return !this.shaded && app.prefs.showEQ && (theme.content.layouts.player?.drawer ?? 0) > 0
  }
  get eqLeft() {
    return (this.w - 384) / 2
  }
  get balanceCenter() {
    return this.eqLeft + 47
  }

  protected paint() {
    if (this.shaded) {
      paintShade(this)
      return
    }
    const { w } = this
    if (app.prefs.showEQ) paintDrawer(this)
    const casePath = rounded(rect(0.45, 0.45, w - 0.9, 192.1), corner(8.9))
    const art = theme.paint('player', null, rect(0, 0, w, 194.5), { colors: ['body'] }) !== 'none'
    casePath.clipped(() => {
      if (!art) {
        caseMetal(rect(0, 33.5, w, 159.5), 49, true)
        this.paintShelf()
        hardware('casing', rect(0, 25, w, 168.5), { radius: corner(9.25) })
      }
      paintDisplay(this)
      this.paintTransport()
      this.paintSeek()
      this.paintSideControls()
      this.paintVolume()
      this.paintLinks()
      this.paintBolt()
      if (!art) grip(rect(w - 21.5, 171.5, 20.5, 20.5))
      this.hit('resize', rect(w - 21.5, 171.5, 21.5, 21.5))
    })
    if (!art) casePath.edge(skin(0x111725), 0.95)
    this.titlebar('WINAMP', 'quit', true)
    this.menubar(['File', 'Play', 'Options', 'View', 'Help'])
    micro('VIDEO/VIS', rect(w - 50, 29, 44, 8), inks.menu, 'video')
    if (theme.paint('flap', 'video', rect(w - 50.5, 41, 44.5, 18), { colors: ['body'] }) === 'none') {
      const flap = rounded(rect(w - 50.5, 32.5, 44.5, 26.5), 9.5)
      clipped(rect(w - 51.5, 40.7, 47, 20.5), () => {
        metal(flap, [0xffffff, 0xf5f6fa, 0xc4cad6])
        flap.edge(skin(0x242a36), 0.9)
      })
    }
    this.flapKey('video', pt(w - 28, 50), app.video.visible)
    this.hit('video', rect(w - 54, 23, 51.5, 37))
    const ink = legible(skin(0, 'config'), skin(0xdadfe9, 'shelf'))
    micro('CONFIG', rect(w - 96, 168, 49, 8), ink, 'config')
    if (!app.prefs.showEQ) {
      const socket = rect(w - 93.5, 179.75, 44.5, 15)
      if (theme.paint('flap', 'config', socket, { colors: ['body'] }) === 'none') {
        const tab = rounded(socket, 7)
        metal(tab, [0x697385, 0xe3e7ef, 0xc4cad6])
        tab.edge(skin(0x161c28), 0.85)
      }
      this.flapKey('config', pt(w - 71.5, 187), false)
    }
    this.hit('config', rect(w - 96, 165.5, 48, 29))
  }

  private paintShelf() {
    const { w } = this
    if (theme.paint('shelf', null, rect(162, 156.5, w - 162, 38), { colors: ['shelf', 'config'] }) !== 'none') return
    const panel = new Path()
      .move(162, 194.5).curve(205, 156.5, 194.5, 193, 179, 156.5).line(w, 156.5).line(w, 194.5).close()
    panel.edge(skin(0x272f42).alpha(0.35), 2.9)
    metal(panel, [0xffffff, 0xeff1f6, 0xdadfe9, 0xb7becd, 0xc7ceda, 0xeff1f5], 'shelf')
    panel.edge(skin(0x404959), 0.85)
    line(205, 157.85, w - 2, 157.85, skin(0xffffff, 'shelf'), 1.3)
  }

  isLit(id: string) {
    if (id === 'playPause') return app.isStarted
    const states: Record<string, string> = { play: 'playing', pause: 'paused', stop: 'stopped' }
    return states[id] === app.status
  }
  private paintTransport() {
    commands().forEach(([i, id]) => {
      const outer = i === 0 || i === 4
      const x = 23 + i * 36
      const cx = x + (i === 0 ? 0.7 : i === 4 ? -0.7 : 0)
      const cy = outer ? 168 : 170
      const radius = outer ? 15.5 : 17.5
      const down = this.pressed === id
      const hot = this.hover === id
      const on = this.isLit(id)
      let art = 'none'
      saved(() => {
        if (outer && !theme.hasArt('transport.' + id)) {
          // The two end keys lean inward. Shear the sockets, keeping the
          // reflected strip horizontal and the double arrows upright.
          cg.translate(cx, cy)
          cg.transform(0.89, 0, i === 0 ? 0.26 : -0.26, 1, 0, 0)
          cg.translate(-cx, -cy)
        }
        art = hardware('transport', rect(cx - radius, cy - radius, radius * 2, radius * 2), { id, down, on, hot })
      })
      if (art !== 'own') {
        const center = pt(x + (i === 0 ? 0.5 : -0.5), (outer ? 168.5 : 169) + (down ? 0.65 : 0))
        transportGlyph(id, center, { active: on, down, hot })
      }
      this.hit(id, rect(x - 18, 152.5, 36, 35))
    })
  }

  get seekTravel(): [number, number] {
    if (!this.shaded) return [30, this.w - 134.5]
    const r = shadeDisplay(this)
    return [r.x + 14.5, Math.max(r.x + 15.5, r.maxX - 14.5)]
  }
  get seekFraction() {
    return app.duration > 0 ? (this.slider ?? clamp(app.elapsed / app.duration, 0, 1)) : 0
  }
  private paintSeek() {
    const seek = rect(8.5, 131, this.w - 121, 15.5)
    const x = seek.x + this.seekFraction * (seek.w - 43)
    groove(seek.inset(1.5, 3.2), 'seek', app.duration > 0 ? x + 21.5 : undefined)
    if (app.duration > 0) thumb(rect(x + 1, 132.5, 39.5, 12), 'seek', this.pressed === 'seek')
    this.hit('seek', seek.inset(0, -3.5))
  }

  paintVolume() {
    const { shaded } = this
    const { muted, volume } = app.prefs
    const mute = shaded ? rect(176.5, 8.5, 18, 18) : rect(195, 165, 21.5, 21.5)
    const down = this.pressed === 'mute'
    const hot = this.hover === 'mute'
    if (metalKey(mute, 'mute', { down, on: muted, hot }) !== 'own') {
      saved(() => {
        cg.translate(mute.midX, mute.midY + (down ? 0.6 : 0))
        if (shaded) cg.scale(0.76, 0.76)
        speaker(pt(0, 0), muted, down, hot)
      })
    }
    this.hit('mute', shaded ? rect(173, 6, 24, 23) : rect(193, 161, 27.5, 27.5))
    const x = shaded ? 197 : 221
    const y = shaded ? 21 : 179.75
    const travel = shaded ? 48 : 79
    const width = shaded ? 19 : 20.5
    const center = x + width / 2 + (volume * travel) / 100
    for (let d = 0; d < 7; d++) {
      const s = (shaded ? 0.5 : 1) * (3.95 + d * 1.1)
      const dx = x + (shaded ? 8 : 15) + d * (shaded ? 7.9 : 12.25)
      hardware('dimple', rect(dx - s / 2, y - (shaded ? 6.25 : 7.1) - s, s, s))
    }
    const rail = shaded ? 6 : 8.15
    const cap = shaded ? 8.5 : 10.1
    groove(rect(x + 0.8, y - rail / 2, travel + width - 1.9, rail), 'volume', center)
    thumb(rect(center - width / 2, y - cap / 2, width, cap), 'volume', this.pressed === 'volume')
    this.hit('volume', shaded ? rect(x, 6, travel + width, 23) : rect(x, y - 19, travel + width, 29))
  }

  flapKey(id: string, c: P, up: boolean) {
    const down = this.pressed === id
    const hot = this.hover === id
    if (metalKey(rect(c.x - 15.95, c.y - 5.75, 31.9, 11.5), id, { down, on: up, hot }) === 'own') return
    const center = pt(c.x, c.y + (down ? 0.65 : 0))
    icon(id, center, 9, { down, on: up, hot }, () => triangle(center, 3.5, 6.35, pt(0, up ? -1 : 1), inks.key))
  }

  private paintBolt() {
    const x = this.w - 34.8
    const down = this.pressed === 'about'
    const hot = this.hover === 'about'
    const y = down ? 166.6 : 165.7
    this.hit('about', rect(this.w - 39.6, 163.2, 20.4, 21.6))
    const art = theme.paint('logo', null, rect(x - 1.2, 164.9, 18.7, 20.05), { down, hot, colors: ['bolt'] })
    if (!theme.keepsStandard(art, 'logo')) return
    const shape = (points: number[][]) => polygon(points.map(([u, v]) => [x + u, y + v]))
    const bolt = shape([[16.3, 0], [2.9, 8], [2.9, 10.2], [5.4, 10.2], [0, 18.35], [13.4, 10.3], [13.4, 8], [10.85, 8]])
    metal(bolt, hot ? [0xfff870, 0xffad00, 0xffec50] : [0xffb800, 0xffed2b, 0xff8000], 'bolt', 53)
    metal(shape([[16.3, 0], [10.85, 8], [2.9, 10.2]]), [0xffde18, 0xff6600], 'bolt', 42)
    shape([[0, 18.35], [13.4, 8], [13.4, 10.3]]).paint(skin(0xf25000, 'bolt'))
    bolt.edge(skin(down ? 0x973000 : 0xdd3900, 'bolt'), 0.9)
  }

  // The crescent ridge runs from the top of the key to the indicator. The
  // lower edge fades back into the case before it reaches the lamp.
  private sideRecess(x: number, y: number) {
    if (theme.hasArt('player')) return
    if (theme.paint('hood', null, rect(x - 14.5, y - 12, 42, 17), { colors: ['body'] }) !== 'none') return
    const top = (path: Path) => path
      .move(x - 13, y + 3.5)
      .curve(x - 3.5, y - 12, x - 17, y - 5, x - 12, y - 12)
      .curve(x + 26.5, y - 6, x + 5, y - 12, x + 21.5, y - 9.5)
    const hood = top(new Path()).curve(x + 27.5, y, x + 27.5, y - 5, x + 29, y - 1).line(x + 13, y + 5).line(x - 13, y + 3.5).close()
    hood.clipped(() => {
      const fade = cg.createLinearGradient(x, y - 12, x - 1, y + 3.5)
      fade.addColorStop(0, skin(0x778196).css)
      fade.addColorStop(0.5, skin(0xaab3c2).css)
      fade.addColorStop(1, skin(0xdde3ee).alpha(0).css)
      cg.fillStyle = fade
      cg.fill(hood.shape)
      oval(rect(x - 12, y - 9.5, 24, 18)).paint(skin(0x48526b).alpha(0.45))
    })
    top(new Path()).edge(shine().alpha(0.52), 0.72)
  }
  private paintSideControls() {
    const { w } = this
    const x = w - 36
    const { queue } = app.prefs
    ;['repeat', 'shuffle'].forEach((id, i) => {
      const y = 77 + i * 27.5
      this.sideRecess(x, y)
      const down = this.pressed === id
      const hot = this.hover === id
      const on = i === 0 ? queue.loop > 0 : queue.shuffle
      const art = hardware('panelKey', rect(x - 13, y - 10, 26.5, 20.5), { id, down, on, hot })
      const cy = y + (down ? 0.6 : 0)
      if (art !== 'own') {
        if (i === 0) repeatGlyph(pt(x, cy - 0.5), inks.key, queue.loop === 2, { on, down, hot })
        else shuffleGlyph(pt(x, cy - 0.25), inks.key, { on, down, hot })
      }
      const led = pt(w - 15, y - 2.5)
      if (on && !theme.hasArt('lamp')) {
        const glow = cg.createRadialGradient(led.x, led.y, 0, led.x, led.y, 7.75)
        glow.addColorStop(0, skin(0x4c8eff, 'glow').alpha(0.78).css)
        glow.addColorStop(1, skin(0x83baff, 'glow').alpha(0).css)
        cg.fillStyle = glow
        cg.fillRect(led.x - 8, led.y - 8, 16, 16)
      }
      lamp(led, on)
      this.hit(id, rect(w - 53, y - 12, 45.5, 25))
    })
  }

  paintLinks() {
    // Each socket and its movable cap have their own profile. Coordinates
    // refer to the cap itself, measured from the original tray's origin.
    const { shaded, w } = this
    const tray = shaded ? rect(267.5, 7, 77, 20.5) : rect(w - 113, 123.5, 108, 30)
    const caps = (shaded
      ? [rect(7, 5, 17, 11), rect(31, 5, 17, 11), rect(53, 5, 18, 11)]
      : [rect(9.5, 7, 23, 15.5), rect(41, 7, 26.5, 15.5), rect(72, 7, 26.5, 15.5)]
    ).map(r => r.offset(tray.x, tray.y))
    hardware('linkTray', tray)
    let left = tray.x
    ;['open', 'pl', 'ml'].forEach((id, i) => {
      const cap = caps[i]
      const down = this.pressed === id
      hardware('linkSocket', cap.inset(shaded ? -2 : -2.5))
      const on = (id === 'pl' && app.list.visible) || (id === 'ml' && app.lib.visible)
      const art = hardware('linkCap', cap, { id, down, on, hot: this.hover === id })
      if (art !== 'own') this.paintLinkMark(id, cap, on, down)
      // Divide only the space between faces. Never leave dead strips
      // or assign a portion of one face to its neighbor.
      const right = i === 2 ? tray.maxX : (cap.maxX + caps[i + 1].x) / 2
      this.hit(id, rect(left, tray.y, right - left, tray.h))
      left = right
    })
  }
  private paintLinkMark(id: string, cap: R, active: boolean, down: boolean) {
    saved(() => {
      cg.translate(cap.midX, cap.midY + (down ? 0.65 : 0))
      if (this.shaded) cg.scale(0.7, 0.7)
      const ink = active ? skin(0x1d59ba, 'active') : inks.key
      icon(id, pt(0, 0), 14, { down, on: active, hot: this.hover === id, ink }, () => linkShape(id, active))
    })
  }

  get queueBar() {
    const part = this.skinLayout?.part('list')
    if (!part) return null
    const r = part.frame
    const maximum = Math.max(0, app.prefs.queue.tracks.length - part.page)
    return new ScrollBar(rect(r.x, r.y, r.w - part.bar, r.h), part.page, maximum, this.queueOffset, part.bar, part.arrows)
  }
  scrollQueue(row: number) {
    const bar = this.queueBar
    if (!bar) return
    this.queueOffset = Math.round(clamp(row, 0, bar.maximum))
    this.invalidate()
  }
  paintQueue(part: LayoutPart) {
    const { tracks, index: current } = app.prefs.queue
    if (this.queueCurrent !== current) {
      this.queueCurrent = current
      this.queueOffset = Math.min(current, Math.max(this.queueOffset, current - part.page + 1))
    }
    this.queueOffset = Math.min(Math.max(0, tracks.length - part.page), this.queueOffset)
    const bar = this.queueBar
    if (!bar) return
    const area = bar.viewport
    this.paintLayoutList(area, 'player')
    const size = Math.min(11, part.row * 0.76)
    const font = skinFont('list', size)
    clipped(area, () => {
      if (!tracks.length) label('Drop music here', area, size, inks.row(false), { center: true, role: 'list', as: 'empty' })
      for (let i = this.queueOffset; i < Math.min(tracks.length, this.queueOffset + part.page); i++) {
        const row = rect(area.x, area.y + (i - this.queueOffset) * part.row, area.w, part.row)
        const selected = app.playlist.selected.has(i)
        const id = 'queue:' + i
        this.hit(id, row)
        if (this.paintSong('player', row, new SkinRow(i, tracks[i], selected, i === current, this.isHovering(id, i)))) continue
        const ink = inks.row(selected, i === current)
        let end = row.maxX - 3
        const { duration } = tracks[i]
        if (duration !== undefined) {
          const text = trackTime(duration)
          const width = Math.ceil(textWidth(text, font))
          end -= width
          label(text, rect(end, row.y, width + 1, row.h), size, ink, { font })
        }
        label(tracks[i].title, rect(row.x + 3, row.y, end - row.x - 6, row.h), size, ink, { font })
      }
    })
    bar.draw(this)
  }

  down(event: Press) {
    this.eqFocused = this.skinLayout
      ? this.target(event.p).startsWith('band')
      : app.prefs.showEQ && !this.shaded && this.configTab === 0 && event.p.y >= 196
    super.down(event)
  }
  doubleTitle() {
    app.action('shade')
  }
  resizeWindow(width: number) {
    app.resizeMain(Math.max(startWidth, width))
  }
  wheel(p: P, _dx: number, dy: number) {
    if (!dy) return
    if (this.showingThemes && this.themes.contains(p, this)) {
      this.themes.scroll(dy)
      this.invalidate()
      return
    }
    const bar = this.queueBar
    if (bar && this.skinLayout?.part('list')?.frame.contains(p)) {
      this.scrollQueue(bar.position + Math.sign(dy) * Math.max(1, Math.round(Math.abs(dy) / 30)))
      return
    }
    const id = this.target(p)
    if (id.startsWith('band') || id === 'balance' || id === 'seek') this.adjust(id, dy < 0 ? 1 : -1)
    else app.changeVolume(app.prefs.volume + (dy < 0 ? 2 : -2))
  }
  adjust(id: string, step: number) {
    if (id === 'seek') app.seek(app.elapsed + step * 5)
    else if (id === 'balance') this.setBalance(app.prefs.balance + step / 10)
    else this.setGain(Number(id.slice(4)), app.prefs.gains[Number(id.slice(4))] + step)
  }
  protected started(event: Press) {
    if (this.showingThemes && this.themes.start(event.p, this)) return
    const bar = this.queueBar
    if (bar) {
      if (this.pressed === 'thumb') this.queueGrab = event.p.y - bar.thumb.y
      if (this.pressed === 'scroll') this.scrollQueue(bar.pageTarget(event.p.y))
      if (this.pressed.startsWith('queue:')) app.playlist.select([Number(this.pressed.slice(6))])
    }
    super.started(event)
  }
  setBalance(value: number) {
    app.prefs.balance = Math.abs(value) < 0.09 ? 0 : clamp(value, -1, 1)
    app.updateEQ()
    app.reportEQ(`Balance: ${Math.trunc(app.prefs.balance * 100)}`)
  }
  setGain(i: number, value: number) {
    const gain = Math.round(clamp(value, -12, 12) * 10) / 10
    app.prefs.gains[i] = gain
    app.updateEQ(true)
    app.reportEQ(`${i === 0 ? 'Preamp' : frequencies[i - 1] + ' Hz'}  ${gain < 0 ? '-' : '+'}${Math.abs(gain).toFixed(1)} dB`)
  }
  protected dragged({ p, clicks }: Press) {
    const { pressed } = this
    if (this.skinLayout) {
      const bar = this.queueBar
      if (pressed === 'thumb' && bar) this.scrollQueue(bar.dragTarget(p.y, this.queueGrab))
      return
    }
    if (pressed === 'thumb' && this.showingThemes) {
      this.themes.drag(p, this)
    } else if (pressed === 'volume') {
      app.changeVolume(Math.round(this.shaded ? (p.x - 206.5) / 0.48 : (p.x - 231.25) / 0.79))
    } else if (pressed === 'seek') {
      if (app.duration <= 0) return
      const [low, high] = this.seekTravel
      this.slider = clamp((p.x - low) / (high - low), 0, 1)
      app.flash('Seek to ' + clockText(this.slider * app.duration))
    } else if (pressed === 'balance') {
      this.setBalance(clicks === 2 ? 0 : (p.x - this.balanceCenter) / 32.5)
    } else if (/^band\d/.test(pressed)) {
      this.setGain(Number(pressed.slice(4)), clicks === 2 ? 0 : ((eqZero - p.y) * 12) / 35)
    }
  }
  clicked(id: string, event: Press) {
    if (this.showingThemes && this.themes.click(id)) return
    if (id === 'info') {
      super.clicked(id, event)
      return
    }
    const bar = this.queueBar
    if (bar) {
      if (id === 'up' || id === 'down') {
        this.scrollQueue(bar.position + (id === 'down' ? 1 : -1))
        return
      }
      if (id.startsWith('queue:')) {
        if (event.clicks === 2) {
          app.prepareTransport()
          app.playAt(Number(id.slice(6)))
        }
        return
      }
      if (id === 'thumb' || id === 'scroll') return
    }
    const { shift, ctrl } = event
    if (id === 'stop' && shift) app.fadeStop()
    else if (id === 'stop' && ctrl) app.action('after')
    else if ((id === 'previous' || id === 'next') && shift) app.action(id === 'previous' ? 'back' : 'forward')
    else if ((id === 'previous' || id === 'next') && ctrl) {
      app.prepareTransport()
      app.playAt(id === 'previous' ? 0 : app.prefs.queue.tracks.length - 1)
    } else if (id === 'open' && ctrl) app.action('url')
    else if (id === 'open' && shift) app.action('folder')
    else if (/^tab\d$/.test(id)) {
      this.configTab = Number(id.slice(3))
      if (this.configTab === 2) this.themes.select(app.themeIndex)
      this.eqFocused = this.configTab === 0
    } else super.clicked(id, event)
  }
  rightDown(event: Press) {
    const id = this.target(event.p)
    if (id === 'open') app.action('url')
    else if (id === 'visual') app.popup.open('Visualization', this, event.p)
    else super.rightDown(event)
  }
}

function linkShape(id: string, active: boolean) {
  const mark = new Path()
  if (id === 'open') {
    mark.add(polygon([[-4.2, 0.6], [0, -4.4], [4.2, 0.6]])).rect(rect(-4.2, 1.8, 8.4, 2.3))
  } else {
    // Both legends share a seven-unit cap height and a five-unit L.
    const pl = id === 'pl'
    cg.translate(pl ? -7.2 : -7.7, -4.2)
    if (pl) {
      mark
        .move(0, 8.4).line(0, 0).line(5.15, 0).curve(6.95, 1.9, 6.35, 0, 6.95, 0.7).line(6.95, 3)
        .curve(5.15, 4.9, 6.95, 4.2, 6.35, 4.9).line(2.05, 4.9).line(2.05, 8.4).close()
      mark.evenOdd = true
      mark.add(rounded(rect(2.05, 1.3, 2.95, 2.3), 0.5))
    } else {
      mark.add(polygon([
        [0, 8.4], [0, 0], [1.65, 0], [4.1, 3.7], [6.6, 0], [8.15, 0], [8.15, 8.4], [6.2, 8.4], [6.2, 3.35], [4.1, 6.3],
        [2, 3.35], [2, 8.4],
      ]))
    }
    const l = pl ? 8.4 : 9.6
    mark.add(polygon([[l, 0], [l + 2.05, 0], [l + 2.05, 7.1], [l + 6, 7.1], [l + 6, 8.4], [l, 8.4]]))
  }
  cg.translate(0, 0.55)
  mark.paint(shine('key').alpha(0.86))
  cg.translate(0, -0.55)
  if (!active && theme.isPreset) mark.paint(inks.key)
  else metal(mark, active ? [0x123987, 0x1d59ba, 0x2a60ac] : [0x05060c, 0x121520, 0x303341], active ? 'active' : 'keyInk')
}
