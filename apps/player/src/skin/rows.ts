import { trackTime, type Track } from '../model'
import { app } from '../state'
import type { State } from '../theme'

export type RowKind = 'playlist' | 'player' | 'library' | 'sidebar' | 'browser' | 'dialog' | 'suggestion' | 'themes'
export const rowKinds: RowKind[] = [
  'playlist', 'player', 'library', 'sidebar', 'browser', 'dialog', 'suggestion', 'themes',
]
export const rowLayouts: RowKind[] = ['playlist', 'player', 'library']
export const rowConditions = ['selected', 'current', 'hovered', 'alternate']
export const rowActions = ['playRow', 'enqueueRow', 'removeRow', 'infoRow', 'bookmarkRow']
export const rowParts = ['cover', 'stars']

export class SkinRow {
  constructor(
    readonly index: number,
    readonly track: Track,
    readonly selected: boolean,
    readonly playing: boolean,
    readonly hovered: boolean,
  ) {}
  condition(name: string): boolean | null {
    switch (name) {
      case 'selected':
        return this.selected
      case 'current':
        return this.playing
      case 'hovered':
        return this.hovered
      case 'alternate':
        return this.index % 2 === 1
      default:
        return null
    }
  }
  get names() {
    const { title } = this.track
    const dash = title.indexOf(' - ')
    return dash < 0
      ? { artist: app.catalog.artist(this.track), title }
      : { artist: title.slice(0, dash), title: title.slice(dash + 3) }
  }
  get duration() {
    return app.catalog.duration(this.track) ?? (this.playing && app.duration > 0 ? app.duration : null)
  }
  text(name: string): string | null {
    const tags = app.catalog.tags(this.track)
    switch (name) {
      case 'title':
        return this.names.title
      case 'artist':
        return this.names.artist
      case 'song':
        return this.track.title
      case 'album':
      case 'year':
      case 'genre':
        return tags[name] ?? ''
      case 'number':
        return String(this.index + 1)
      case 'duration':
        return this.duration === null ? '' : trackTime(this.duration)
      case 'plays':
        return String(app.prefs.counts[this.track.url] ?? 0)
      case 'location':
        return app.location(this.track)
      default:
        return null
    }
  }
  get state(): State {
    const result: State = { index: this.index, rating: app.catalog.rating(this.track) }
    for (const name of ['title', 'artist', 'song', 'album', 'year', 'genre', 'duration']) {
      result[name] = this.text(name) ?? ''
    }
    const { duration } = this
    result.seconds = duration !== null && Number.isFinite(duration) ? duration : 0
    result.cover = app.catalog.art(this.track) !== null
    return result
  }
}
