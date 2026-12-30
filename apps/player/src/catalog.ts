import { files } from './files'
import { fragment, isFile, makeTrack, rangeOf, stem, youtube, type Track } from './model'
import { itunes, readFeed, type Podcast } from './online'
import { measureLoudness, readDetails, type Tags } from './sound'
import { app } from './state'

export const tagFields = ['title', 'artist', 'album', 'albumArtist', 'year', 'track', 'disc', 'genre', 'comment'] as const
export type TagField = (typeof tagFields)[number]
export const tagName = (field: TagField) =>
  ({ albumArtist: 'Album Artist', track: 'Track #', disc: 'Disc #' } as Record<string, string>)[field] ?? capital(field)
const capital = (text: string) => text[0].toUpperCase() + text.slice(1)

export interface Song {
  tags?: Tags
  isRead?: boolean
  duration?: number
  rating?: number
  gain?: number
  loudness?: number
  peak?: number
  kbps?: number
  rate?: number
  channels?: number
  added?: number
  played?: number
  position?: number
}
export interface SavedPlaylist {
  id: string
  name: string
  tracks: Track[]
}

export const columns = [
  'title', 'artist', 'album', 'length', 'rating', 'genre', 'year', 'number', 'plays', 'played', 'added', 'file',
] as const
export type Column = (typeof columns)[number]
export const columnName = (column: Column) =>
  ({
    number: 'Track #', plays: 'Play Count', played: 'Last Played', added: 'Date Added', file: 'Filename/URL',
  } as Record<string, string>)[column] ?? capital(column)
export const columnWidth: Record<Column, number> = {
  title: 176, artist: 118, album: 118, length: 54, year: 54, number: 58, rating: 80, plays: 80, genre: 92, played: 92,
  added: 92, file: 320,
}
export interface ColumnWidth {
  column: Column
  width: number
}

export const smartFields = ['artist', 'title', 'album', 'genre', 'year', 'rating', 'plays', 'minutes', 'added', 'played'] as const
export type SmartField = (typeof smartFields)[number]
export const smartFieldName = (field: SmartField) =>
  ({
    plays: 'Play count', minutes: 'Length (minutes)', added: 'Added (days ago)', played: 'Played (days ago)',
  } as Record<string, string>)[field] ?? capital(field)
export const isText = (field: SmartField) => ['artist', 'title', 'album', 'genre'].includes(field)
export const smartTests = {
  contains: 'contains', lacks: 'doesn’t contain', equals: 'is', atLeast: 'is at least', atMost: 'is at most',
}
export type SmartTest = keyof typeof smartTests
export interface SmartRule {
  field: SmartField
  test: SmartTest
  value: string
}
export interface SmartList {
  id: string
  name: string
  any: boolean
  rules: SmartRule[]
}

const seconds = () => Date.now() / 1000
export const newId = () => Math.random().toString(36).slice(2) + Date.now().toString(36)
const holds = (text: string, wanted: string) => text.toLocaleLowerCase().includes(wanted.toLocaleLowerCase())

const fresh = () => ({
  songs: {} as Record<string, Song>,
  playlists: [] as SavedPlaylist[],
  smart: [
    { id: 'favorites', name: 'Favorites', any: false, rules: [{ field: 'rating', test: 'atLeast', value: '4' }] },
    { id: 'forgotten', name: 'Not Played Lately', any: false, rules: [{ field: 'played', test: 'atLeast', value: '30' }] },
  ] as SmartList[],
  folders: [] as { name: string; handle: FileSystemDirectoryHandle }[],
  podcasts: [] as Podcast[],
  columns: (['title', 'artist', 'album', 'length', 'rating'] as Column[]).map(column => ({
    column, width: columnWidth[column],
  })) as ColumnWidth[],
  browsing: true,
  details: true,
})

export const titleOf = (tags: Tags) => (tags.artist ? tags.artist + ' - ' + (tags.title ?? '') : (tags.title ?? ''))

type Picture = HTMLImageElement | HTMLCanvasElement
const largestPicture = 600

export class Catalog {
  store = fresh()
  private described = new Map<string, { title: string; tags: Tags }>()
  private pictures = new Map<string, { image: Picture; id: string }>()
  private asked = new Set<string>()
  private measuring = new Set<string>()
  private scanning = false
  private pictureCount = 0

  async load() {
    Object.assign(this.store, await files.get<object>('state', 'catalog'))
    this.noteAdditions()
  }
  save() {
    return files.put('state', 'catalog', this.store)
  }
  song(track: Track): Song {
    return this.store.songs[track.url] ?? {}
  }
  update(track: Track, change: (song: Song) => void) {
    change((this.store.songs[track.url] ??= {}))
    this.described.delete(track.url)
  }
  rating(track: Track) {
    return this.song(track).rating ?? 0
  }
  rate(tracks: Track[], stars: number) {
    for (const track of tracks) this.update(track, song => (song.rating = stars || undefined))
    app.refresh()
  }
  duration(track: Track) {
    return track.duration ?? this.song(track).duration ?? null
  }

  // Streams and untagged files are usually named "Artist - Title", sometimes after a track number.
  tags(track: Track): Tags {
    const known = this.described.get(track.url)
    if (known?.title === track.title) return known.tags
    const tags: Tags = { ...this.song(track).tags }
    if (!tags.title) {
      const parts = track.title.split(' - ')
      if (parts.length > 1 && /^\d{1,3}$/.test(parts[0])) {
        const number = parts.shift()!
        tags.track ||= number
      }
      if (parts.length > 1 && !tags.artist) tags.artist = parts.shift()!
      tags.title = parts.join(' - ')
    }
    if (!tags.album && track.album) tags.album = track.album
    if (!tags.artist) {
      const show = this.podcast(track)
      if (show) tags.artist = show.title
    }
    this.described.set(track.url, { title: track.title, tags })
    return tags
  }
  artist(track: Track) {
    const tags = this.tags(track)
    return tags.albumArtist || tags.artist || ''
  }
  noteAdditions() {
    const now = seconds()
    for (const track of app.prefs.library) (this.store.songs[track.url] ??= {}).added ??= now
  }

  async scan() {
    if (this.scanning) return
    this.scanning = true
    try {
      for (;;) {
        const urls = [...app.prefs.library, ...app.prefs.queue.tracks].filter(isFile).map(track => track.url)
        const waiting = [...new Set(urls)].filter(url => !this.store.songs[url]?.isRead).slice(0, 25)
        if (!waiting.length) break
        const titles = new Map<string, [string, string, number | undefined]>()
        for (const url of waiting) {
          const track = makeTrack(url, stem(files.name(url)))
          const before = this.displayTitle(track)
          const details = await readDetails(url)
          const part = fragment(url)
          this.update(track, song => {
            song.isRead = true
            if (!details) return
            song.tags = { ...details.tags }
            const range = rangeOf(url)
            const whole = details.duration ?? undefined
            song.duration = range && whole ? (range.end ?? whole) - range.start : whole
            song.rating ??= details.rating ?? undefined
            song.gain = details.gain ?? undefined
            song.kbps = details.kbps ?? undefined
            song.rate = details.rate ?? undefined
            song.channels = details.channels
            // The file's own details name the album, and the sheet names its songs.
            if (range) for (const field of ['title', 'artist', 'track']) delete song.tags[field]
          })
          if (details?.picture) await files.put('pictures', url, details.picture)
          if (details?.picture) this.forgetArt(track)
          if (!part || rangeOf(url) === null) {
            titles.set(url, [before, this.displayTitle(track), this.song(track).duration])
          }
        }
        this.retitle(titles)
      }
    } finally {
      this.scanning = false
    }
    void this.measureAll()
  }
  private displayTitle(track: Track) {
    const tags = this.song(track).tags
    return tags?.title ? titleOf(tags) : stem(files.name(track.url))
  }
  private everywhere(change: (track: Track) => void) {
    const { library, queue, recent, bookmarks } = app.prefs
    for (const list of [library, queue.tracks, recent, bookmarks, ...this.store.playlists.map(list => list.tracks)]) {
      list.forEach(change)
    }
  }
  // A title that someone typed or a playlist supplied stays as it is.
  private retitle(titles: Map<string, [string, string, number | undefined]>) {
    this.everywhere(track => {
      const found = titles.get(track.url)
      if (!found) return
      const [old, title, duration] = found
      if (track.title === old || track.title === stem(files.name(track.url))) track.title = title
      track.duration ??= duration
    })
    app.refresh()
  }
  edit(tracks: Track[], changes: Partial<Record<TagField, string>>) {
    for (const track of tracks) {
      const tags = { ...this.tags(track) }
      for (const [field, value] of Object.entries(changes)) {
        const text = value.trim()
        if (text) tags[field] = text
        else delete tags[field]
      }
      this.update(track, song => (song.tags = tags))
      const title = titleOf(tags)
      if (title) this.everywhere(other => {
        if (other.url === track.url) other.title = title
      })
    }
    app.refresh()
  }

  artId(track: Track) {
    return this.pictures.get(track.url)?.id ?? ''
  }
  forgetArt(track: Track) {
    this.pictures.delete(track.url)
    this.asked.delete(track.url)
  }
  art(track: Track): Picture | null {
    const known = this.pictures.get(track.url)
    if (known) return known.image
    if (!this.asked.has(track.url)) {
      this.asked.add(track.url)
      void this.loadArt(track)
    }
    return null
  }
  private async loadArt(track: Track) {
    const video = youtube(track.url)?.video
    const remote = video ? `https://i.ytimg.com/vi/${video}/hqdefault.jpg` : this.podcast(track)?.image
    const saved = await files.get<Blob>('pictures', track.url)
    const image = saved ? await open(URL.createObjectURL(saved)) : remote ? await open(remote) : null
    if (saved && image) URL.revokeObjectURL(image.src)
    if (!image) return
    if (this.pictures.size > 300) this.pictures.clear()
    this.pictures.set(track.url, { image: square(image), id: String(++this.pictureCount) })
    for (const view of app.surfaces) view.invalidate()
    app.media.refresh()
  }

  // Only runs when someone asks for it, because it sends the artist and title to Apple.
  async findDetails(track: Track) {
    const tags = this.tags(track)
    const words = [tags.artist, tags.title].filter(Boolean).join(' ')
      .replace(/\s*[([][^)\]]*(official|video|audio|lyric|remaster)[^)\]]*[)\]]/gi, '')
    interface Item {
      artistName?: string
      collectionName?: string
      primaryGenreName?: string
      releaseDate?: string
      artworkUrl100?: string
      trackNumber?: number
      trackCount?: number
    }
    const plain = (text = '') => text.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '')
    const artist = plain(tags.artist)
    const items = await itunes<Item>({ entity: 'song', limit: '10', term: words })
    const item = items.find(({ artistName }) => {
      const name = plain(artistName)
      return !artist || name.includes(artist) || (name && artist.includes(name))
    })
    if (!item) throw new Error(`Nothing was found for “${words}”.`)
    const values: Partial<Record<TagField, string>> = {
      album: item.collectionName, genre: item.primaryGenreName, year: item.releaseDate?.slice(0, 4),
      track: item.trackNumber ? item.trackNumber + (item.trackCount ? '/' + item.trackCount : '') : undefined,
    }
    const large = item.artworkUrl100?.replace('100x100bb', '600x600bb')
    const art = large ? await fetch(large).then(reply => (reply.ok ? reply.blob() : null)).catch(() => null) : null
    if (art) {
      await files.put('pictures', track.url, art)
      this.forgetArt(track)
    }
    return values
  }

  // Replay Gain tags aim for -18 LUFS. Current music and YouTube are near -14, so aim there.
  levelling(track: Track) {
    if (!app.prefs.evenVolume) return 0
    const { loudness, gain, peak } = this.song(track)
    const wanted = loudness !== undefined ? -14 - loudness : gain !== undefined ? gain + 4 : null
    if (wanted === null) {
      void this.measure(track)
      return 0
    }
    const room = peak === undefined ? 0 : -20 * Math.log10(Math.max(peak, 0.0001))
    return Math.max(-24, Math.min(wanted, Math.max(0, room), 12))
  }
  private async measure(track: Track) {
    const { url } = track
    if (!files.has(url) || this.song(track).loudness !== undefined || this.measuring.has(url)) return
    this.measuring.add(url)
    const blob = await files.quiet(url)
    const result = blob ? await measureLoudness(blob) : null
    if (!result) return
    this.update(track, song => Object.assign(song, result))
    if (app.current?.url === url) app.updateEQ()
  }
  async measureAll() {
    for (const track of [...app.prefs.queue.tracks, ...app.prefs.library]) {
      if (!app.prefs.evenVolume) return
      if (this.song(track).gain === undefined) await this.measure(track)
    }
  }

  add(tracks: Track[], id: string) {
    const list = this.store.playlists.find(list => list.id === id)
    if (!list || !tracks.length) return
    list.tracks.push(...tracks.map(track => ({ ...track })))
    app.flash('Added to ' + list.name)
    app.refresh()
  }
  create(name: string, tracks: Track[]) {
    const list = { id: newId(), name, tracks: tracks.map(track => ({ ...track })) }
    this.store.playlists.push(list)
    app.refresh()
    return list
  }

  podcast(track: Track) {
    if (!this.store.podcasts.length || isFile(track) || youtube(track.url)) return null
    return this.store.podcasts.find(show => show.dates[track.url] || show.episodes.some(e => e.url === track.url)) ?? null
  }
  async subscribe(feed: string) {
    if (!this.store.podcasts.some(show => show.feed === feed)) {
      app.flash('Adding podcast...', 30)
      try {
        const podcast = await readFeed(feed)
        this.store.podcasts.push(podcast)
        app.flash('Added ' + podcast.title, 3)
      } catch (error) {
        app.flash((error as Error).message, 5)
        return
      }
    }
    app.library.choose('podcast:' + feed)
  }
  refreshPodcasts() {
    for (const { feed } of this.store.podcasts) {
      void readFeed(feed).then(fresh => {
        const i = this.store.podcasts.findIndex(show => show.feed === feed)
        if (i < 0) return
        this.store.podcasts[i] = fresh
        app.refresh()
      }, () => {})
    }
  }
  async searchPodcasts(text: string) {
    interface Item {
      collectionName?: string
      artistName?: string
      feedUrl?: string
    }
    const items = await itunes<Item>({ media: 'podcast', limit: '50', term: text })
    return items.flatMap(({ collectionName, artistName, feedUrl }) => {
      if (!collectionName || !feedUrl) return []
      return [{ ...makeTrack(feedUrl, collectionName), album: artistName }]
    })
  }

  matches(list: SmartList, track: Track) {
    const rules = list.rules.filter(rule => rule.value.trim())
    if (!rules.length) return false
    return list.any ? rules.some(rule => this.test(rule, track)) : rules.every(rule => this.test(rule, track))
  }
  private test(rule: SmartRule, track: Track) {
    const wanted = rule.value.trim()
    const tags = this.tags(track)
    if (isText(rule.field)) {
      const text = tags[rule.field] ?? ''
      if (rule.test === 'lacks') return !holds(text, wanted)
      return rule.test === 'equals' ? text.toLocaleLowerCase() === wanted.toLocaleLowerCase() : holds(text, wanted)
    }
    const limit = Number(wanted)
    if (!Number.isFinite(limit)) return false
    const song = this.song(track)
    const age = (date?: number) => (date ? (seconds() - date) / 86400 : null)
    const duration = this.duration(track)
    const values: Partial<Record<SmartField, number | null>> = {
      year: tags.year ? parseFloat(tags.year) : null, rating: song.rating ?? 0, plays: app.prefs.counts[track.url] ?? 0,
      minutes: duration === null ? null : duration / 60, added: age(song.added), played: age(song.played),
    }
    const value = values[rule.field]
    if (value === null || value === undefined || Number.isNaN(value)) return false
    switch (rule.test) {
      case 'atMost':
        return value <= limit
      case 'equals':
        return ['minutes', 'added', 'played'].includes(rule.field) ? Math.trunc(value) === Math.trunc(limit) : value === limit
      case 'lacks':
        return value !== limit
      default:
        return value >= limit
    }
  }
}

// A picture from a site that shares it can also be shown by the visualizers.
async function open(address: string) {
  for (const isShared of [true, false]) {
    const image = new Image()
    if (isShared) image.crossOrigin = 'anonymous'
    image.src = address
    try {
      await image.decode()
      return image
    } catch {}
  }
  return null
}
// YouTube thumbnails are 480 by 360 with black bars above and below a wide picture.
function square(image: HTMLImageElement) {
  const { naturalWidth: w, naturalHeight: h } = image
  const side = Math.min(w, w === 480 && h === 360 ? 270 : h)
  const canvas = document.createElement('canvas')
  canvas.width = canvas.height = Math.min(side, largestPicture)
  const context = canvas.getContext('2d')!
  context.imageSmoothingQuality = 'high'
  context.drawImage(image, (w - side) / 2, (h - side) / 2, side, side, 0, 0, canvas.width, canvas.width)
  return canvas
}
