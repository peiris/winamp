import { drawScope } from './scope'
import { ticker } from './display'
import { pt, rect, type R } from './geometry'
import { clipped, line, Path, rounded } from './gfx'
import { hardware } from './hardware'
import { corner, groove, metal, metalKey, ornament, thumb, transportGlyph } from './metalwork'
import { clockText } from './model'
import { commands, type PlayerView } from './player'
import { app } from './state'
import { inks, shine, skin, theme } from './theme'
import { TickerLine } from './type'

// The skin fits a timer first, then a ticker, then the analyzer as the user widens the strip.
export const shadeDisplay = (view: PlayerView) => (view.w > 495 ? rect(359, 2.5, view.w - 427, 26.5) : rect(0, 0, 0, 0))

export function paintShade(view: PlayerView) {
  const { w, content } = view
  const art = theme.paint('windowshade', 'player', content, { colors: ['body'] }) !== 'none'
  if (!art) {
    const body = rounded(content.inset(0.5), corner(8.5))
    metal(body, [0xf7f9ff, 0xdce0e9, 0x969fb1, 0x5a6374, 0x788396])
    paintShelf()
    hardware('casing', content, { radius: corner(9.1) })
    body.edge(skin(0x121725), 1)
  }
  view.hit('drag', content)
  view.windowKey('system', rect(6.5, 4, 14.5, 13))
  commands().forEach(([i, id]) => {
    const x = [43, 69, 95.5, 122, 147.5][i]
    const size = i === 0 || i === 4 ? 19 : 23.5
    const down = view.pressed === id
    const hot = view.hover === id
    const active = view.isLit(id)
    const key = rect(x - size / 2, 15 - size / 2, size, size)
    if (metalKey(key, id, { family: 'transport', down, on: active, hot }) !== 'own') {
      transportGlyph(id, pt(x, down ? 15.5 : 14.9), { compact: true, active, down, hot })
    }
    view.hit(id, rect(29.5 + i * 26.5, 1, 26.5, 27.5))
  })
  view.paintVolume()
  view.paintLinks()
  view.tickerOverflows = false
  const display = shadeDisplay(view)
  if (display.w > 0) paintDisplay(view, display)

  // The original resize ridges stand between the LCD and window controls.
  const x = w - 63.5
  if (!art) {
    ornament('grip', null, rect(x - 1, 6, 10, 18), { colors: ['body'] }, () => {
      for (let i = 0; i < 4; i++) {
        const d = i * 2.5
        line(x + d, 7 + d, x + d, 23 - d, shine(), 1)
        line(x + d - 0.6, 6.5 + d, x + d - 0.6, 22 - d, skin(0x3c455b), 0.9)
      }
    })
  }
  view.hit('resize', rect(w - 67, 1, 15.5, 27.5))
  view.hit('resize', rect(w - 18, 20.5, 18, 9.5))
  view.windowKey('minimize', rect(w - 50, 4, 14.5, 13))
  view.windowKey('shade', rect(w - 35.5, 4, 14.5, 13))
  view.windowKey('quit', rect(w - 21, 4, 14.5, 13))
}

function paintShelf() {
  if (theme.paint('shelf', null, rect(153.5, 6, 207.5, 23), { colors: ['shelf'] }) !== 'none') return
  const shelf = new Path()
    .move(153.5, 29).curve(181, 6, 173, 29, 164.5, 6).line(336, 6).curve(361, 29, 353, 6, 344.5, 29).close()
  shelf.edge(skin(0x283041).alpha(0.42), 2.4)
  metal(shelf, [0xffffff, 0xe5e9f1, 0xc5ccdb, 0xb7bfce, 0xe1e5ef, 0xf0f3fa], 'shelf')
  shelf.edge(skin(0x404959), 0.8)
}

function paintDisplay(view: PlayerView, r: R) {
  const lcd = rect(r.x + 3.5, 5, r.w - 7, 17)
  const screen = rounded(lcd, 3.85)
  const frame = lcd.inset(-2.15)
  const art = theme.paint('miniDisplay', 'windowshade', frame, { colors: ['display', 'digits'] }) !== 'none'
  if (!art) {
    hardware('socket', frame, { radius: 6 })
    metal(screen, [0x152a54, 0x335594, 0x1a366a, 0x0c214c], 'display')
    screen.edge(skin(0x071431), 0.8)
  }
  screen.clipped(() => {
    if (!art) for (let y = 6.5; y <= 19; y += 2.5) line(lcd.x, y, lcd.maxX, y, skin(0xb1d1ff).alpha(0.11), 0.5)
    const remaining = app.prefs.remaining && app.duration > 0
    const time = remaining ? app.duration - app.elapsed : app.elapsed
    const clock = new TickerLine((remaining ? '-' : '') + clockText(time), true, { role: 'display' })
    const timer = rect(lcd.x, lcd.y, Math.min(lcd.w, Math.max(55, clock.width + 7)), lcd.h)
    clipped(timer, () => {
      const state = () => ({ text: clock.title, seconds: app.elapsed })
      ornament('clock', null, timer, { colors: ['digits'], state }, () =>
        clock.draw(timer.midX - clock.width / 2, timer.midY, inks.lcd))
    })
    view.hit('time', timer)
    let end = lcd.maxX - 3.5
    if (view.w > 687) {
      const analyzer = rect(end - 65, 5.5, 65, 15.5)
      drawScope(analyzer)
      view.hit('visual', analyzer)
      end -= 71
    }
    if (view.w > 519 && end - timer.maxX > 6) {
      const title = rect(timer.maxX + 2.5, lcd.y, end - timer.maxX - 2.5, lcd.h)
      ticker(view, title)
      view.hit('info', title)
    }
  })
  if (app.duration <= 0) return
  const [low, high] = view.seekTravel
  const center = low + view.seekFraction * (high - low)
  groove(rect(r.x + 2.5, 22, r.w - 5, 5.7), 'seek', center)
  thumb(rect(center - 11, 21.3, 21.5, 7), 'seek', view.pressed === 'seek')
  view.hit('seek', rect(r.x, 20.5, r.w, 9.5))
}
