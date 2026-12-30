import { columnName, type Column, type ColumnWidth } from './catalog'
import { paintArt } from './cover'
import { ask } from './dialog'
import { Field } from './field'
import { files } from './files'
import { Footer, footerBank, footerDisplay, footerHeight, footerSocket, footerTrim } from './footer'
import { clamp, pt, rect, type P, type R } from './geometry'
import { arialBold, clipped, fill, line, outline, rounded, textWidth, white, type Color } from './gfx'
import { hardware } from './hardware'
import { corner, grip, icon, label, metal, ornament, star } from './metalwork'
import { isFile, linkTrack, makeTrack, trackTime, youtube, type Track } from './model'
import { music, radioStations, shoutcast, type MusicFilter } from './online'
import { barWidth, ScrollBar } from './scrollbar'
import { SearchBar } from './searchbar'
import { controls } from './skin/layout'
import { SkinRow } from './skin/rows'
import { app, startWidth } from './state'
import { PlaylistSearch, SearchSuggestions } from './suggestions'
import { skinFont, Surface } from './surface'
import { inks, skin, theme, type SkinPart, type State } from './theme'
import { TickerLine } from './type'
import type { Press } from './view'

const lists = ['Online Media', 'YouTube', 'Radio Browser', 'SHOUTcast', 'Bookmarks', 'Playlists', 'Podcasts']
const compare = new Intl.Collator(undefined, { numeric: true, sensitivity: 'base' }).compare
const holds = (text: string, wanted: string) => text.toLocaleLowerCase().includes(wanted.toLocaleLowerCase())
const range = (from: number, to: number) => Array.from({ length: Math.max(0, to - from + 1) }, (_, i) => from + i)
const describe = (name: string, text: string, x: number, width: number): State => ({ name, text, x, width })
const day = new Intl.DateTimeFormat(undefined, { dateStyle: 'short' })
const numeric: Column[] = ['length', 'rating', 'year', 'number', 'plays', 'played', 'added']
const unloaded = 'Couldn’t load stations. Click Reload to try again.'

interface Group {
  id: string
  name: string
  items: { id: string; name: string }[]
}

export class LibraryView extends Surface {
  expandedHeight: number | null = null
  section = 'YouTube'
  offset = 0
  filter = ''
  rows: Track[] = []
  anchor = 0
  navTarget = ''
  readonly search = new Field('Search YouTube')
  readonly suggestions = new SearchSuggestions()
  readonly additions = new PlaylistSearch()
  podcastResults: Track[] | null = null
  private wantedSidebar = 163
  private split = 0.48
  private horizontal = 0
  private queueWidth = 0
  private grab = 0
  private horizontalThumb = rect(0, 0, 0, 0)
  private queueIndexes: number[] = []
  private treeOffset = 0
  private groups: string[][] = [[], []]
  private chosen: (string | null)[] = [null, null]
  private paneOffset = [0, 0]
  private picks = new Set<number>()
  private sortColumn = ''
  private ascending = true
  private stations: Track[] = []
  private servers: Track[] = []
  private serverDetails = new Map<string, string>()
  private loading = ''
  private lookup: AbortController | null = null
  private nextPage: string | null = null
  private musicFilter: MusicFilter = 'Songs'
  private results: Track[] | null = null
  private resultMessage = ''
  private enqueueResults = false
  private pendingResult = false
  private dragIndex: number | null = null
  private readonly collapsed = new Set<string>()
  private wheelRest = 0

  constructor(readonly isQueue: boolean) {
    super()
    const { input } = this.search
    input.oninput = () => {
      this.invalidate()
      if (isQueue) this.additions.update(this)
      else if (this.section !== 'Podcasts' && this.section !== 'SHOUTcast') this.suggestions.update(this)
    }
    input.onfocus = () => app.focus(this)
    input.onblur = () =>
      setTimeout(() => {
        if (this.search.isFocused || this.suggestions.index(this.pressed) !== null || this.pressed.startsWith('result')) return
        this.closeSearches()
      })
  }
  private closeSearches() {
    this.suggestions.dismiss(this)
    this.additions.dismiss(this)
  }
  get skinWindow() {
    return this.isQueue ? (this.expandedHeight === null ? 'playlist' : null) : 'library'
  }

  clearPanes() {
    this.chosen = [null, null]
  }
  get selected() {
    return this.picks
  }
  set selected(next: Set<number>) {
    const same = next.size === this.picks.size && [...next].every(i => this.picks.has(i))
    this.picks = new Set([...next].sort((a, b) => a - b))
    if (this.showingResults && !same) this.pendingResult = !this.enqueueResults && next.size > 0
    this.invalidate()
  }
  select(indexes: number[]) {
    this.selected = new Set(indexes)
    if (indexes.length === 1) this.anchor = indexes[0]
  }
  get selectedTracks() {
    return [...this.picks].flatMap(i => this.rows[i] ?? [])
  }
  selectTrack(track: Track) {
    const i = this.rows.findIndex(row => row.url === track.url)
    if (i >= 0) this.reveal(i)
  }

  get sidebar() {
    return Math.min(this.wantedSidebar, Math.max(139, this.w - 456))
  }
  get showingResults() {
    return this.section === 'YouTube' && this.results !== null
  }
  get searchBar() {
    const wantsModes = !this.isQueue && this.section === 'YouTube'
    const prompt = this.isQueue ? 'Search YouTube'
      : ({ Podcasts: 'Search podcasts', SHOUTcast: 'Search SHOUTcast' }[this.section] ?? 'Search YouTube')
    const own = this.skinLayout?.part('search')
    return own
      ? new SearchBar(own.frame, prompt, wantsModes)
      : SearchBar.above(this.isQueue ? 193 : this.left, this.w, prompt, wantsModes)
  }
  private get showsSearch() {
    return this.expandedHeight === null && (!this.skinLayout || !!this.skinLayout.part('search'))
  }
  private get listPart() {
    return this.skinLayout?.part('list')
  }
  private get barWidth() {
    return this.listPart?.bar ?? barWidth
  }
  get left() {
    return this.listPart?.frame.x ?? (this.isQueue ? 9.5 : this.sidebar + 13)
  }
  private get listTop() {
    const part = this.listPart
    if (part) return part.frame.y + (this.isQueue ? 0 : 26.5)
    return this.isQueue ? 48 : 73
  }
  get top() {
    return this.listTop + this.paneHeight
  }
  get listBottom() {
    return (this.listPart?.frame.maxY ?? this.h - footerHeight) - (this.isQueue ? 0 : 15.5)
  }
  private get rowHeight() {
    const own = theme.content.heights[this.isQueue ? 'playlist' : 'library']
    return own ?? ((this.isQueue && this.listPart?.row) || (this.isQueue ? 16 : 19))
  }
  private get tableWidth() {
    return Math.max(1, (this.listPart?.frame.maxX ?? this.w - 9.5) - this.barWidth - this.left)
  }
  private get tableRect() {
    return rect(this.left, this.top, this.tableWidth, this.listBottom - this.detailHeight - this.top)
  }
  get visibleCount() {
    return Math.max(1, Math.floor((this.tableRect.h - 1) / this.rowHeight))
  }
  private get maxOffset() {
    return Math.max(0, this.rows.length - this.visibleCount)
  }
  private get resultsWidth() {
    return this.tableWidth + this.barWidth
  }
  private get verticalBar() {
    return new ScrollBar(
      this.tableRect, this.visibleCount, this.maxOffset, this.offset, this.barWidth, this.listPart?.arrows ?? true)
  }
  private get columns() {
    const { tableWidth } = this
    if (this.isCatalog) return Math.max(tableWidth, this.shownColumns.reduce((sum, c) => sum + c.width, 0))
    return this.showingResults ? tableWidth : Math.max(tableWidth, this.isQueue ? this.queueWidth : 1002)
  }
  private get titleWidth() {
    const { tableWidth } = this
    if (this.showingResults) return tableWidth - 84
    return Math.min(Math.floor(this.columns * this.split), Math.max(Math.min(252, tableWidth), tableWidth - 144))
  }
  private get divider() {
    return this.left + this.titleWidth - this.horizontal
  }

  private scrollTo(offset: number) {
    this.offset = clamp(Math.round(offset), 0, this.maxOffset)
    this.invalidate()
    void this.loadMore()
  }
  private clearSearch() {
    this.closeSearches()
    this.search.input.value = ''
    if (this.section === 'Podcasts') this.findPodcasts('')
    if (this.section === 'SHOUTcast') void this.findStations('')
    if (this.showingResults) {
      this.resetMusic()
      this.offset = 0
      this.filter = ''
      this.rebuild()
    }
    this.invalidate()
    this.search.focus()
  }
  submit(enqueue = false) {
    if (this.isQueue) {
      this.search.focus()
      this.additions.submit(this)
      return
    }
    this.suggestions.dismiss(this)
    const { text } = this.search
    if (this.section === 'Podcasts' || this.section === 'SHOUTcast') {
      if (text) this.search.input.blur()
      if (this.section === 'Podcasts') this.findPodcasts(text)
      else void this.findStations(text)
      return
    }
    if (!text) {
      if (this.showingResults) this.clearSearch()
      else this.search.focus()
      return
    }
    this.search.input.blur()
    app.enter(text, enqueue)
  }
  private resetMusic() {
    this.lookup?.abort()
    this.lookup = null
    this.results = null
    this.nextPage = null
    this.pendingResult = false
    this.enqueueResults = false
    this.selected = new Set()
  }
  findMusic(text: string, enqueue: boolean) {
    this.lookup?.abort()
    this.results = []
    this.nextPage = null
    this.enqueueResults = enqueue
    this.resultMessage = 'Searching YouTube...'
    this.search.input.value = text
    this.choose('YouTube', false)
    this.search.input.blur()
    const { signal } = (this.lookup = new AbortController())
    music.search(text, this.musicFilter, signal).then(page => {
      if (signal.aborted) return
      this.lookup = null
      this.nextPage = page.next
      this.results = page.items
      this.resultMessage = 'No playable results. Try a different search.'
      this.rebuild()
      if (this.rows.length) this.reveal(0)
    }, (error: Error) => {
      if (signal.aborted) return
      this.resultMessage = error.message
      this.rebuild()
    })
  }
  private async loadMore() {
    const token = this.nextPage
    if (!this.showingResults || this.filter || this.lookup || !token || this.offset + 2 * this.visibleCount <= this.rows.length) {
      return
    }
    const { signal } = (this.lookup = new AbortController())
    const page = await music.more(token, signal).catch(() => null)
    if (signal.aborted) return
    this.lookup = null
    if (!page || !this.results) return
    const seen = new Set(this.results.map(track => track.url))
    const fresh = page.items.filter(track => !seen.has(track.url))
    this.nextPage = fresh.length ? page.next : null
    this.results.push(...fresh)
    this.rebuild()
  }
  activateMusic(enqueue: boolean) {
    this.perform(enqueue || this.enqueueResults ? 'enqueue' : 'playSelection')
  }
  // Capture the visible sort/filter order only when playback is requested.
  // Browsing a second search must never replace an active queue.
  cueResults(explicit = false) {
    const [index] = this.picks
    if (!this.showingResults || !(explicit || this.pendingResult) || !this.rows[index]) return false
    const single = this.picks.size === 1
    const { queue } = app.prefs
    queue.tracks = (single ? this.rows : this.selectedTracks).map(track => ({ ...track }))
    queue.select(single ? index : 0)
    this.pendingResult = false
    return true
  }
  followPlayback(track: Track) {
    if (this.showingResults) this.selectTrack(track)
    this.pendingResult = false
  }

  rebuild() {
    const { prefs, catalog } = app
    if (this.isQueue) {
      this.rows = prefs.queue.tracks
      const font = arialBold(11)
      const widest = this.rows.length > 2000 ? 0 : Math.max(0, ...this.rows.map((t, i) => textWidth(`${i + 1}.  ${t.title}`, font)))
      this.queueWidth = Math.ceil(widest) + 76
    } else {
      const chosen = this.selectedTracks.map(track => track.url)
      const all = this.sectionRows()
      this.rows = all
      if (this.paneHeight > 0) this.browse()
      const rows = this.rows
      // Sorting or filtering must preserve the identity of duplicate queue entries.
      let indexes = rows.map((_, i) => i)
      const { filter } = this
      if (filter) {
        indexes = indexes.filter(i =>
          holds(rows[i].title, filter) || holds(this.detail(rows[i]), filter) ||
          (this.isCatalog && Object.values(catalog.tags(rows[i])).some(text => holds(text, filter))))
      }
      if (this.isCatalog && this.sortColumn) {
        indexes = this.sorted(indexes, this.sortColumn as Column)
      } else if (this.sortColumn) {
        const way = this.ascending ? 1 : -1
        const byTitle = this.sortColumn === 'title'
        indexes.sort((a, b) => {
          if (this.showingResults && !byTitle) return way * ((rows[a].duration ?? 0) - (rows[b].duration ?? 0))
          return way * (byTitle ? compare(rows[a].title, rows[b].title) : compare(this.detail(rows[a]), this.detail(rows[b])))
        })
      }
      this.queueIndexes = this.section === 'Playlists' || this.savedPlaylist ? indexes : []
      this.rows = indexes.map(i => rows[i])
      if (this.selectedTracks.map(track => track.url).join('\n') !== chosen.join('\n')) {
        const remaining = new Map<string, number>()
        for (const url of chosen) remaining.set(url, (remaining.get(url) ?? 0) + 1)
        this.picks = new Set(this.rows.flatMap((track, i) => {
          const count = remaining.get(track.url) ?? 0
          remaining.set(track.url, count - 1)
          return count > 0 ? [i] : []
        }))
        this.anchor = [...this.picks][0] ?? 0
      }
    }
    this.offset = clamp(this.offset, 0, this.maxOffset)
    this.picks = new Set([...this.picks].filter(i => i < this.rows.length))
    this.horizontal = clamp(this.horizontal, 0, Math.max(0, this.columns - this.tableWidth))
    this.invalidate()
  }
  private sectionRows(): Track[] {
    const { library, recent, bookmarks, queue, counts } = app.prefs
    switch (this.section) {
      case 'Bookmarks':
        return bookmarks
      case 'Playlists':
        return queue.tracks
      case 'Radio Browser':
        return this.stations
      case 'SHOUTcast':
        return this.servers
      case 'Recently Played':
        return recent
      case 'Recently Added':
        return [...library].reverse()
      case 'Never Played':
        return library.filter(track => !counts[track.url])
      case 'Most Played':
        return [...recent].sort((a, b) => (counts[b.url] ?? 0) - (counts[a.url] ?? 0))
      case 'YouTube':
        return this.results ?? recent.filter(track => youtube(track.url))
      case 'Offline':
        return library.filter(track => !isFile(track)).reverse()
      case 'Audio':
      case 'Local Library':
        return library
      default:
        return this.catalogRows()
    }
  }
  reveal(i: number) {
    if (i < 0) return
    if (i < this.offset) this.offset = i
    if (i >= this.offset + this.visibleCount) this.offset = Math.max(0, i - this.visibleCount + 1)
    this.select([i])
    void this.loadMore()
  }
  choose(name: string, focusSearch = true) {
    this.suggestions.dismiss(this)
    if (name === 'Online Media') name = 'YouTube'
    if (this.section !== name) {
      this.chosen = [null, null]
      this.paneOffset = [0, 0]
      this.podcastResults = null
      if (name !== 'YouTube') this.search.input.value = ''
    }
    this.selected = new Set()
    this.offset = this.horizontal = this.anchor = 0
    this.filter = this.sortColumn = ''
    this.section = name
    this.revealSection()
    if (name !== 'YouTube') {
      this.resetMusic()
      this.musicFilter = 'Songs'
    }
    if (name === 'Radio Browser' && !this.stations.length) void this.loadRadio()
    if (name === 'SHOUTcast' && !this.servers.length) void this.findStations('')
    if (name === 'YouTube' && focusSearch && app.lib.visible) this.search.focus()
    this.rebuild()
  }
  private async loadRadio() {
    this.loading = 'Loading the station directory...'
    this.invalidate()
    this.stations = await radioStations()
    this.loading = this.stations.length ? '' : unloaded
    this.rebuild()
  }
  private async findStations(text: string) {
    this.lookup?.abort()
    const { signal } = (this.lookup = new AbortController())
    this.servers = []
    this.resultMessage = text ? 'Searching SHOUTcast...' : 'Loading the station directory...'
    this.selected = new Set()
    this.offset = 0
    this.rebuild()
    const found = await shoutcast.stations(text, signal).catch(() => null)
    if (signal.aborted) return
    this.lookup = null
    this.servers = (found ?? []).map(({ id, name, isTV }) => ({
      ...makeTrack(shoutcast.address(id), name || `Station ${id}`), ...(isTV && { video: true }),
    }))
    this.serverDetails = new Map((found ?? []).map(({ id, details }) => [shoutcast.address(id), details]))
    this.resultMessage = found ? 'No stations found. Try a different search.' : unloaded
    this.rebuild()
  }
  findPodcasts(text: string) {
    this.lookup?.abort()
    this.lookup = null
    this.selected = new Set()
    this.offset = 0
    this.search.input.value = text
    if (!text) {
      this.podcastResults = null
      this.rebuild()
      return
    }
    if (/^https?:\/\//.test(text)) {
      void app.catalog.subscribe(text)
      return
    }
    this.podcastResults = []
    this.resultMessage = 'Searching...'
    this.rebuild()
    const { signal } = (this.lookup = new AbortController())
    app.catalog.searchPodcasts(text).catch(() => null).then(found => {
      if (signal.aborted) return
      this.lookup = null
      this.podcastResults = found ?? []
      this.resultMessage = found ? 'No podcasts found.' : 'Couldn’t reach the podcast directory.'
      this.rebuild()
    })
  }
  private detail(track: Track) {
    return this.section === 'SHOUTcast' ? (this.serverDetails.get(track.url) ?? '') : app.location(track)
  }

  // Sections made of songs show their tags in columns.
  get isCatalog() {
    return !this.isQueue && !lists.includes(this.section)
  }
  get isDirectory() {
    return !this.isQueue && ['Radio Browser', 'SHOUTcast'].includes(this.section)
  }
  get savedPlaylist() {
    return app.catalog.store.playlists.find(list => 'playlist:' + list.id === this.section) ?? null
  }
  private get podcast() {
    return app.catalog.store.podcasts.find(show => 'podcast:' + show.feed === this.section) ?? null
  }
  get sectionName() {
    return this.nameOf(this.section)
  }
  nameOf(id: string) {
    return this.tree.flatMap(group => [group, ...group.items]).find(item => item.id === id)?.name ?? id
  }
  private get tree(): Group[] {
    const { store } = app.catalog
    const plain = (names: string[]) => names.map(name => ({ id: name, name }))
    const local = plain([
      'Audio', 'Offline', 'Most Played', 'Recently Added', 'Recently Played', 'Never Played', 'Top Rated',
    ])
    return [
      { id: 'Online Media', name: 'Online Media', items: plain(['YouTube', 'Radio Browser', 'SHOUTcast']) },
      {
        id: 'Local Library', name: 'Local Library',
        items: [...local, ...store.smart.map(({ id, name }) => ({ id: 'smart:' + id, name }))],
      },
      { id: 'Playlists', name: 'Playlists', items: store.playlists.map(({ id, name }) => ({ id: 'playlist:' + id, name })) },
      { id: 'Podcasts', name: 'Podcasts', items: store.podcasts.map(({ feed, title }) => ({ id: 'podcast:' + feed, name: title })) },
      { id: 'Bookmarks', name: 'Bookmarks', items: [] },
    ]
  }
  private get treeHeight() {
    return this.tree.reduce((sum, { id, items }) => sum + 20 * (1 + (this.collapsed.has(id) ? 0 : items.length)), 0)
  }
  private get sidebarRect() {
    return this.skinLayout?.part('sidebar')?.frame ?? rect(7, 48, this.sidebar - 7, this.h - 90)
  }
  private get treeBar() {
    const r = this.sidebarRect
    return new ScrollBar(
      rect(r.x, r.y, r.w - 12, r.h), r.h, Math.max(0, this.treeHeight + 7 - r.h), this.treeOffset, 12, false)
  }
  private revealSection() {
    if (this.isQueue) return
    const shown = this.tree.flatMap(({ id, items }) => [id, ...(this.collapsed.has(id) ? [] : items.map(item => item.id))])
    const y = shown.indexOf(this.section) * 20
    if (y < 0) return
    const { h } = this.sidebarRect
    this.treeOffset = Math.max(Math.min(this.treeOffset, y), y + 27 - h)
  }
  // Every scroll bar draws the same part names. A prefix keeps their clicks apart.
  private paintBar(bar: ScrollBar, name: string) {
    const start = this.hits.length
    bar.draw(this)
    for (let i = start; i < this.hits.length; i++) this.hits[i][0] = name + ':' + this.hits[i][0]
  }

  private get paneRows() {
    if (this.isQueue || !['Audio', 'Offline'].includes(this.section) || !app.catalog.store.browsing) return 0
    const room = this.listBottom - this.listTop
    return room > 160 ? Math.max(3, Math.floor((room * 0.36 - 25) / 19)) : 0
  }
  private get paneHeight() {
    const rows = this.paneRows
    return rows ? 25 + rows * 19 : 0
  }
  private get detailHeight() {
    return this.isCatalog && app.catalog.store.details && this.listBottom - this.top > 130 && this.detailTrack ? 60 : 0
  }
  private get detailTrack(): Track | null {
    return this.selectedTracks[0] ?? this.rows.find(track => track.url === app.current?.url) ?? this.rows[0] ?? null
  }
  private paneRect(i: number) {
    const half = Math.floor((this.resultsWidth - 3) / 2)
    return rect(this.left + i * (half + 3), this.listTop - 6.5, half - this.barWidth, this.paneRows * 19)
  }
  private paneBar(i: number) {
    return new ScrollBar(
      this.paneRect(i), this.paneRows, Math.max(0, this.groups[i].length + 1 - this.paneRows), this.paneOffset[i],
      this.barWidth, this.listPart?.arrows ?? true)
  }
  private catalogRows(): Track[] {
    const { catalog, prefs } = app
    const { savedPlaylist, podcast } = this
    if (savedPlaylist) return savedPlaylist.tracks
    if (podcast) return podcast.episodes
    if (this.section === 'Podcasts') {
      return this.podcastResults ?? catalog.store.podcasts.map(show => makeTrack(show.feed, show.title))
    }
    const all = [...new Map([...prefs.library, ...prefs.recent].reverse().map(track => [track.url, track])).values()].reverse()
    if (this.section === 'Top Rated') {
      return all.filter(track => catalog.rating(track) > 0).sort((a, b) => catalog.rating(b) - catalog.rating(a))
    }
    const list = catalog.store.smart.find(list => 'smart:' + list.id === this.section)
    return list ? all.filter(track => catalog.matches(list, track)) : []
  }
  private browse() {
    const { catalog } = app
    const { chosen, groups } = this
    const names = [(track: Track) => catalog.artist(track), (track: Track) => catalog.tags(track).album ?? '']
    names.forEach((name, i) => {
      groups[i] = [...new Set(this.rows.map(name))].sort((a, b) => (!a !== !b ? (a ? -1 : 1) : compare(a, b)))
      const choice = chosen[i]
      if (choice === null) return
      if (groups[i].includes(choice)) this.rows = this.rows.filter(track => name(track) === choice)
      else chosen.fill(null, i)
    })
    this.paneOffset = this.paneOffset.map((offset, i) => clamp(offset, 0, Math.max(0, groups[i].length + 1 - this.paneRows)))
  }
  private sorted(indexes: number[], column: Column) {
    const { rows } = this
    const way = this.ascending ? 1 : -1
    if (numeric.includes(column)) {
      const keys = new Map(indexes.map(i => [i, this.number(column, rows[i])]))
      return indexes.sort((a, b) => way * (keys.get(a)! - keys.get(b)!) || a - b)
    }
    const keys = new Map(indexes.map(i => {
      const text = this.cell(column, rows[i])
      if (column !== 'artist' && column !== 'album') return [i, text]
      const { track = '', album = '' } = app.catalog.tags(rows[i])
      return [i, `${text}\u0001${album}\u0001${String(parseInt(track) || 0).padStart(4, '0')}`]
    }))
    return indexes.sort((a, b) => way * compare(keys.get(a)!, keys.get(b)!))
  }
  private number(column: Column, track: Track) {
    const { catalog, prefs } = app
    const song = catalog.song(track)
    const tags = catalog.tags(track)
    switch (column) {
      case 'length':
        return catalog.duration(track) ?? 0
      case 'rating':
        return song.rating ?? 0
      case 'year':
        return parseFloat(tags.year) || 0
      case 'number':
        return parseInt(tags.track) || 0
      case 'plays':
        return prefs.counts[track.url] ?? 0
      case 'played':
        return song.played ?? 0
      default:
        return this.podcast?.dates[track.url] ?? song.added ?? 0
    }
  }
  private cell(column: Column, track: Track): string {
    const tags = app.catalog.tags(track)
    switch (column) {
      case 'number':
        return tags.track ?? ''
      case 'length': {
        const duration = app.catalog.duration(track)
        return duration === null ? '' : trackTime(duration)
      }
      case 'plays':
        return String(app.prefs.counts[track.url] ?? '')
      case 'file':
        return app.location(track)
      case 'rating':
        return ''
      case 'played':
      case 'added': {
        const date = this.number(column, track)
        return date > 0 ? day.format(date * 1000) : ''
      }
      default:
        return tags[column] ?? ''
    }
  }
  private get shownColumns(): ColumnWidth[] {
    if (!this.podcast) return app.catalog.store.columns
    return [
      { column: 'title', width: Math.max(180, this.tableWidth - 146) }, { column: 'length', width: 60 },
      { column: 'added', width: 86 },
    ]
  }

  protected paint() {
    if (this.expandedHeight !== null) {
      this.search.place(this, null)
      this.paintPlaylistShade()
      return
    }
    const { isQueue, w, h } = this
    this.paintCase(isQueue ? 'playlist' : 'library', 41, 57.5)
    this.titlebar(isQueue ? 'PLAYLIST EDITOR' : 'MEDIA LIBRARY', isQueue ? 'pl' : 'ml')
    this.menubar(isQueue ? ['File', 'Playlist', 'Sort', 'Help'] : ['Library.File', 'Library.View', 'Help'])
    if (!isQueue) this.paintSidebar()
    this.paintSearch()
    this.paintTable()
    if (isQueue) {
      this.paintPlaylistButtons()
    } else {
      this.paintHorizontalScrollBar()
      this.paintLibraryControls()
    }
    if (!theme.hasArt(isQueue ? 'window.playlist' : 'window.library')) grip(rect(w - 21.5, h - 21.5, 20.5, 20.5))
    this.hit('resize', rect(w - 20.5, h - 20.5, 20.5, 20.5))
    this.paintOver()
  }
  protected paintOver() {
    if (!this.showsSearch) this.search.place(this, null)
    if (this.isQueue) this.additions.draw(this)
    else this.suggestions.draw(this)
  }
  paintSearch() {
    const bar = this.searchBar
    bar.draw(this, this.musicFilter, this.search.input.value)
    this.search.place(this, bar.editor)
  }
  paintTable() {
    const { isQueue, left, top, tableRect: table, rows } = this
    this.paintLayoutList(table, isQueue ? 'playlist' : 'library')
    this.paintFrame(table)
    if (this.isCatalog) this.paintCatalogHeader()
    else if (!isQueue) this.paintListHeader()
    clipped(table, () => {
      if (!rows.length) {
        label(this.emptyText, table.inset(9.5, 0), 14.5, inks.row(false), { center: true, as: 'empty' })
      }
      for (let i = this.offset; i < Math.min(rows.length, this.offset + this.visibleCount); i++) {
        const row = rect(left, top + (i - this.offset) * this.rowHeight, table.w, this.rowHeight)
        this.hit('row' + i, row)
        if (isQueue) this.paintQueueRow(i, row)
        else if (this.isCatalog) this.paintCatalogRow(i, row)
        else this.paintListRow(i, row)
        if (this.dragIndex === i) this.paintDropLine(rect(left, row.y, table.w, 2))
      }
    })
    this.verticalBar.draw(this)
    if (this.skinLayout && !isQueue) this.paintHorizontalScrollBar()
    if (this.paneHeight > 0) this.paintPanes()
    if (this.detailHeight > 0) this.paintDetails()
  }
  private get emptyText() {
    if (this.isQueue) return 'Drop files or a YouTube link here'
    if (this.filter) return `No matches for “${this.filter}”`
    switch (this.section) {
      case 'Radio Browser':
        return this.loading
      case 'SHOUTcast':
        return this.resultMessage
      case 'YouTube':
        return this.showingResults ? this.resultMessage : 'Search YouTube'
      case 'Podcasts':
        return this.podcastResults ? this.resultMessage : 'Search for a podcast above'
      default:
        return 'No items in ' + this.sectionName
    }
  }
  private get header() {
    return rect(this.left - 1, this.top - 26.5, this.resultsWidth + 1, 26.5)
  }
  private divide(x: number, header: R) {
    line(x, header.y, x, header.maxY, skin(0x292938))
    line(x + 1, header.y + 1, x + 1, header.maxY - 1, skin(0xf2f5fb))
  }
  private headerCell(id: string, text: string, r: R) {
    const on = this.sortColumn === id
    const hot = this.hover === id || this.hover === 'sort:' + id
    const down = this.pressed === id || this.pressed === 'sort:' + id
    const art = theme.paint('headerCell', 'library', r, {
      down, on, hot, colors: ['body', 'text'], ink: inks.case,
      state: () => ({ text, column: id, ascending: on && this.ascending }),
    })
    if (art === 'own' && theme.isScripted('headerCell', 'library')) return
    const arrow = this.ascending ? 'sortUp' : 'sortDown'
    const own = on && (theme.hasArt('icon.' + arrow) || theme.hasArt('icon'))
    label(text + (on && !own ? (this.ascending ? '  ▲' : '  ▼') : ''), r.inset(6, 0), 13, inks.case, { as: 'column', on })
    if (!own) return
    const end = Math.min(r.maxX - 9, r.x + 14 + Math.ceil(textWidth(text, skinFont('text', 13))))
    icon(arrow, pt(end, r.midY), 9, { on: true, ink: inks.case }, () => {})
  }
  private paintListHeader() {
    const { header, left, divider, tableWidth, showingResults } = this
    clipped(header, () => {
      const isSplit = divider < left + tableWidth
      if (this.paintHeader('library', header) && isSplit && divider > header.x) this.divide(divider, header)
      const names = showingResults
        ? [this.enqueueResults ? 'Artist - Title (Enter to enqueue)' : 'Artist - Title', 'Length']
        : this.section === 'Bookmarks' ? ['Bookmark Title', 'Bookmark Filename/URL']
          : this.section === 'SHOUTcast' ? ['Station', 'Details'] : ['Title', 'Filename/URL']
      const cells: [string, R][] = [['title', rect(left - this.horizontal, header.y, this.titleWidth, header.h)]]
      if (isSplit) cells.push(['location', rect(divider, header.y, this.columns - this.titleWidth + 17, header.h)])
      cells.forEach(([id, r], i) => {
        this.headerCell(id, names[i], r)
        this.hit(id, r.intersection(header))
      })
      if (!showingResults && divider > left && isSplit) this.hit('divider', rect(divider - 3.5, this.top - 25, 7, 25))
    })
  }
  private paintListRow(i: number, r: R) {
    const { left, horizontal, titleWidth, columns, divider, showingResults } = this
    const track = this.rows[i]
    const selected = this.picks.has(i)
    const time = track.duration === undefined ? '' : trackTime(track.duration)
    const text = showingResults ? time : this.detail(track)
    const done = this.paintSong(
      'library', r, new SkinRow(i, track, selected, false, this.isHovering('row' + i, i)),
      () => ({
        columns: [
          describe('title', track.title, -horizontal, titleWidth),
          describe(showingResults ? 'length' : 'location', text, divider - left, columns - titleWidth),
        ],
      }),
    )
    if (done) return
    const ink = inks.row(selected)
    label(track.title, rect(left + 6 - horizontal, r.y, titleWidth - 11, r.h), 13, ink, { role: 'list' })
    label(text || (showingResults ? '—' : ''), rect(divider + 6, r.y, columns - titleWidth - 9.5, r.h), 13, ink, { role: 'list' })
  }
  private paintQueueRow(i: number, row: R) {
    const { left, horizontal } = this
    const track = this.rows[i]
    const playing = i === app.prefs.queue.index
    const selected = this.picks.has(i)
    if (this.paintSong('playlist', row, new SkinRow(i, track, selected, playing, this.isHovering('row' + i, i)))) return
    const font = skinFont('list', 13)
    const ink = inks.row(selected, playing)
    const textX = left + Math.max(2, String(this.rows.length).length) * 7 + 6
    const right = (text: string, edge: number) => {
      const width = Math.ceil(textWidth(text, font))
      const x = Math.max(left, edge - width)
      label(text, rect(x, row.y, width + 1, row.h), 13, ink, { font })
      return x
    }
    right(i + 1 + '.', textX - 1)
    let end = row.maxX - 3.5
    const duration = track.duration ?? (playing && app.duration > 0 ? app.duration : null)
    if (duration !== null) end = right(trackTime(duration), end) - 7
    clipped(rect(textX, row.y, end - textX, row.h), () =>
      label(track.title, rect(textX - horizontal, row.y, end - textX + horizontal, row.h), 13, ink, { font }))
  }
  private paintCatalogHeader() {
    const { header } = this
    clipped(header, () => {
      const plain = this.paintHeader('library', header)
      let x = this.left - this.horizontal
      this.shownColumns.forEach(({ column, width }, i) => {
        const r = rect(x, header.y, width, header.h)
        x = r.maxX
        this.headerCell(column, this.podcast && column === 'added' ? 'Date' : columnName(column), r)
        this.hit('sort:' + column, r.intersection(header))
        if (plain) this.divide(x, header)
        if (!this.podcast) this.hit('col:' + i, rect(x - 3.5, this.top - 25, 7, 25).intersection(header))
      })
    })
  }
  private paintCatalogRow(i: number, row: R) {
    const track = this.rows[i]
    const shown = this.shownColumns
    const selected = this.picks.has(i)
    const playing = track.url === app.current?.url && app.status !== 'stopped'
    const done = this.paintSong(
      'library', row, new SkinRow(i, track, selected, playing, this.isHovering('row' + i, i)),
      () => {
        let x = -this.horizontal
        return {
          columns: shown.map(({ column, width }) => {
            x += width
            return describe(column, this.cell(column, track), x - width, width)
          }),
        }
      },
    )
    if (done) return
    const ink = inks.row(selected, playing)
    let x = row.x - this.horizontal
    for (const { column, width } of shown) {
      const cell = rect(x + 6, row.y, width - 9, row.h)
      x += width
      if (cell.x >= row.maxX || x <= row.x) continue
      if (column === 'rating') this.paintStars(cell, app.catalog.rating(track), ink, 'rate:' + i, this.tableRect)
      else label(this.cell(column, track), cell, 13, ink, { role: 'list' })
    }
  }
  private paintStars(r: R, rating: number, ink: Color, id: string, clip: R) {
    for (let n = 1; n <= 5; n++) {
      const center = pt(r.x + 6 + (n - 1) * 13, r.midY + 0.5)
      if (center.x + 5 >= r.maxX + 3) break
      star(center, 5.2, n <= rating, ink, 0.26)
      this.hit(`${id}:${n}`, rect(center.x - 6.5, r.y, 13, r.h).intersection(clip))
    }
  }
  private paintPanes() {
    for (const i of [0, 1]) {
      const r = this.paneRect(i)
      const head = rect(r.x - 1, r.y - 20, r.w + this.barWidth + 1, 20)
      this.paintHeader('browser', head)
      label(i === 0 ? 'Artist' : 'Album', head.inset(7, 0), 12.5, inks.case, { as: 'column' })
      this.paintLayoutList(r, 'browser')
      this.paintFrame(r)
      const group = this.groups[i]
      clipped(r, () => {
        for (let n = 0; n < this.paneRows && this.paneOffset[i] + n <= group.length; n++) {
          const index = this.paneOffset[i] + n
          const row = rect(r.x, r.y + n * 19, r.w, 19)
          const name = index === 0 ? null : group[index - 1]
          const on = this.chosen[i] === name
          const kind = i === 0 ? 'artist' : 'album'
          const text = name === null ? `All (${group.length} ${kind}${group.length === 1 ? '' : 's'})` : name || 'Unknown'
          const id = `pane${i}:row:${index}`
          this.hit(id, row)
          const done = this.paintLine('browser', row, text, { on, hot: this.hover === id, index, more: { pane: kind } }, () => {
            if (on) fill(row, inks.selectedFace)
          })
          if (!done) label(text, row.inset(6, 0), 13, inks.row(on), { role: 'list' })
        }
      })
      this.paintBar(this.paneBar(i), 'pane' + i)
    }
  }
  private paintDetails() {
    const track = this.detailTrack
    if (!track) return
    const { detailHeight } = this
    const r = rect(this.left - 1, this.listBottom + 15.5 - detailHeight + 3, this.resultsWidth + 1, detailHeight - 3)
    ornament('details', null, r, { colors: ['list', 'listInk'] }, () => {
      this.paintLayoutList(r, 'library')
      outline(r, skin(0x191b20))
    })
    const art = rect(r.x + 5, r.y + 5, r.h - 10, r.h - 10)
    paintArt(track, art)
    const tags = app.catalog.tags(track)
    const ink = inks.row(false)
    const x = art.maxX + 9
    const width = r.maxX - x - 8
    label(tags.title ?? '', rect(x, r.y + 4, width, 17), 13.5, ink, { bold: true, as: 'title' })
    label(tags.artist ?? '', rect(x, r.y + 20, width, 16), 12.5, ink.alpha(0.9), { role: 'list', as: 'artist' })
    const more = [tags.album, tags.year].filter(Boolean).join(', ')
    const stars = width > 170 || !more
    if (stars) this.paintStars(rect(x - 1, r.y + 36, 70, 17), app.catalog.rating(track), ink, 'rate:-1', r)
    const start = stars ? x + 74 : x
    label(more, rect(start, r.y + 36, r.maxX - start - 6, 17), 12, ink.alpha(0.75), { role: 'list', as: 'album' })
    this.hit('details', art)
  }

  paintSidebar() {
    // Follow the lower edge of the results horizontal scrollbar.
    const r = this.sidebarRect
    this.paintLayoutList(r, 'sidebar')
    this.paintFrame(r, skin(0x151925))
    if (!this.skinLayout) this.hit('sidebar', rect(this.sidebar, r.y, 12, r.h))
    const height = this.treeHeight + 7
    const overflows = height > r.h
    const bar = overflows ? 12 : 0
    this.treeOffset = clamp(this.treeOffset, 0, Math.max(0, height - r.h))
    const x0 = r.x - 7
    let y = r.y + 3.5 - this.treeOffset
    clipped(r, () => {
      for (const group of this.tree) {
        const closed = this.collapsed.has(group.id)
        for (const { id, name } of [group, ...(closed ? [] : group.items)]) {
          const at = y
          y += 20
          if (at + 19 <= r.y || at >= r.maxY) continue
          const row = rect(x0 + 8.5, at, r.w - 2.5 - bar, 19)
          const dropping = this.pressed.startsWith('row') && this.hover === 'nav:' + id
          const child = id !== group.id
          const folds = !child && group.items.length > 0
          const on = this.section === id || dropping
          const last = id === group.items.at(-1)?.id
          this.hit('nav:' + id, row.intersection(r))
          if (folds) this.hit('fold:' + id, rect(x0 + 8.5, at, 19, 19).intersection(r))
          const done = this.paintLine(
            'sidebar', row, name,
            { on, hot: this.hover === 'nav:' + id, more: { child, folds, open: !closed, section: id } },
            () => {
              if (on) fill(row, skin(0x577ab4, 'selection'))
            },
          )
          if (done) continue
          if (child) {
            ornament('treeLine', null, rect(x0 + 19, at, 9.5, 19), { colors: ['listInk'], state: () => ({ last }) }, () => {
              for (let k = 0; k < (last ? 9.5 : 19); k += 2.5) fill(rect(x0 + 19, at + k, 1, 1), skin(0xbbcbea))
              fill(rect(x0 + 19, at + 9.5, 9.5, 1), skin(0x9baecb))
            })
          }
          const x = x0 + (child ? 32.5 : group.items.length ? 29 : 12)
          const ink = inks.row(on)
          label(name, rect(x, at, r.maxX - bar - x, 19), 13, ink, { role: 'list' })
          if (!folds) continue
          icon(closed ? 'unfold' : 'fold', pt(x0 + 19, at + 9.5), 11, { on: !closed, ink }, () => {
            outline(rect(x0 + 14.5, at + 5, 9, 9), skin(0xdce7fc))
            line(x0 + 16.3, at + 9.5, x0 + 21.5, at + 9.5, ink, 0.9)
            if (closed) line(x0 + 19, at + 7, x0 + 19, at + 12, ink, 0.9)
          })
        }
      }
    })
    if (overflows) this.paintBar(this.treeBar, 'tree')
  }
  private paintHorizontalScrollBar() {
    const { left, columns, tableWidth, resultsWidth, horizontal } = this
    const r = this.tableRect
    const y = this.listBottom
    const across = rect(left, y, resultsWidth, 15.5)
    if (this.detailHeight > 0) return
    ornament('scrollTrack', null, across, { colors: ['list'] as SkinPart[], state: () => ({ across: true }) }, () =>
      fill(across, skin(0x152b59, 'list')))
    const room = columns - tableWidth
    this.button('left', '', rect(left, y, 17, 15.5), horizontal > 0)
    this.button('right', '', rect(r.maxX, y, 17, 15.5), horizontal < room)
    const rail = resultsWidth - 33.5
    const span = theme.content.art.get('scrollKey.thumbAcross')?.handleLength(15.5) ?? Math.max(17, (rail * tableWidth) / columns)
    this.horizontalThumb = rect(left + 17 + ((rail - span) * horizontal) / Math.max(1, room), y, span, 15.5)
    if (room > 0) this.hit('hscroll', rect(left + 17, y, rail, 15.5))
    this.button('hthumb', '', this.horizontalThumb, room > 0)
  }
  private paintLibraryControls() {
    const footer = new Footer(this.w, this.h, this.sidebar - 1)
    const { actions, left } = footer
    footer.draw()
    const keyWidth = Math.min(99.5, left.w - 77)
    const count = String(this.rows.length)
    const suffix = this.rows.length === 1 ? ' ITEM' : ' ITEMS'
    const lcd = footer.display(keyWidth)
    footerDisplay(lcd, (count + suffix).length * 7 <= lcd.w - 8.5 ? count + suffix : count)
    const library = footer.leadingKey(keyWidth)
    footerSocket(this, 'libraryMenu', 'Library', library)
    // A shared socket keeps adjacent keys together. Additional width goes
    // to the chrome rail, preserving the key proportions in wide libraries.
    const filter = rect(actions.maxX - 96, library.y, 90, library.h)
    const bank = rect(actions.x + 6, library.y, Math.min(353, filter.x - actions.x - 12), library.h)
    footerBank(
      this, bank,
      [
        ['playSelection', 'Play', 61], ['enqueue', 'Enqueue', 81.5],
        this.section === 'Bookmarks' ? ['edit', 'Edit', 92.5] : ['bookmark', 'Bookmark', 92.5],
        this.isDirectory ? ['reload', 'Reload', 79] : ['remove', 'Remove', 79],
      ],
      { symbolsOnly: bank.w < 288, enabled: id => id === 'reload' || this.picks.size > 0 },
    )
    footerTrim(bank.maxX, filter.x, bank.midY)
    footerSocket(this, 'filter', this.filter ? 'Clear filter' : 'Filter...', filter, !!this.filter)
  }
  private paintPlaylistButtons() {
    const roomy = this.w >= 520
    const footer = new Footer(this.w, this.h, roomy ? 268 : 194.5)
    footer.draw()
    footerBank(
      this, footer.left.inset(6, 5),
      [['Add', 'Add', 60], ['Rem', 'Rem', 62], ['Sel', 'Sel', 58], ['Misc', 'Misc', 66]], { symbolsOnly: !roomy },
    )
    const actions = footer.actions.inset(6, 5)
    const manage = rect(actions.maxX - 113, actions.y, 113, actions.h)
    const lcd = rect(actions.x, actions.y, Math.min(134.5, manage.x - actions.x - 3.5), actions.h)
    footerDisplay(lcd, app.skinText('{selected}/{total}'))
    footerTrim(lcd.maxX, manage.x, lcd.midY)
    footerSocket(this, 'Manage', 'Manage Playlist', manage)
  }
  private paintPlaylistShade() {
    const { w, content } = this
    if (theme.paint('windowshade', 'playlist', content, { colors: ['body'] }) === 'none') {
      const frame = rounded(content.inset(0.5), corner(8.15))
      metal(frame, [0xf7f9ff, 0xdce0e9, 0x969fb1, 0x5a6374, 0x788396])
      hardware('casing', content, { radius: corner(9.1) })
      frame.edge(skin(0x121725), 1)
    }
    this.hit('drag', content)
    this.windowKey('system', rect(6, 7, 14.5, 14.5))
    const lcd = rect(26.5, 3.5, w - 72, 21.5)
    if (theme.paint('miniDisplay', 'windowshade', lcd, { colors: ['display', 'shadeInk'] }) === 'none') {
      metal(rounded(lcd, 5), [0x091631, 0x2e518a, 0x101f4b], theme.isInstalled ? 'display' : 'body')
    }
    const text = app.current ? `${app.prefs.queue.index + 1}. ${app.current.title}` : 'PLAYLIST EDITOR'
    const area = lcd.inset(5, 0)
    clipped(area, () =>
      ornament('title', null, area, { colors: ['shadeInk'], state: () => ({ text }) }, () =>
        new TickerLine(text, true, { role: 'title' }).draw(31, lcd.midY, theme.isInstalled ? skin(0xffffff, 'shadeInk') : white)))
    this.windowKey('shade', rect(w - 37, 7, 14.5, 14.5))
    this.windowKey('pl', rect(w - 21.5, 7, 14.5, 14.5))
  }

  doubleTitle() {
    this.toggleShade()
  }
  toggleShade() {
    if (!this.isQueue) return
    const { w, h } = this.window.logicalSize
    const height = this.expandedHeight ?? 30
    this.expandedHeight = this.expandedHeight === null ? h : null
    this.window.resize({ w, h: height })
    if (this.expandedHeight === null) this.rebuild()
  }
  resizeWindow(width: number, height: number) {
    const least = this.isQueue ? 197 : 342
    this.window.resize({ w: Math.max(startWidth, width), h: this.expandedHeight === null ? Math.max(least, height) : 30 })
    this.rebuild()
  }
  private scrollColumns(position: number) {
    this.horizontal = clamp(position, 0, Math.max(0, this.columns - this.tableWidth))
    this.invalidate()
  }
  wheel(p: P, dx: number, dy: number) {
    this.closeSearches()
    if (!this.isQueue && this.sidebarRect.contains(p)) {
      this.treeOffset = Math.max(0, this.treeOffset + dy)
      this.invalidate()
      return
    }
    this.wheelRest += dy / this.rowHeight
    const steps = Math.trunc(this.wheelRest)
    this.wheelRest -= steps
    for (const i of this.paneHeight > 0 ? [0, 1] : []) {
      const pane = this.paneRect(i)
      if (!rect(pane.x - 2, pane.y - 20, pane.w + this.barWidth + 4, pane.h + 20).contains(p)) continue
      this.scrollPane(i, this.paneOffset[i] + steps)
      return
    }
    if (steps) this.scrollTo(this.offset + steps)
    if (dx) this.scrollColumns(this.horizontal + dx)
  }
  moved(p: P) {
    super.moved(p)
    this.suggestions.highlight(this.hover)
    this.additions.highlight(this.hover)
  }
  keepsFocus(id: string) {
    return this.isSearch(id) || id === 'results' || id === 'searchSubmit' || id === 'searchClear'
  }
  private isSearch(id: string) {
    return this.suggestions.index(id) !== null || this.additions.index(id) !== null
  }
  down(event: Press) {
    const id = this.target(event.p)
    if (this.showsSearch) {
      if (this.isSearch(id)) {
        this.pressed = id
        this.invalidate()
        return
      }
      if (id === 'results') return
      const bar = this.searchBar
      if ((!id && bar.field.contains(event.p)) || (bar.clear.contains(event.p) && !this.search.input.value)) {
        this.pressed = 'inactive'
        this.search.focus()
        return
      }
      this.suggestions.dismiss(this)
      if (id !== 'searchSubmit') this.additions.dismiss(this)
    }
    super.down(event)
  }
  protected started(event: Press) {
    const { p } = event
    if (this.startPart(p)) return
    const { pressed } = this
    if (/^row\d/.test(pressed)) {
      const i = Number(pressed.slice(3))
      if (event.shift) {
        this.anchor = Math.min(this.anchor, this.rows.length - 1)
        this.selected = new Set(range(Math.min(this.anchor, i), Math.max(this.anchor, i)))
      } else if (event.meta || event.ctrl) {
        const next = new Set(this.picks)
        if (!next.delete(i)) next.add(i)
        this.selected = next
        this.anchor = i
      } else {
        this.select([i])
      }
      return
    }
    if (pressed === 'thumb') this.grab = p.y - this.verticalBar.thumb.y
    else if (pressed === 'hthumb') this.grab = p.x - this.horizontalThumb.x
    else if (pressed === 'scroll') this.scrollTo(this.verticalBar.pageTarget(p.y))
    else if (pressed === 'hscroll') {
      this.scrollColumns(this.horizontal + (p.x < this.horizontalThumb.x ? -this.tableWidth : this.tableWidth))
    } else this.dragged(event)
  }
  protected dragged({ p }: Press) {
    if (this.dragPart(p)) return
    const { pressed } = this
    if (pressed === 'thumb') {
      this.scrollTo(this.verticalBar.dragTarget(p.y, this.grab))
    } else if (pressed === 'hthumb') {
      const travel = Math.max(1, this.resultsWidth - 33.5 - this.horizontalThumb.w)
      this.scrollColumns(((p.x - this.left - 17 - this.grab) * (this.columns - this.tableWidth)) / travel)
    } else if (pressed === 'sidebar') {
      this.wantedSidebar = Math.max(139, Math.min(this.w - 456, p.x))
      this.rebuild()
    } else if (pressed === 'divider' && !this.showingResults) {
      this.split = clamp((p.x - this.left + this.horizontal) / this.columns, 0.18, 0.86)
    } else if (pressed.startsWith('row')) {
      if (!this.isQueue) {
        const id = this.target(p)
        this.hover = id.startsWith('nav:playlist:') ? id : ''
      }
      if (this.canReorder) {
        const inside = this.isQueue || this.tableRect.contains(p)
        const at = this.offset + Math.floor((p.y - this.top) / this.rowHeight)
        this.dragIndex = inside ? clamp(at, 0, this.rows.length - 1) : null
      }
    }
  }
  up(event: Press) {
    const { pressed } = this
    const id = this.target(event.p)
    if (this.suggestions.index(pressed) !== null && id !== pressed) {
      this.pressed = ''
      this.suggestions.dismiss(this)
      return
    }
    const isRow = pressed.startsWith('row')
    if (!this.isQueue && isRow && app.list.visible && app.list.frame.contains(event.screen) && !this.content.contains(event.p)) {
      this.pressed = ''
      void app.add(this.selectedTracks, false)
      return
    }
    if (!this.isQueue && isRow && id.startsWith('nav:playlist:')) {
      app.catalog.add(this.selectedTracks, id.slice(13))
      this.pressed = this.hover = ''
      this.dragIndex = null
      return
    }
    const from = Number(pressed.slice(3))
    const to = this.dragIndex
    if (isRow && to !== null && to !== from && this.rows[from] && this.rows[to]) {
      if (this.isQueue) app.reorder(from, to)
      else this.reorderSaved(from, to)
      this.reveal(to)
    }
    this.dragIndex = null
    super.up(event)
  }
  clicked(id: string, event: Press) {
    const suggestion = this.suggestions.index(id)
    const addition = this.additions.index(id)
    if (suggestion !== null) {
      this.suggestions.submit(suggestion, this, event.shift)
    } else if (addition !== null) {
      this.additions.choose(addition, this, event.clicks === 2)
      this.search.focus()
    } else if (id.startsWith('music:')) {
      this.musicFilter = id.slice(6) as MusicFilter
      const query = this.search.text
      if (!query || linkTrack(query)) this.search.focus()
      else this.findMusic(query, this.enqueueResults)
    } else if (id.startsWith('nav:')) {
      this.choose(id.slice(4))
    } else if (id.startsWith('fold:')) {
      const group = id.slice(5)
      if (!this.collapsed.delete(group)) this.collapsed.add(group)
    } else if (this.clickPart(id, event)) {
      this.invalidate()
    } else if (/^row\d/.test(id)) {
      if (event.clicks !== 2) return
      if (this.showingResults) this.activateMusic(event.shift)
      else this.perform('playSelection')
    } else if (
      (this.skinLayout && Object.values(controls).includes(id) && id !== 'shade') || ['visual', 'time', 'info'].includes(id)
    ) {
      super.clicked(id, event)
    } else {
      this.press(id, event)
    }
  }
  private press(id: string, event: Press) {
    switch (id) {
      case 'searchSubmit':
        this.submit(event.shift)
        break
      case 'searchClear':
        this.clearSearch()
        break
      case 'up':
      case 'down':
        this.scrollTo(this.offset + (id === 'up' ? -1 : 1))
        break
      case 'left':
      case 'right':
        this.scrollColumns(this.horizontal + (id === 'left' ? -35 : 35))
        break
      case 'title':
      case 'location':
        this.sortBy(id)
        break
      case 'Add':
      case 'Rem':
      case 'Sel':
      case 'Misc':
      case 'Manage':
      case 'libraryMenu':
        app.popup.open(id, this, event.p)
        break
      case 'shade':
        this.toggleShade()
        break
      case 'system':
      case 'pl':
      case 'ml':
        super.clicked(id, event)
        break
      default:
        this.perform(id)
    }
  }
  private sortBy(column: string) {
    this.ascending = this.sortColumn === column ? !this.ascending : true
    this.sortColumn = column
    this.rebuild()
  }
  rightDown(event: Press) {
    this.closeSearches()
    let id = this.target(event.p)
    if (id.startsWith('item:')) id = 'row' + id.split(':')[1]
    if (/^row\d/.test(id)) {
      const i = Number(id.slice(3))
      if (!this.picks.has(i)) this.reveal(i)
      app.popup.open('Rows', this, event.p)
    } else if (id.startsWith('nav:')) {
      this.navTarget = id.slice(4)
      app.popup.open('Nav', this, event.p)
    } else if (this.isCatalog && /^(sort|col):/.test(id)) {
      app.popup.open('Columns', this, event.p)
    } else {
      super.rightDown(event)
    }
  }

  private scrollPane(i: number, position: number) {
    this.paneOffset[i] = clamp(Math.round(position), 0, Math.max(0, this.groups[i].length + 1 - this.paneRows))
    this.invalidate()
  }
  private pane(id: string): [number, string] | null {
    return /^pane[01]:/.test(id) ? [Number(id[4]), id.slice(6)] : null
  }
  private startPart(p: P) {
    const { pressed } = this
    if (pressed === 'tree:thumb') this.grab = p.y - this.treeBar.thumb.y
    if (pressed === 'tree:scroll') this.treeOffset = this.treeBar.pageTarget(p.y)
    const pane = this.pane(pressed)
    if (pane) {
      const [i, part] = pane
      const bar = this.paneBar(i)
      if (part === 'thumb') this.grab = p.y - bar.thumb.y
      if (part === 'scroll') this.scrollPane(i, bar.pageTarget(p.y))
      return true
    }
    if (pressed.startsWith('rate:')) {
      const i = Number(pressed.split(':')[1])
      if (i >= 0 && !this.picks.has(i)) this.select([i])
    }
    return /^(tree|col|rate|sort):/.test(pressed)
  }
  private dragPart(p: P) {
    const { pressed } = this
    if (pressed === 'tree:thumb') {
      this.treeOffset = this.treeBar.dragTarget(p.y, this.grab)
      return true
    }
    const pane = this.pane(pressed)
    if (pane) {
      if (pane[1] === 'thumb') this.scrollPane(pane[0], this.paneBar(pane[0]).dragTarget(p.y, this.grab))
      return true
    }
    if (pressed.startsWith('col:')) {
      const { columns } = app.catalog.store
      const i = Number(pressed.slice(4))
      const start = columns.slice(0, i).reduce((sum, column) => sum + column.width, this.left - this.horizontal)
      columns[i].width = Math.max(36, p.x - start)
      return true
    }
    return /^(tree|rate|sort):/.test(pressed)
  }
  private clickPart(id: string, event: Press) {
    const pane = this.pane(id)
    if (pane) {
      const [i, part] = pane
      if (part.startsWith('row:')) {
        const index = Number(part.slice(4))
        this.chosen[i] = index === 0 ? null : (this.groups[i][index - 1] ?? null)
        if (i === 0) {
          this.chosen[1] = null
          this.paneOffset[1] = 0
        }
        this.selected = new Set()
        this.offset = 0
        this.rebuild()
        if (event.clicks === 2 && this.rows.length) void app.add(this.rows, true)
      }
      if (part === 'up' || part === 'down') this.scrollPane(i, this.paneOffset[i] + (part === 'up' ? -1 : 1))
      return true
    }
    if (/^(tree|col):/.test(id)) return true
    if (id.startsWith('sort:')) {
      this.sortBy(id.slice(5))
      return true
    }
    if (id.startsWith('rate:')) {
      const [, i, stars] = id.split(':').map(Number)
      const track = i < 0 ? this.detailTrack : this.rows[i]
      if (track) app.catalog.rate([track], app.catalog.rating(track) === stars ? 0 : stars)
      return true
    }
    if (id === 'details') {
      if (this.detailTrack) app.showInfo([this.detailTrack])
      return true
    }
    return false
  }

  get canReorder() {
    return this.isQueue || (!!this.savedPlaylist && !this.sortColumn && !this.filter)
  }
  reorderSaved(from: number, to: number) {
    const tracks = this.savedPlaylist?.tracks
    if (!tracks) return
    tracks.splice(to, 0, ...tracks.splice(from, 1))
    this.rebuild()
  }
  private removeFromCatalog(tracks: Track[]) {
    const { catalog } = app
    const { section, savedPlaylist } = this
    if (savedPlaylist) {
      const gone = new Set([...this.picks].map(i => this.queueIndexes[i]))
      savedPlaylist.tracks = savedPlaylist.tracks.filter((_, i) => !gone.has(i))
    } else if (section === 'Podcasts') {
      if (this.podcastResults) return true
      const feeds = new Set(tracks.map(track => track.url))
      catalog.store.podcasts = catalog.store.podcasts.filter(show => !feeds.has(show.feed))
    } else if (section === 'Top Rated') {
      catalog.rate(tracks, 0)
    } else if (!section.startsWith('smart:') && !this.podcast) {
      return false
    }
    return true
  }
  perform(command: string) {
    const { prefs } = app
    const tracks = this.selectedTracks
    const [first] = this.picks
    switch (command) {
      case 'playSelection':
        if (this.section === 'Podcasts' && !this.isQueue) {
          if (tracks[0]) void app.catalog.subscribe(tracks[0].url)
        } else if (tracks.length === 1 && !this.isQueue && /^(playlist|smart):/.test(this.section)) {
          app.stop()
          prefs.queue.tracks = this.rows.map(track => ({ ...track }))
          app.playAt(first)
        } else if (!this.isQueue && this.cueResults(true)) {
          app.playAt(prefs.queue.index, { keepOrder: true })
        } else if (this.isQueue || this.section === 'Playlists') {
          if (first !== undefined) app.playAt(this.isQueue ? first : this.queueIndexes[first])
        } else if (tracks.length) {
          void app.add(tracks, true)
        }
        break
      case 'enqueue':
        this.pendingResult = false
        if (tracks.length && this.section !== 'Podcasts') void app.add(tracks, false)
        break
      case 'bookmark':
        for (const track of tracks) app.bookmark(track)
        break
      case 'remove': {
        const without = (list: Track[]) => list.filter(track => !tracks.includes(track))
        if (this.isQueue) app.removeQueue(this.picks)
        else if (this.showingResults) this.results = without(this.results!)
        else if (this.section === 'Playlists') app.removeQueue(new Set([...this.picks].map(i => this.queueIndexes[i])))
        else if (this.isDirectory) return
        else if (this.removeFromCatalog(tracks)) this.selected = new Set()
        else if (this.section === 'Bookmarks') prefs.bookmarks = without(prefs.bookmarks)
        else if (['Most Played', 'Recently Played', 'YouTube'].includes(this.section)) prefs.recent = without(prefs.recent)
        else {
          prefs.library = without(prefs.library)
          const queued = new Set([...prefs.queue.tracks, ...prefs.recent, ...prefs.bookmarks].map(track => track.url))
          for (const { url } of tracks) if (!url.startsWith('file:') || !queued.has(url)) files.forget(url)
        }
        this.selected = new Set()
        app.refresh()
        break
      }
      case 'edit':
        if (tracks[0]) void app.editBookmark(tracks[0])
        break
      case 'filter':
        void this.askFilter()
        break
      case 'reload':
        if (this.section === 'SHOUTcast') void this.findStations(this.search.text)
        else void this.loadRadio()
    }
  }
  private async askFilter() {
    this.filter = this.filter ? '' : ((await ask('Filter ' + this.sectionName, 'Title or URL')) ?? '')
    this.selected = new Set()
    this.offset = 0
    this.rebuild()
  }
  moveCursor(id: string) {
    const count = this.rows.length
    if (!count) return
    const picks = [...this.picks]
    const down = id.endsWith('Down')
    const extending = id.startsWith('extend')
    const step = id.startsWith('page') ? Math.max(1, Math.floor(this.visibleCount / 5)) : 1
    const [first, last] = [picks[0], picks.at(-1)]
    let cursor = down ? last : first
    if (extending && first !== last) cursor = first === this.anchor ? last : first
    const target = id === 'start' ? 0 : id === 'end' ? count - 1
      : clamp((cursor ?? -step) + (down ? step : -step), 0, count - 1)
    const start = this.picks.has(this.anchor) ? this.anchor : target
    this.reveal(target)
    if (!extending) return
    this.anchor = start
    this.selected = new Set(range(Math.min(start, target), Math.max(start, target)))
  }
  typed(event: KeyboardEvent) {
    if (this.isQueue) return this.additions.key(event, this)
    if (this.suggestions.key(event, this)) return true
    if (event.key === 'Escape') {
      this.search.input.blur()
      return true
    }
    if (event.key !== 'Enter') return false
    this.submit(event.shiftKey)
    return true
  }
}
