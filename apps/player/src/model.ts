export interface YouTubeLink {
  video: string | null
  list: string | null
  start: number
}

const hosts = ['youtube.com', 'youtu.be', 'youtube-nocookie.com']
const parsed = (text: string) => {
  try {
    return new URL(text)
  } catch {
    return null
  }
}
export const ownedByYouTube = (url: string) => {
  const host = parsed(url)?.hostname.toLowerCase() ?? ''
  return hosts.some(name => host === name || host.endsWith('.' + name))
}

const links = new Map<string, YouTubeLink | null>()

export function youtube(address: string): YouTubeLink | null {
  const known = links.get(address)
  if (known !== undefined) return known
  let link: YouTubeLink | null = null
  const url = ownedByYouTube(address) ? parsed(address) : null
  if (url && ['http:', 'https:'].includes(url.protocol)) {
    const path = url.pathname.split('/').filter(Boolean)
    let id = url.searchParams.get('v')
    if (url.hostname.endsWith('youtu.be')) id = path[0]
    else if (['live', 'embed', 'shorts', 'v'].includes(path[0])) id = path[1]
    const list = url.searchParams.get('list')
    const video = id && /^[\w-]{11}$/.test(id) ? id : null
    const lists = list && /^[\w-]{2,128}$/.test(list) ? list : null
    if (video || lists) {
      let start = 0
      const time = url.searchParams.get('t') ?? url.searchParams.get('start') ?? ''
      for (const [, count, unit] of time.matchAll(/(\d{1,7})([hms]?)/g)) {
        start += Number(count) * (unit === 'h' ? 3600 : unit === 'm' ? 60 : 1)
      }
      link = { video, list: lists, start: Math.min(start, 86400) }
    }
  }
  if (links.size > 5000) links.clear()
  links.set(address, link)
  return link
}

// Local files have the address "file:" and an id. The player keeps the files themselves.
export interface Track {
  url: string
  title: string
  duration?: number
  album?: string
  video?: boolean
}

export const isFile = (track: Track) => track.url.startsWith('file:')
export const fileId = (url: string) => url.slice(5).split('#')[0]
export const fragment = (url: string) => url.split('#')[1] ?? ''
export const nameOf = (path: string) => path.split('/').pop()!
export const extension = (name: string) => /\.([^./]+)$/.exec(name)?.[1].toLowerCase() ?? ''
export const stem = (name: string) => nameOf(name).replace(/\.[^.]+$/, '')

export function makeTrack(url: string, title?: string): Track {
  if (title) return { url, title }
  const link = youtube(url)
  if (link) return { url, title: 'YouTube: ' + (link.video ?? link.list ?? '') }
  return { url, title: parsed(url)?.hostname || url }
}

export function linkTrack(value: string): Track | null {
  let text = value.trim()
  if (/^((www|m|music)\.)?(youtube\.com|youtu\.be)\//i.test(text)) text = 'https://' + text
  const url = parsed(text)
  if (!url || !['http:', 'https:'].includes(url.protocol) || !url.hostname) return null
  if (ownedByYouTube(text) && !youtube(text)) return null
  return makeTrack(url.href)
}

export function rangeOf(url: string): { start: number; end: number | null } | null {
  const match = /^t=([\d.]+)(?:,([\d.]+))?$/.exec(fragment(url))
  if (!match) return null
  const start = Number(match[1])
  const end = match[2] ? Number(match[2]) : null
  return { start, end: end !== null && end > start ? end : null }
}
export function songOf(url: string) {
  const match = /^song=(\d{1,5})$/.exec(fragment(url))
  return match ? Number(match[1]) - 1 : undefined
}

function shuffled<T>(items: T[]) {
  for (let i = items.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1))
    ;[items[i], items[j]] = [items[j], items[i]]
  }
  return items
}

export class Queue {
  tracks: Track[] = []
  index = 0
  shuffle = false
  loop = 0
  bag: number[] = []
  history: number[] = []

  static from(saved: Partial<Queue> = {}) {
    return Object.assign(new Queue(), saved)
  }
  copy() {
    return Queue.from({ ...this, bag: [...this.bag], history: [...this.history] })
  }
  get current(): Track | null {
    return this.tracks[this.index] ?? null
  }
  resetShuffle() {
    this.bag = shuffled(this.tracks.map((_, i) => i).filter(i => i !== this.index))
    this.history = []
  }
  select(i: number) {
    this.index = this.tracks[i] ? i : 0
    this.resetShuffle()
  }
  advance(delta: number, automatic = false) {
    if (!this.tracks.length) return false
    if (automatic && this.loop === 2) return true
    if (this.shuffle) {
      if (delta < 0) {
        const last = this.history.pop()
        if (last === undefined) return true
        this.bag.push(this.index)
        this.index = last
        return true
      }
      if (!this.bag.length) {
        if (automatic && this.loop === 0) return false
        this.resetShuffle()
      }
      this.history.push(this.index)
      this.index = this.bag.pop() ?? this.index
      return true
    }
    if (automatic && this.index === this.tracks.length - 1 && this.loop === 0) return false
    this.index = (this.index + delta + this.tracks.length) % this.tracks.length
    return true
  }
}

export const formats = {
  sound: [
    'mp3', 'mp2', 'mp1', 'm4a', 'aac', 'alac', 'flac', 'wav', 'aif', 'aiff', 'aifc', 'caf', 'au', 'snd', 'ogg', 'oga',
    'opus', 'wma', 'ape', 'wv', 'tta', 'ac3', 'dts', 'mka', 'amr', 'dsf', 'dff',
  ],
  modules: [
    'mod', 'xm', 's3m', 'it', 'mptm', 'mtm', '669', 'stm', 'ult', 'med', 'okt', 'far', 'amf', 'dmf', 'psm', 'umx',
  ],
  games: ['nsf', 'nsfe', 'spc', 'gbs', 'vgm', 'vgz', 'gym', 'hes', 'kss', 'ay', 'sap'],
  midi: ['mid', 'midi', 'rmi', 'kar'],
  movies: [
    'nsv', 'mp4', 'm4v', 'mov', 'mkv', 'webm', 'avi', 'wmv', 'asf', 'flv', 'mpg', 'mpeg', 'vob', 'ts', 'm2ts', 'mts',
    '3gp', 'ogv',
  ],
}
export const media = Object.values(formats).flat()
export const lists = ['m3u', 'm3u8', 'pls', 'xspf', 'cue']

export function decodeText(data: ArrayBuffer) {
  try {
    return new TextDecoder('utf-8', { fatal: true }).decode(data)
  } catch {
    // Winamp saves .m3u and .pls files in the Windows ANSI code page.
    return new TextDecoder('windows-1252').decode(data)
  }
}

export type Resolve = (line: string) => string | null

export function parsePlaylist(content: string, name: string, self: string, resolve: Resolve): Track[] {
  const type = extension(name)
  if (type === 'xspf') return readXspf(content, resolve)
  const lines = content.split(/\r\n|\r|\n/).map(line => line.trim())
  if (lines.some(line => line.startsWith('#EXT-X-'))) return [makeTrack(self)]
  const fields = new Map<string, string>()
  for (const line of lines) {
    const match = /^(title|length)(\d+)=(.*)$/i.exec(line)
    if (match) fields.set(match[1].toLowerCase() + match[2], match[3])
  }
  const result: Track[] = []
  let title: string | undefined
  let length: number | undefined
  for (let line of lines) {
    if (!line || result.length === 100_000) continue
    const info = /^#EXTINF:([^,]*),?(.*)$/.exec(line)
    if (info) {
      length = parseFloat(info[1])
      title = info[2] || undefined
      continue
    }
    if (line.startsWith('#')) continue
    if (type === 'pls') {
      const match = /^file(\d*)=(.+)$/i.exec(line)
      if (!match) continue
      title = fields.get('title' + match[1])
      length = Number(fields.get('length' + match[1]))
      line = match[2]
    }
    const url = resolve(line)
    if (url) {
      const track = makeTrack(url, title)
      if (length && length > 0 && length < 1e8) track.duration = length
      result.push(track)
    }
    title = length = undefined
  }
  return result
}

function readXspf(content: string, resolve: Resolve) {
  const page = new DOMParser().parseFromString(content, 'application/xml')
  return [...page.getElementsByTagName('track')].slice(0, 100_000).flatMap(node => {
    const field = (name: string) => node.getElementsByTagName(name)[0]?.textContent?.trim() ?? ''
    const location = field('location')
    if (!location) return []
    let plain = location
    if (!location.includes('://')) {
      try {
        plain = decodeURIComponent(location)
      } catch {}
    }
    const url = resolve(plain)
    if (!url) return []
    const track = makeTrack(url, [field('creator'), field('title')].filter(Boolean).join(' - ') || undefined)
    const length = Number(field('duration'))
    if (length > 0 && length < 1e11) track.duration = length / 1000
    if (field('album')) track.album = field('album')
    return [track]
  })
}

export function writePlaylist(tracks: Track[], address: (track: Track) => string) {
  const rows = tracks.map(track => {
    const length = track.duration === undefined ? -1 : wholeSeconds(track.duration)
    return `#EXTINF:${length},${track.title.replace(/[\r\n]+/g, ' ')}\n${address(track)}\n`
  })
  return '#EXTM3U\n' + rows.join('')
}

// Each track of a CUE sheet plays a part of one file, written as an address ending in #t=12.5,190.25.
export function readCue(content: string, find: (name: string) => string | null) {
  interface Entry {
    file: string
    title: string
    performer: string
    start: number | null
  }
  const entries: Entry[] = []
  let file: string | null = null
  let album = ''
  let performer = ''
  let track: Entry | null = null
  const unquoted = (value: string) => (value.startsWith('"') ? value.slice(1).split('"')[0] : value)
  for (const line of content.split(/\r\n|\r|\n/)) {
    const match = /^\s*(\S+)\s+(.*?)\s*$/.exec(line)
    if (!match) continue
    const [, word, value] = match
    switch (word.toUpperCase()) {
      case 'FILE':
        file = find(value.startsWith('"') ? unquoted(value) : value.replace(/ [^ ]*$/, ''))
        track = null
        break
      case 'TRACK':
        track = value.toUpperCase().endsWith('AUDIO') && entries.length < 1000 && file
          ? { file, title: '', performer: '', start: null }
          : null
        if (track) entries.push(track)
        break
      case 'TITLE':
        if (track) track.title = unquoted(value)
        else album = unquoted(value)
        break
      case 'PERFORMER':
        if (track) track.performer = unquoted(value)
        else performer = unquoted(value)
        break
      case 'INDEX': {
        const time = /^0*1\s+(\d+):(\d+):(\d+)$/.exec(value)
        // Minutes, seconds and frames of 1/75 second.
        if (track && time) track.start = Number(time[1]) * 60 + Number(time[2]) + Number(time[3]) / 75
      }
    }
  }
  const timed = entries.filter(entry => entry.start !== null)
  return timed.map((entry, i) => {
    const start = entry.start!
    const next = timed[i + 1]?.file === entry.file ? timed[i + 1].start : null
    const end = next !== null && next > start ? next : null
    const title = entry.title || `Track ${i + 1}`
    const artist = entry.performer || performer
    const made = makeTrack(
      `${entry.file}#t=${start.toFixed(3)}${end === null ? '' : ',' + end.toFixed(3)}`,
      artist ? `${artist} - ${title}` : title,
    )
    if (end !== null) made.duration = end - start
    if (album) made.album = album
    return made
  })
}

export const wholeSeconds = (seconds: number) =>
  Number.isFinite(seconds) ? Math.floor(Math.max(0, Math.min(seconds, 1e8))) : 0
const two = (value: number) => String(value).padStart(2, '0')

export function clockText(seconds: number) {
  const t = wholeSeconds(seconds)
  return `${two(Math.floor(t / 60))}:${two(t % 60)}`
}
export function trackTime(seconds: number) {
  const t = wholeSeconds(seconds)
  const hours = Math.floor(t / 3600)
  const minutes = Math.floor(t / 60)
  return hours ? `${hours}:${two(minutes % 60)}:${two(t % 60)}` : `${minutes}:${two(t % 60)}`
}
