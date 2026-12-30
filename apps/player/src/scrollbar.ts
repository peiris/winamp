import { clamp, pt, rect, type R } from './geometry'
import { fill, line } from './gfx'
import { icon } from './metalwork'
import type { Surface } from './surface'
import { skin, theme } from './theme'

export const barWidth = 17

// Positions are in the caller's units (rows for lists, points for text).
export class ScrollBar {
  constructor(
    readonly viewport: R,
    readonly page: number,
    readonly maximum: number,
    readonly position: number,
    readonly width = barWidth,
    readonly arrows = true,
  ) {}
  private get track() {
    const { viewport: v, width } = this
    const cap = this.arrows ? width : 0
    return rect(v.maxX, v.y + cap, width, v.h - 2 * cap)
  }
  get thumb() {
    const { track, width, page, maximum } = this
    const length =
      theme.content.art.get('scrollKey.thumb')?.handleLength(width) ??
      Math.max(8, width, (track.h * page) / Math.max(1, page + maximum))
    const y = track.y + ((track.h - length) * this.position) / Math.max(1, maximum)
    return rect(track.x, y, width, length)
  }
  draw(view: Surface) {
    const { width, track, viewport, position, maximum, thumb } = this
    if (width <= 0) return
    if (theme.paint('scrollTrack', null, track, { colors: ['list'] }) === 'none') fill(track, skin(0x142854, 'list'))
    if (this.arrows) {
      view.button('up', '', rect(track.x, viewport.y, width, width), position > 0)
      view.button('down', '', rect(track.x, track.maxY, width, width), position < maximum)
    }
    if (maximum > 0) view.hit('scroll', track)
    const art = view.button('thumb', '', thumb, maximum > 0)
    if (art === 'own' || maximum <= 0 || thumb.h < 22 || theme.hasArt('scrollKey.thumb')) return
    icon('thumb', pt(thumb.midX, thumb.midY), 10, {}, () => {
      for (const delta of [-3, 0, 3]) {
        const y = thumb.midY + delta
        line(thumb.x + 5, y, thumb.maxX - 5, y, skin(0x7e879b), 0.75)
        line(thumb.x + 5, y + 0.8, thumb.maxX - 5, y + 0.8, skin(0xf7f8fb), 0.75)
      }
    })
  }
  pageTarget(y: number) {
    return clamp(this.position + (y < this.thumb.y ? -this.page : this.page), 0, this.maximum)
  }
  dragTarget(y: number, grab: number) {
    const distance = Math.max(1, this.track.h - this.thumb.h)
    return clamp(((y - this.track.y - grab) * this.maximum) / distance, 0, this.maximum)
  }
}
