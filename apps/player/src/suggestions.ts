import { clamp, pt, rect, type R } from './geometry'
import { fill, line, rounded, textWidth } from './gfx'
import type { LibraryView } from './library'
import { gradient, icon, label, metal, ornament, triangle } from './metalwork'
import { linkTrack, trackTime, youtube, type Track } from './model'
import { music } from './online'
import { magnifier } from './searchbar'
import { app } from './state'
import { skinFont } from './surface'
import { inks, skin } from './theme'

const rowHeight = 21.5

function paintPopup(panel: R) {
  ornament('popup', null, panel, { colors: ['body', 'list'] }, () => {
    const rim = rounded(panel, 3.5)
    metal(rim, [0xaab6ca, 0xf1f5ff, 0x939fb5])
    rim.edge(skin(0x11192d), 0.9)
    const well = rounded(panel.inset(2.5), 1.55)
    metal(well, [0x132d5b, 0x1c3d7d, 0x18366b], 'list')
    well.edge(skin(0x050f25), 0.8)
  })
}
function paintChoice(row: R, down: boolean) {
  gradient(row, 0x7497d4, down ? 0x355d9b : 0x5176b7, 'selection')
  line(row.x + 1, row.y + 0.4, row.maxX - 1, row.y + 0.4, skin(0xaac5ef), 0.6)
}
const indexOf = (prefix: string, id: string, count: number) => {
  const i = id.startsWith(prefix) ? Number(id.slice(prefix.length)) : -1
  return i >= 0 && i < count ? i : null
}

export class SearchSuggestions {
  items: string[] = []
  private selected: number | null = null
  private lookup: AbortController | null = null
  private timer = 0

  index(id: string) {
    return indexOf('suggestion:', id, this.items.length)
  }
  highlight(id: string) {
    this.selected = this.index(id) ?? this.selected
  }
  dismiss(view: LibraryView) {
    clearTimeout(this.timer)
    this.lookup?.abort()
    this.lookup = null
    this.selected = null
    if (!this.items.length) return
    this.items = []
    view.invalidate()
  }
  update(view: LibraryView) {
    this.dismiss(view)
    const query = view.search.text
    if (!query || query.startsWith('/') || query.includes('://') || /^www\./i.test(query) || linkTrack(query)) return
    const { signal } = (this.lookup = new AbortController())
    this.timer = window.setTimeout(async () => {
      const found = await music.suggestions(query, signal).catch(() => [])
      if (signal.aborted || !view.search.isFocused || view.search.text !== query) return
      const recent = app.prefs.recent.filter(track =>
        youtube(track.url) && track.title.toLocaleLowerCase().includes(query.toLocaleLowerCase()))
      const unique = new Map([...found, ...recent.map(track => track.title)].map(text => [text.trim().toLowerCase(), text.trim()]))
      this.items = [...unique.values()].filter(Boolean).slice(0, 6)
      this.selected = null
      view.invalidate()
    }, 200)
  }
  submit(index: number, view: LibraryView, enqueue: boolean) {
    const query = this.items[index]
    this.dismiss(view)
    view.findMusic(query, enqueue)
  }
  key(event: KeyboardEvent, view: LibraryView) {
    const count = this.items.length
    if (event.key === 'Escape' && count) {
      this.dismiss(view)
      return true
    }
    if (!count) return false
    if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      const down = event.key === 'ArrowDown'
      this.selected = ((this.selected ?? (down ? -1 : 0)) + (down ? 1 : -1) + count) % count
      view.hover = ''
      view.invalidate()
      return true
    }
    if (event.key === 'Tab' || (event.key === 'Enter' && this.selected !== null)) {
      this.submit(this.selected ?? 0, view, event.shiftKey)
      return true
    }
    return false
  }
  draw(view: LibraryView) {
    if (!this.items.length) return
    const bar = view.searchBar
    const left = bar.submit.x
    const panel = rect(left - 2.5, bar.bounds.maxY - 1, bar.bounds.maxX - left + 1, this.items.length * rowHeight + 6)
    const interior = panel.inset(2.5)
    paintPopup(panel)
    this.items.forEach((text, index) => {
      const id = 'suggestion:' + index
      const row = rect(left, interior.y + 0.5 + index * rowHeight, interior.w, rowHeight)
      const down = view.pressed === id
      const on = this.selected === index || down
      view.hit(id, row)
      if (view.paintLine('suggestion', row, text, { on, down, index }, () => {
        if (on) paintChoice(row, down)
      })) return
      magnifier(rect(left, row.y, bar.submit.w, rowHeight), inks.row(on))
      const { x } = bar.text
      label(text, rect(x, row.y, row.maxX - x - 7, rowHeight), 13, inks.row(on), { font: skinFont('text', 13) })
    })
  }
}

// Songs from YouTube appear under the playlist's search field while typing. Choosing one adds it to the
// end of the playlist, and the list stays open for the next.
export class PlaylistSearch {
  private items: Track[] = []
  private message = ''
  private selected = 0
  private query = ''
  private chooseFirst = false
  private lookup: AbortController | null = null
  get isOpen() {
    return this.items.length > 0 || this.message !== ''
  }
  index(id: string) {
    return indexOf('result:', id, this.items.length)
  }
  highlight(id: string) {
    this.selected = this.index(id) ?? this.selected
  }
  dismiss(view: LibraryView) {
    this.lookup?.abort()
    this.lookup = null
    this.query = ''
    this.chooseFirst = false
    if (!this.isOpen) return
    this.items = []
    this.message = ''
    view.invalidate()
  }
  update(view: LibraryView, wait = true) {
    const { text } = view.search
    if (text === this.query) return
    this.lookup?.abort()
    this.chooseFirst = false
    if (!text || linkTrack(text) || text.includes('://')) {
      this.dismiss(view)
      return
    }
    this.query = text
    if (!this.items.length) this.message = 'Searching YouTube...'
    view.invalidate()
    const { signal } = (this.lookup = new AbortController())
    void this.find(text, view, wait ? 250 : 0, signal)
  }
  private async find(text: string, view: LibraryView, wait: number, signal: AbortSignal) {
    await new Promise(resolve => setTimeout(resolve, wait))
    if (signal.aborted) return
    try {
      const [songs, videos] = await Promise.all([
        music.search(text, 'Songs', signal), music.search(text, 'Videos', signal).catch(() => ({ items: [] as Track[] })),
      ])
      const films = videos.items.slice(0, Math.max(3, 8 - songs.items.length))
      const all = [...songs.items.slice(0, 8 - films.length), ...films]
      this.items = [...new Map(all.map(track => [track.url, track])).values()]
      this.message = this.items.length ? '' : 'No songs found'
    } catch (error) {
      if (signal.aborted) return
      this.items = []
      this.message = (error as Error).message
    }
    if (signal.aborted) return
    this.selected = 0
    this.lookup = null
    view.invalidate()
    if (this.chooseFirst && this.items.length) this.choose(0, view)
    this.chooseFirst = false
  }
  submit(view: LibraryView) {
    const { text } = view.search
    const link = linkTrack(text)
    if (link) {
      void app.add([link], false)
      view.reveal(view.rows.length - 1)
      view.search.input.value = ''
      this.dismiss(view)
    } else if (text.includes('://')) {
      app.flash('Invalid media URL', 4)
    } else if (text) {
      this.update(view, false)
      if (this.lookup) this.chooseFirst = true
      else if (this.items.length) this.choose(this.selected, view)
    }
  }
  private place(track: Track) {
    return app.prefs.queue.tracks.findLastIndex(other => other.url === track.url)
  }
  choose(index: number, view: LibraryView, play = false) {
    const track = this.items[index]
    if (!track) return
    this.selected = index
    if (this.place(track) < 0) {
      void app.add([track], false)
      view.reveal(view.rows.length - 1)
    }
    if (play) app.playAt(this.place(track))
    view.invalidate()
  }
  key(event: KeyboardEvent, view: LibraryView) {
    const count = this.items.length
    switch (event.key) {
      case 'Escape':
        if (this.isOpen) this.dismiss(view)
        else view.search.input.blur()
        return true
      case 'ArrowDown':
      case 'ArrowUp':
        if (count) {
          this.selected = (this.selected + (event.key === 'ArrowDown' ? 1 : -1) + count) % count
          view.hover = ''
          view.invalidate()
        } else {
          this.update(view, false)
        }
        return true
      case 'Enter':
        this.submit(view)
        return true
    }
    return false
  }
  draw(view: LibraryView) {
    if (!this.isOpen) return
    const { bounds } = view.searchBar
    const room = Math.max(1, Math.floor((view.listBottom - bounds.maxY - 6) / rowHeight))
    const count = clamp(this.items.length, 1, room)
    const panel = rect(view.left - 2.5, bounds.maxY - 1, bounds.maxX - view.left + 2.5, count * rowHeight + 6)
    const interior = panel.inset(2.5)
    const font = skinFont('text', 13)
    paintPopup(panel)
    view.hit('results', panel)
    if (!this.items.length) {
      label(this.message, interior.inset(9, 0), 13, inks.row(false), { font, as: 'message' })
      return
    }
    this.items.slice(0, count).forEach((track, index) => {
      const id = 'result:' + index
      const row = rect(interior.x, interior.y + 0.5 + index * rowHeight, interior.w, rowHeight)
      const down = view.pressed === id
      const on = this.selected === index || down
      const added = this.place(track) >= 0
      const time = track.duration === undefined ? '' : trackTime(track.duration)
      view.hit(id, row)
      const more = { duration: time, added, video: !!track.video }
      if (view.paintLine('suggestion', row, track.title, { on, down, index, more }, () => {
        if (on) paintChoice(row, down)
      })) return
      const ink = inks.row(on)
      const x = row.x + 13
      const y = row.midY
      icon(added ? 'added' : 'add', pt(x, y), 12, { ink }, () => {
        if (added) {
          line(x - 4.2, y, x - 1.2, y + 3.2, ink, 1.7)
          line(x - 1.2, y + 3.2, x + 4.2, y - 3.6, ink, 1.7)
        } else {
          fill(rect(x - 4.25, y - 0.75, 8.5, 1.5), ink)
          fill(rect(x - 0.75, y - 4.25, 1.5, 8.5), ink)
        }
      })
      let end = row.maxX - 8
      if (time) {
        const width = Math.ceil(textWidth(time, font))
        label(time, rect(end - width, row.y, width + 1, row.h), 13, ink, { font })
        end -= width + 8
      }
      if (track.video) {
        icon('clip', pt(end - 5.5, y), 12, { ink }, () => {
          rounded(rect(end - 11, y - 4, 11, 8), 1).edge(ink, 1)
          triangle(pt(end - 5.3, y), 3.4, 4.2, pt(1, 0), ink)
        })
        end -= 18
      }
      label(track.title, rect(row.x + 26, row.y, end - row.x - 26, row.h), 13, ink, { font })
    })
  }
}
