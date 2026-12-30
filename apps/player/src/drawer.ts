import { frequencies } from './deck'
import { footerDisplay } from './footer'
import { pt, rect, type P, type R } from './geometry'
import { fill, line, oval, Path, polygon, rounded, type Color } from './gfx'
import { hardware } from './hardware'
import { caseMetal, corner, groove, icon, label, lamp, metal, metalKey, recess, thumb, triangle } from './metalwork'
import type { PlayerView } from './player'
import { scales } from './settings'
import { app } from './state'
import { inks, legible, skin, theme } from './theme'

export const eqZero = 245
const tabs = [['equalizer', 'EQUALIZER'], ['options', 'OPTIONS'], ['themes', 'COLOR THEMES']]

export function paintDrawer(view: PlayerView) {
  const { w, eqLeft } = view
  const frame = rect(10, 180, w - 20.5, 154)
  const art = theme.paint('drawer', null, frame, { colors: ['body'] }) !== 'none'
  if (!art) {
    const outer = rounded(frame, corner(8.65))
    outer.clipped(() => caseMetal(frame, 38.5))
    outer.edge(skin(0x181f2c), 0.95)
    hardware('casing', rect(10.55, 180, w - 21.1, 153.95), { radius: corner(8.65) })
  }
  const bounds = rect(eqLeft - 3.5, 180, 391, 132)
  const inner = theme.paint('drawerPanel', null, bounds, { colors: ['body', 'text'] })
  if (!art && inner === 'none') {
    const panel = rounded(bounds, 8.5)
    hardware('socket', rect(eqLeft - 6, 180, 396, 134.75), { radius: 11 })
    metal(panel, [0xbac3d5, 0xf8f9fc, 0xe3e7f0, 0xc7ceda, 0xf1f4f8])
    panel.edge(skin(0x444f63), 1)
    rounded(rect(eqLeft - 2.5, 181, 389, 129.5), 7).edge(skin(0xe4e9f6), 0.75)
  }
  let x = eqLeft + 8.5
  tabs.forEach(([part, name], i) => {
    const width = name.length * 7 + 29
    const id = 'tab' + i
    const selected = view.configTab === i
    const hot = view.hover === id
    const face = theme.paint('tab', part, rect(x, 312, width, 17), {
      down: view.pressed === id, on: selected, hot, colors: ['body', 'text'], ink: inks.case, state: () => ({ text: name }),
    })
    if (face === 'none') {
      const right = x + width
      const tab = new Path()
        .move(x, 312).line(x + 7, 326).curve(x + 12, 329, x + 8.5, 328.3, x + 9.5, 329).line(right - 12, 329)
        .curve(right - 7, 326, right - 9.5, 329, right - 8.5, 328.3).line(right, 312)
      tab.edge(skin(0x1a2238).alpha(0.35), 2.4)
      metal(tab, selected ? [0xf1f4f8, 0xfafcff, 0xd2d9e6] : [0x7a8499, 0xc3cbd9, 0xe3e7ee, 0x9da7ba])
      tab.edge(skin(0x333c50), 0.9)
      if (selected) fill(rect(x + 0.45, 311, width - 0.9, 2.5), skin(0xf1f4f8))
    }
    if (face !== 'own') {
      const ink = hot ? legible(skin(0x144c9c, 'text'), skin(0xd2d9e6)) : inks.case
      label(name, rect(x + 5, 312, width - 9.5, 17), 8.9, ink, { center: true, bold: true })
    }
    view.hit(id, rect(x + 3.5, 311, width - 7, 18))
    x += width - 0.6
  })
  recess(rect(w - 95, 315.5, 47, 17.5), 8.5)
  view.flapKey('config', pt(w - 71.5, 324.5), true)
  view.hit('config', rect(w - 96, 315.5, 49, 18))
  view.hit('resize', rect(w - 26.5, 306, 17, 23))
  if (view.configTab === 0) paintEqualizer(view)
  else if (view.configTab === 1) paintSettings(view)
  else view.themes.draw(view)
}

function paintSettings(view: PlayerView) {
  const { prefs } = app
  const columns = [view.eqLeft + 6, view.eqLeft + 194.5]
  const switches: [string, string, boolean][] = [
    ['peaks', 'Analyzer peaks', !prefs.hidePeaks], ['ticker', 'Scroll title', prefs.scrollTitle],
    ['thinBands', 'Thin bands', !!prefs.thinBands], ['time', 'Time remaining', prefs.remaining],
  ]
  switches.forEach(([id, name, on], i) => {
    const r = rect(columns[i % 2], 198 + Math.floor(i / 2) * 36, 183.5, 31)
    hardware('linkTray', r, { radius: 11 })
    const key = rect(r.maxX - 45.5, r.y + 6, 39.5, 19)
    const down = view.pressed === id
    const hot = view.hover === id
    const ink = legible(skin(hot ? 0x123e89 : 0x141c31, 'text'), skin(0xcbd2df))
    const mark = pt(r.x + 15.5, r.midY)
    icon(id, mark, 14, { down, on, hot, ink }, () => symbol(id, mark, ink))
    label(name, rect(r.x + 26.5, r.midY - 8, 98.5, 15.5), 11.5, ink, { as: id, on })
    lamp(pt(key.x - 8.5, r.midY), on)
    view.hit(id, r)
    const art = metalKey(key, id, { down, on, hot, sunk: on, state: () => ({ text: on ? 'ON' : 'OFF' }) })
    if (art === 'own') return
    const cy = r.midY + (down ? 0.5 : 0)
    const word = on ? legible(skin(0x102e73, 'keyInk'), skin(0xe9edf5, 'key')) : inks.key
    label(on ? 'ON' : 'OFF', rect(key.x, cy - 6.5, key.w, 13), 9.5, word, { center: true, bold: true })
  })
  paintScaling(view, rect(columns[0], 270, 372, 32.5))
}

function paintScaling(view: PlayerView, r: R) {
  hardware('linkTray', r, { radius: 11 })
  const inset = r.inset(6, 5)
  const lcd = rect(inset.x, inset.y, 72, inset.h)
  footerDisplay(lcd, 'SCALING', 'scaling')
  const slot = rect(lcd.maxX + 5, lcd.y, inset.maxX - lcd.maxX - 5, lcd.h)
  hardware('linkSocket', slot, { radius: 6.5 })
  const bank = slot.inset(2.05)
  const step = (bank.w + 1) / scales.length
  scales.forEach((scale, i) => {
    const id = 'scale' + i
    const on = app.prefs.scale === scale
    const down = view.pressed === id
    const hot = view.hover === id
    const face = rect(bank.x + i * step, bank.y, step - 1, bank.h)
    const text = scale * 100 + '%'
    view.hit(id, face.inset(-0.5, -5))
    if (hardware('linkCap', face, { id, radius: 4, down, on, hot, sunk: on, state: () => ({ text }) }) === 'own') return
    const y = face.midY + (down ? 0.5 : 0)
    lamp(pt(face.x + 12, y), on)
    const ink = legible(skin(on || hot ? 0x123e89 : 0x10182a, 'keyInk'), skin(0xe9edf5, 'key'))
    label(text, rect(face.x + 18, y - 7, face.w - 24, 14.5), 11, ink, { center: true, bold: true })
  })
}

function symbol(id: string, { x, y }: P, ink: Color) {
  if (id === 'ticker') {
    triangle(pt(x - 3.6, y), 4.1, 6.35, pt(-1, 0), ink)
    line(x, y - 3.95, x + 6, y - 3.95, ink, 1.45)
    line(x + 3, y - 3.95, x + 3, y + 3.95, ink, 1.55)
    line(x + 1.2, y + 3.95, x + 4.8, y + 3.95, ink, 1.3)
  } else if (id === 'time') {
    oval(rect(x - 5.05, y - 5.05, 10.1, 10.1)).edge(ink, 1.25)
    line(x, y - 3, x, y, ink, 1)
    line(x, y, x + 2.4, y + 1.2, ink, 1)
  } else {
    const thin = id === 'thinBands'
    const heights = thin ? [4, 7, 9, 6, 8, 5] : [5, 8, 6]
    const step = 12 / heights.length
    heights.forEach((height, i) => {
      const left = x - 6 + i * step
      fill(rect(left, y + 5 - height, step - 1, height), ink)
      if (!thin) fill(rect(left, y + 3 - height, step - 1, 1), ink)
    })
  }
}

function paintEqualizer(view: PlayerView) {
  const { eqLeft: x, balanceCenter } = view
  const { prefs } = app
  const slate = legible(skin(0x444e61, 'text'), skin(0xd2d9e6))
  const scaleInk = legible(skin(0xffffff, 'scale'), skin(0x858fa3), 3.5)
  const plain = theme.paint('equalizer', null, rect(x, 195, 384, 114), {
    on: prefs.eq, colors: ['body', 'text', 'scale'], ink: slate, state: () => ({ bands: frequencies }),
  }) === 'none'
  if (plain) {
    const base = new Path()
      .move(x + 7, 259).curve(x + 18, 249.5, x + 7, 252, x + 11, 249.5).line(x + 79, 249.5)
      .curve(x + 90, 260.5, x + 87.5, 249.5, x + 90, 252).line(x + 90, 276)
      .curve(x + 108, 293, x + 90, 287, x + 96, 293).line(x + 378, 293).line(x + 378, 305.5).line(x + 19, 305.5)
      .curve(x + 7, 294, x + 12, 305.5, x + 7, 301).close()
    metal(base, [0x748197, 0x929bad, 0x727e92])
    base.edge(skin(0xf8faff), 0.7)
    ;['L', 'R'].forEach((text, i) => {
      const start = x + 7 + i * 71
      rounded(rect(start, 199, 10, 9.5), 1.7).paint(skin(0x707b91))
      label(text, rect(start, 198.5, 10, 11.5), 7.9, scaleInk, { center: true, bold: true })
    })
    for (let i = -5; i <= 5; i++) {
      const height = 2.65 + Math.abs(i) * 0.9
      rounded(rect(balanceCenter + i * 5.5 - 2, 203.5 - height / 2, 3.95, height), 0.65).paint(slate.alpha(0.7))
    }
  }
  groove(rect(x + 7, 211, 80.5, 7), 'balance')
  const balance = balanceCenter + prefs.balance * 32.5
  const handle = thumb(rect(balance - 10, 209, 20.5, 11.5), 'balance', view.pressed === 'balance')
  if (handle === 'none') line(balance, 210, balance, 218.5, slate, 0.8)
  view.hit('balance', rect(x + 1, 198, 92.5, 25))
  paintFade(view, x)
  ;([['eq', 'ON', 30], ['autoEQ', 'AUTO', 44.5], ['presets', 'PRESETS', 65]] as const).forEach(([id, text, width], i) => {
    const r = rect(x + 15.5, 252 + i * 17, width, 16.7)
    const on = id === 'eq' ? prefs.eq : id === 'autoEQ' && prefs.autoEQ
    const down = view.pressed === id
    if (metalKey(r, id, { down, on, hot: view.hover === id, state: () => ({ text }) }) !== 'own') {
      label(text, r.offset(0, down ? 0.7 : 0), 9, inks.key, { center: true, bold: true })
    }
    if (i < 2) lamp(pt(r.maxX + 6.35, r.midY), on)
    view.hit(id, rect(r.x - 1, r.y, r.w + (i < 2 ? 14.5 : 2.5), 17))
  })
  if (plain) {
    for (let step = -12; step <= 12; step++) {
      const y = eqZero - (step * 35) / 12
      const length = step % 6 === 0 ? 5.05 : step % 3 === 0 ? 3.5 : 2.3
      line(x + 116.5, y, x + 116.5 + length, y, slate, 0.75)
      line(x + 157 - length, y, x + 157, y, slate, 0.75)
    }
  }
  for (const [gain, text, y] of [[12, '+12', 210], [0, '0', 245], [-12, '−12', 280]] as const) {
    const id = 'allBands:' + gain
    const r = rect(x + 121, y - 6, 31, 12)
    if (plain) {
      const ink = view.pressed === id || view.hover === id ? skin(0x174eba) : slate
      label(text + ' dB', r, 7.45, ink, { center: true, bold: true })
    }
    view.hit(id, r)
  }
  if (plain) {
    line(x + 161, eqZero, x + 373, eqZero, skin(0x818ca0), 0.75)
    label('PREAMP', rect(x + 92.5, 293, 66, 12.5), 8.5, scaleInk, { center: true, bold: true })
  }
  for (let i = 0; i <= 10; i++) {
    const cx = x + (i === 0 ? 106 : 168.5 + (i - 1) * 21.5)
    view.bandValue = (prefs.gains[i] + 12) / 24
    if (i > 0 && plain) {
      const hz = frequencies[i - 1]
      line(cx - 11, 293, cx - 11, 305, scaleInk, 0.6)
      label(hz >= 1000 ? hz / 1000 + 'K' : String(hz), rect(cx - 11, 293, 21.5, 12.5), 8.3, scaleInk, {
        center: true, bold: true,
      })
      if (i < 10) {
        for (let step = -12; step <= 12; step++) {
          const y = eqZero + (step * 35) / 12
          line(cx + 10, y, cx + 11.5, y, slate, 0.6)
        }
      }
    }
    if (hardware('channel', rect(cx - 6.25, 198, 12.5, 93.5), { id: 'band' }) === 'none') {
      metal(rounded(rect(cx - 1.7, 207.5, 3.35, 74.5), 1.7), [0x080f1c, 0x25344c, 0x737d8e], 'body', 0)
    }
    const cy = eqZero - (prefs.gains[i] * 35) / 12
    const id = 'band' + i
    thumb(rect(cx - 5.6, cy - 11.3, 11.15, 22.55), 'band', view.pressed === id)
    view.hit(id, rect(cx - 10, 198, 20.5, 96))
  }
}

function paintFade(view: PlayerView, x: number) {
  const { crossfade: on, fadeSeconds } = app.prefs
  recess(rect(x + 5, 223, 86.5, 24), 12)
  const down = view.pressed === 'cross'
  const hot = view.hover === 'cross'
  if (metalKey(rect(x + 7, 225.5, 26.5, 18), 'cross', { down, on, hot }) !== 'own') {
    const cy = down ? 235.3 : 234.5
    icon('crossfade', pt(x + 20, cy), 14, { down, on, hot }, () => {
      const ink = inks.key
      line(x + 12, cy - 1, x + 21.5, cy - 1, ink, 1)
      polygon([[x + 19, cy - 4.3], [x + 23, cy - 0.5], [x + 19, cy - 0.5]]).paint(ink)
      for (const dx of [15.5, 18, 20.5]) rounded(rect(x + dx, cy + 0.5, 1, 1), 0.3).paint(ink)
      line(x + 23, cy + 1, x + 26.5, cy + 1, ink, 1)
      polygon([[x + 27, cy + 0.5], [x + 23.5, cy + 0.5], [x + 23.5, cy + 4.3]]).paint(ink)
    })
  }
  lamp(pt(x + 39.5, 234), on)
  view.hit('cross', rect(x + 6, 224.5, 41, 20.5))
  const lcd = rect(x + 49, 226, 38.5, 17.5)
  const text = String(fadeSeconds)
  const fade = theme.paint('miniDisplay', 'fade', lcd, {
    on, colors: ['display', 'digits'], ink: inks.lcd, state: () => ({ text }),
  })
  if (fade === 'none') rounded(lcd, 8).paint(skin(0x101e3a, 'display'))
  if (fade !== 'own') label(text, rect(x + 60, 226, 17, 17.5), 11, inks.lcd.alpha(on ? 1 : 0.55), { center: true, bold: true })
  for (const [id, dx, d] of [['fadeDown', 49, -1], ['fadeUp', 75.5, 1]] as const) {
    const r = rect(x + dx, 226.1, 12, 17.65)
    const touch = { down: view.pressed === id, hot: on && view.hover === id, off: !on }
    const art = metalKey(r, id, touch)
    if (art !== 'own') {
      const center = pt(r.midX, r.midY + (touch.down ? 0.6 : 0))
      icon(id, center, 9, touch, () => triangle(center, 4, 6.35, pt(d, 0), inks.key))
    }
    if (on) view.hit(id, r.inset(-1))
    else if (art === 'none') rounded(r, 6).paint(skin(0x0b1b36).alpha(0.42))
  }
}
