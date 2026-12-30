import { files } from './files'
import { app } from './state'
import type { TickerLine } from './type'

export interface LyricLine {
  text: string
  marks: { place: number; time: number }[]
}

function timeAt({ marks }: LyricLine, place: number) {
  const next = marks.findIndex(mark => mark.place >= place)
  if (next < 0) return marks[marks.length - 1].time
  if (next === 0 || marks[next].place <= place) return marks[next].time
  const a = marks[next - 1]
  const b = marks[next]
  return a.time + ((b.time - a.time) * (place - a.place)) / (b.place - a.place)
}

const simple: [RegExp, string][] = [[/[’‘]/g, "'"], [/[“”]/g, '"'], [/…/g, '...'], [/[–—]/g, '-']]

export function parseLyrics(text: string): LyricLine[] {
  let shift = 0
  const lines: { time: number; text: string }[] = []
  for (const line of text.split(/\r\n|\r|\n/)) {
    if (!line || line.length >= 1000) continue
    if (lines.length > 2000) break
    const offset = /^\[offset:\s*([+-]?\d+)\]/.exec(line)
    if (offset) shift = Math.max(-60, Math.min(60, Number(offset[1]) / 1000))
    let rest = line
    const times: number[] = []
    for (;;) {
      const stamp = /^\s*\[(\d{1,4}):(\d{1,4}(?:[.:]\d+)?)\]/.exec(rest)
      if (!stamp) break
      times.push(Number(stamp[1]) * 60 + Number(stamp[2].replace(':', '.')))
      rest = rest.slice(stamp[0].length)
    }
    let words = rest.replace(/<\d+:\d+(?:[.:]\d+)?>/g, '').trim()
    for (const [fancy, plain] of simple) words = words.replace(fancy, plain)
    for (const time of times) lines.push({ time, text: words })
  }
  lines.sort((a, b) => a.time - b.time)
  return lines.flatMap(({ time, text }, i) => {
    if (!text) return []
    const next = lines[i + 1]?.time ?? Infinity
    const end = Math.max(time + 0.05, Math.min(next - 0.05, time + Math.max(1, text.length * 0.08)))
    return [{ text, marks: [{ place: 0, time: time - shift }, { place: text.length, time: end - shift }] }]
  })
}

// One lyric at a time, holding still. A line too long for the display comes in parts.
export class LyricParts {
  private readonly parts: { text: string; start: number }[]
  constructor(readonly key: string, lines: LyricLine[], width: number, make: (text: string) => TickerLine) {
    this.parts = lines.flatMap(line =>
      split(line.text, width, make).map(([text, place]) => ({ text, start: timeAt(line, place) })))
  }
  // Each part appears just before it is sung, with a moment to read it.
  text(time: number) {
    return this.parts.findLast(part => part.start - 0.15 <= time)?.text
  }
}

// Parts of similar length, so that no word is left to flash by on its own.
function split(text: string, width: number, make: (text: string) => TickerLine): [string, number][] {
  if (make(text).width <= width) return [[text, 0]]
  const cut = (limit: number) => {
    const parts: [string, number][] = []
    let start = 0
    while (start < text.length) {
      let end = start
      for (let i = start + 1; i <= text.length; i++) {
        if (i < text.length && text[i] !== ' ') continue
        if (make(text.slice(start, i)).width > limit) break
        end = i
      }
      if (end === start) {
        end = start + 1
        while (end < text.length && make(text.slice(start, end + 1)).width <= limit) end++
      }
      parts.push([text.slice(start, end), start])
      start = end
      while (text[start] === ' ') start++
    }
    return parts
  }
  let best = cut(width)
  for (const share of [0.9, 0.8, 0.7, 0.6, 0.5]) {
    const tighter = cut(width * share)
    if (tighter.length !== best.length) break
    best = tighter
  }
  return best
}

interface Match {
  trackName?: string
  artistName?: string
  duration?: number
  syncedLyrics?: string
}

function plain(title: string) {
  const bare = title.replace(/[([][^)\]]*[)\]]/g, '').replace(/\s(feat|ft)\.?\s.*$/i, '').trim()
  return bare || title
}
function words(text: string) {
  const folded = text.normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase().replace(/['’]/g, '')
  return ' ' + folded.split(/[^\p{L}\p{N}]+/u).filter(Boolean).join(' ') + ' '
}

async function find(artist: string, title: string, length: number, signal: AbortSignal) {
  const short = plain(title)
  const whole = words(artist + ' ' + title)
  const queries: Record<string, string>[] = [{ artist_name: artist, track_name: title }]
  if (short !== title) queries.push({ artist_name: artist, track_name: short })
  queries.push({ q: plain(artist) + ' ' + short })
  for (const query of queries) {
    if (Object.values(query).includes('')) continue
    const reply = await fetch('https://lrclib.net/api/search?' + new URLSearchParams(query), { signal })
    if (!reply.ok) throw new Error('The lyrics service is unavailable.')
    const found = ((await reply.json()) as Match[]).filter(({ trackName, artistName, duration, syncedLyrics }) => {
      if (!trackName || !artistName || !duration || !syncedLyrics || syncedLyrics.length > 100_000) return false
      // Another recording of the same song has other timings, so the length must agree.
      return Math.abs(duration - length) <= 3 && whole.includes(words(plain(trackName))) &&
        whole.includes(words(plain(artistName.split(/[,&;]/)[0])))
    })
    found.sort((a, b) => Math.abs(a.duration! - length) - Math.abs(b.duration! - length))
    const text = found.map(match => match.syncedLyrics!).find(lyrics => parseLyrics(lyrics).length)
    if (text) return text
  }
  return null
}

// Timed lyrics from LRCLIB, kept for the next time.
export class Lyrics {
  lines: LyricLine[] = []
  edition = 0
  private song = ''
  private search: AbortController | null = null

  private get playing() {
    return app.playingTrack ?? app.current
  }
  private get isActive() {
    return app.status === 'playing' || app.status === 'paused'
  }
  get showing() {
    return app.prefs.lyrics && this.isActive && this.lines.length > 0 && this.playing?.url === this.song
  }
  private show(lines: LyricLine[]) {
    this.lines = lines
    this.edition++
    if (lines.length && app.message === 'Finding lyrics...') app.messageUntil = 0
  }
  private forget() {
    this.search?.abort()
    this.search = null
    this.song = ''
    this.show([])
  }
  toggle() {
    app.prefs.lyrics = !app.prefs.lyrics
    this.forget()
    this.update()
    if (!app.prefs.lyrics) app.flash('Lyrics off', 0.8)
    else if (!this.isActive) app.flash('Lyrics on')
    else if (!this.song) app.flash('No lyrics for this song', 2.5)
    else if (!this.lines.length) app.flash('Finding lyrics...', 40)
    else app.messageUntil = 0
  }
  update() {
    const track = this.playing
    if (!app.prefs.lyrics || !this.isActive || !track || app.duration <= 0 || track.url === this.song) return
    this.forget()
    this.song = track.url
    const { signal } = (this.search = new AbortController())
    void this.load(track.url, app.catalog.tags(track), app.duration, signal)
  }
  private async load(url: string, tags: Record<string, string>, length: number, signal: AbortSignal) {
    try {
      const saved = await files.get<string>('lyrics', url)
      const text = saved ?? tags.lyrics ?? (await find(tags.artist ?? '', tags.title ?? '', length, signal))
      if (signal.aborted) return
      const lines = text ? parseLyrics(text) : []
      if (!text || !lines.length) {
        app.flash('No lyrics for this song', 2.5)
        return
      }
      if (!saved) void files.put('lyrics', url, text)
      this.show(lines)
    } catch {
      if (!signal.aborted) app.flash('Could not get lyrics', 2.5)
    }
  }
}
