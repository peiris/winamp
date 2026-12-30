import { rect, type R } from './geometry'
import { cg, fill, outline, oval } from './gfx'
import { ornament } from './metalwork'
import type { Track } from './model'
import { app } from './state'
import { inks, skin, theme, type SkinPart } from './theme'

const colors: SkinPart[] = ['display', 'digits']

export function paintArt(track: Track, r: R) {
  const image = app.catalog.art(track)
  if (!image && theme.paint('cover', 'empty', r, { colors, track }) !== 'none') return
  const scripted = theme.isScripted('cover')
  if (image && scripted && theme.paint('cover', null, r, { colors, track }) === 'own') return
  if (image) {
    cg.imageSmoothingQuality = 'high'
    cg.drawImage(image, r.x, r.y, r.w, r.h)
  } else {
    fill(r, skin(0x142851, 'display'))
    const ink = inks.lcd.alpha(0.55)
    const unit = r.w / 20
    for (const x of [7.5, 13.5]) {
      oval(rect(r.x + (x - 2.6) * unit, r.y + 12 * unit, 4 * unit, 3 * unit)).paint(ink)
      fill(rect(r.x + (x + 0.6) * unit, r.y + 5 * unit, 0.9 * unit, 8.5 * unit), ink)
    }
    fill(rect(r.x + 8.1 * unit, r.y + 4.6 * unit, 6.9 * unit, 1.9 * unit), ink)
  }
  if (scripted || theme.paint('cover', null, r, { colors, track }) === 'none') outline(r, skin(0x0a1326))
}

export function paintCover(track: Track | null, r: R) {
  if (track) paintArt(track, r)
  else ornament('cover', 'empty', r, { colors }, () => {})
}
