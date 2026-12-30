import { paintArt } from './cover'
import { rect } from './geometry'
import { label } from './metalwork'
import type { Track } from './model'
import { drawGlass } from './searchbar'
import { app } from './state'
import { Surface } from './surface'
import { inks, theme } from './theme'
import type { Press } from './view'
import { AmpWindow } from './window'

const standard = { w: 330, h: 84 }

class Card extends Surface {
  track: Track | null = null
  get skinWindow() {
    return 'notification' as const
  }
  get subject() {
    return this.track
  }
  protected paint() {
    const { track, content, w } = this
    if (!track) return
    this.hit('drag', content)
    if (theme.paint('window', 'notification', content, { colors: ['display', 'digits'], track }) === 'none') drawGlass(content)
    paintArt(track, rect(11, 11, 62, 62))
    const tags = app.catalog.tags(track)
    const width = w - 98
    label(tags.title ?? '', rect(84, 14, width, 20), 15, inks.lcd, { bold: true, as: 'title' })
    label(tags.artist ?? '', rect(84, 34, width, 18), 13, inks.lcd.alpha(0.92), { as: 'artist' })
    label(tags.album ?? '', rect(84, 51, width, 17), 12, inks.lcd.alpha(0.72), { as: 'album' })
  }
  down(event: Press) {
    if (['drag', '', 'resize'].includes(this.target(event.p))) this.pressed = 'drag'
    else super.down(event)
  }
  drag() {}
  up(event: Press) {
    if (this.pressed !== 'drag') {
      super.up(event)
      return
    }
    this.pressed = ''
    app.notifier.hide()
    app.reopen()
  }
  rightDown() {
    app.notifier.hide()
  }
}

// The song card shows inside the page. When the page is hidden, the system shows the song.
export class Notifier {
  readonly card = new Card()
  readonly window = new AmpWindow('Song', standard)
  private timer = 0

  constructor() {
    this.window.setSurface(this.card)
    this.window.element.classList.add('card')
    this.window.element.style.zIndex = '900000'
  }
  announce(track: Track) {
    if (!app.prefs.notifications || app.fullscreen) return
    if (document.hidden) {
      if ('Notification' in window && Notification.permission === 'granted') {
        const tags = app.catalog.tags(track)
        try {
          new Notification(tags.title ?? track.title, {
            body: [tags.artist, tags.album].filter(Boolean).join('\n'), tag: 'winamp', silent: true,
          }).onclick = () => window.focus()
        } catch {}
      }
      return
    }
    if (document.hasFocus() && app.main.visible) return
    this.card.track = track
    const { window: panel } = this
    const plan = this.card.skinPlan
    panel.resize(plan?.size ?? standard)
    const [down, across] = plan?.corner ?? ['bottom', 'right']
    const { viewport } = app
    const { w, h } = panel.frame
    const x = across === 'left' ? viewport.x + 16 : across === 'center' ? viewport.midX - w / 2 : viewport.maxX - w - 16
    panel.moveTo(x, down === 'top' ? viewport.y + 16 : viewport.maxY - h - 16)
    const away = !plan?.slides ? '0 0'
      : across === 'left' ? `${-w - 16}px 0`
        : across === 'center' ? `0 ${down === 'top' ? -h - 16 : h + 16}px` : `${w + 16}px 0`
    panel.element.style.setProperty('--away', away)
    panel.show(false)
    app.script?.fire('notification')
    requestAnimationFrame(() => panel.element.classList.add('shown'))
    clearTimeout(this.timer)
    this.timer = globalThis.setTimeout(() => this.hide(), (plan?.seconds ?? 4) * 1000) as unknown as number
  }
  hide() {
    clearTimeout(this.timer)
    const { element } = this.window
    element.classList.remove('shown')
    this.timer = globalThis.setTimeout(() => this.window.hide(), 400) as unknown as number
  }
}
