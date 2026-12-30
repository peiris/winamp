import { audio, DecodedDeck, MediaDeck, YouTubeDeck, type Deck } from './deck'
import { Desk } from './desk'
import { tell } from './dialog'
import { choose, files, type Found } from './files'
import { songsFrom } from './intake'
import {
  decodeText, extension, isFile, linkTrack, lists, media, nameOf, parsePlaylist, rangeOf, songOf, youtube, type Track,
} from './model'
import { music, shoutcast } from './online'
import { barFalls, peakFalls } from './settings'
import { packages } from './skins'
import { playsNatively } from './sound'
import { Spectrum } from './spectrum'
import { app } from './state'

type Status = 'stopped' | 'loading' | 'playing' | 'paused'
interface Start {
  keepOrder?: boolean
  crossfade?: boolean
  from?: number | null
  advancing?: { delta: number; automatic: boolean }
}

const now = () => performance.now() / 1000
const largestDownload = 200 << 20

export class Playback extends Desk {
  status: Status = 'stopped'
  elapsed = 0
  duration = 0
  deck: Deck | null = null
  readonly spectrum = new Spectrum()
  playingTrack: Track | null = null
  message = ''
  messageUntil = 0
  stopAfter = false
  // What a radio or TV station says it is playing.
  protected onAir: string | null = null
  private outgoing: Deck | null = null
  private generation = 0
  private counted = false
  private restored = false
  private hasPictures = false
  private isWatching = false
  private advancing: Start['advancing'] | null = null
  private fade = 0
  private measured = 0
  private lookup: AbortController | null = null
  private station = { url: '', since: 0 }

  get current() {
    return this.prefs.queue.current
  }
  private get gain() {
    return this.prefs.muted ? 0 : this.prefs.volume / 100
  }
  private setStatus(status: Status) {
    if (status === this.status) return
    this.status = status
    for (const view of this.surfaces) view.invalidate()
  }
  changeVolume(value: number) {
    const { prefs } = this
    prefs.volume = Math.round(Math.min(100, Math.max(0, value)))
    prefs.muted = false
    this.applyVolume()
    this.flash(`Volume: ${prefs.volume}%`)
  }
  private get progress() {
    return this.outgoing ? Math.min(1, Math.max(0, this.elapsed / this.prefs.fadeSeconds)) : 1
  }
  applyVolume() {
    const { progress, gain } = this
    if (this.deck) this.deck.volume = gain * progress
    if (this.outgoing) this.outgoing.volume = gain * (1 - progress)
  }
  flash(text: string, seconds = 1.4) {
    this.message = text
    this.messageUntil = now() + seconds
    this.player?.invalidate()
  }
  refresh() {
    this.playlist.rebuild()
    this.library.rebuild()
    this.player.invalidate()
  }

  async add(tracks: Track[], replace: boolean) {
    if (!tracks.length) {
      this.flash('No playable tracks')
      return
    }
    const { queue, library } = this.prefs
    const fresh = tracks.map(track => ({ ...track }))
    if (replace) {
      this.stop()
      queue.tracks = []
    }
    queue.tracks.push(...fresh)
    const known = new Set(library.map(track => track.url))
    for (const track of fresh) {
      if (!isFile(track) || known.has(track.url)) continue
      known.add(track.url)
      library.push({ ...track })
    }
    app.catalog.noteAdditions()
    void app.catalog.scan()
    queue.resetShuffle()
    if (replace) {
      this.playAt(0)
    } else {
      this.flash('Enqueued ' + tracks.length)
      this.refresh()
    }
  }
  async receive(found: Found[], replace: boolean) {
    const isPackage = ({ file }: Found) => packages.includes(extension(file.name))
    for (const { file } of found.filter(isPackage)) await app.skins.install(file)
    const rest = found.filter(item => !isPackage(item))
    if (!rest.length) return
    if (rest.length > 200) this.flash('Reading files...', 60)
    const tracks = await songsFrom(rest)
    await this.add(tracks, replace)
  }
  async openFiles(how: { append?: boolean; folder?: boolean; playlist?: boolean } = {}) {
    const types = how.playlist ? lists : [...media, ...lists, ...packages]
    const found = await choose(types, { folder: how.folder, many: true })
    if (found.length) await this.receive(found, !how.append)
  }

  private name(title: string) {
    const { current: track, duration } = this
    if (!track || (title === track.title && !(duration > 0 && track.duration === undefined))) return
    track.title = title
    if (duration > 0 && !this.deck?.isLive) track.duration = duration
    const i = this.prefs.recent.findIndex(other => other.url === track.url)
    if (i >= 0) this.prefs.recent[i] = { ...track }
    this.refresh()
  }
  private started() {
    const { current: track, prefs, deck } = this
    this.setStatus('playing')
    this.advancing = null
    if (this.counted || !track) return
    this.counted = true
    prefs.recent = [{ ...track }, ...prefs.recent.filter(other => other.url !== track.url)].slice(0, 200)
    prefs.counts[track.url] = (prefs.counts[track.url] ?? 0) + 1
    app.catalog.update(track, song => (song.played = Date.now() / 1000))
    this.playingTrack = track
    app.notifier.announce(track)
    if (deck instanceof MediaDeck && deck.source === 'stream') void this.keepOffline(track, deck)
    this.resumeVisuals()
    this.refresh()
  }
  // A finished file from the web is kept, so that it plays again without a connection.
  private async keepOffline(track: Track, deck: MediaDeck) {
    await new Promise(resolve => setTimeout(resolve, 5000))
    if (this.deck !== deck || !deck.canShare || deck.isLive || deck.duration <= 0) return
    if (shoutcast.owns(track.url) || extension(new URL(track.url).pathname) === 'm3u8' || files.has(track.url)) return
    try {
      const reply = await fetch(track.url)
      const size = Number(reply.headers.get('content-length'))
      if (!reply.ok || !size || size > largestDownload) {
        void reply.body?.cancel()
        return
      }
      if (!(await files.saveOffline(track.url, await reply.blob()))) return
    } catch {
      return
    }
    const { library } = this.prefs
    if (!library.some(other => other.url === track.url)) library.push({ ...track })
    app.catalog.noteAdditions()
    this.library.rebuild()
  }

  prepareTransport() {
    if (this.status === 'stopped' && this.lib.visible) this.library.cueResults()
  }
  play() {
    if (this.status !== 'paused' && this.lib.visible) this.library.cueResults()
    if (!this.current) void this.openFiles()
    else if (this.status === 'paused') this.pause()
    else this.playAt(this.prefs.queue.index)
  }
  get isStarted() {
    return this.status === 'playing' || this.status === 'loading'
  }
  playPause() {
    if (this.status === 'stopped') this.play()
    else this.pause()
  }
  protected restorePlayback() {
    const { current: track, prefs } = this
    if (!track) return
    this.playlist.reveal(prefs.queue.index)
    this.library.selectTrack(track)
    if (prefs.resume === null || !track.duration || prefs.resume >= track.duration) return
    this.elapsed = prefs.resume
    this.duration = track.duration
    this.restored = true
    this.setStatus('paused')
  }

  playAt(index: number, { keepOrder, crossfade, from = null, advancing }: Start = {}) {
    const { queue } = this.prefs
    if (!queue.tracks[index]) return
    if (crossfade && this.deck) {
      this.outgoing?.stop()
      this.outgoing = this.deck
      this.outgoing.finished = null
      this.deck = null
    }
    const previous = this.playingTrack
    this.stop(crossfade)
    this.advancing = advancing ?? null
    if (!keepOrder) queue.select(index)
    const track = this.current
    if (!track) return
    let position = from
    if (position === null && previous?.url !== track.url && app.catalog.podcast(track)) {
      position = app.catalog.song(track).position ?? null
    }
    this.playlist.reveal(index)
    this.library.followPlayback(track)
    this.refresh()
    this.setStatus('loading')
    this.messageUntil = 0
    if (position !== null) {
      this.elapsed = position
      this.duration = track.duration ?? 0
    }
    audio()
    const link = youtube(track.url)
    if (link?.video) {
      this.begin(new YouTubeDeck(link.video, position ?? link.start), track, null, false)
      this.loadVideo(this.deck!.pictures!)
      if (this.isWatching) this.showVideo(this.deck!.pictures)
    } else if (link?.list) {
      void this.openYouTubeList(link.list)
    } else if (files.has(track.url)) {
      void this.openFile(track, position, !!crossfade)
    } else if (isFile(track)) {
      this.failed('This file is no longer in the player. Add it again.')
    } else if (shoutcast.owns(track.url)) {
      this.station = { url: track.url, since: now() }
      this.begin(new MediaDeck(shoutcast.stream(track.url), 'stream'), track, null, false)
    } else if (['pls', 'm3u', 'xspf'].includes(extension(new URL(track.url).pathname))) {
      void this.openList(track)
    } else {
      this.begin(new MediaDeck(track.url, 'stream', null, track.duration), track, position, false)
    }
  }
  private replaceCurrent(items: Track[]) {
    const { queue } = this.prefs
    const slot = queue.index
    queue.tracks.splice(slot, 1, ...items)
    this.playAt(slot)
  }
  private async openYouTubeList(list: string) {
    const ticket = this.generation
    this.lookup = new AbortController()
    try {
      const items = await music.playlist(list, this.lookup.signal)
      if (this.generation !== ticket) return
      if (!items.length) throw new Error('No playable video found.')
      this.replaceCurrent(items)
    } catch (error) {
      if (this.generation === ticket) this.unreachable((error as Error).message)
    }
  }
  private async openList(track: Track) {
    const ticket = this.generation
    this.lookup = new AbortController()
    const reply = await fetch(track.url, { signal: this.lookup.signal }).catch(() => null)
    const data = reply?.ok ? await reply.arrayBuffer().catch(() => null) : null
    if (this.generation !== ticket) return
    const name = nameOf(new URL(track.url).pathname)
    const near = (line: string) => {
      const link = linkTrack(line)
      if (link) return link.url
      try {
        return new URL(line, track.url).href
      } catch {
        return null
      }
    }
    const items = data && data.byteLength < 1e6 ? parsePlaylist(decodeText(data), name, track.url, near) : []
    const nested = items.some(item => ['m3u', 'pls', 'xspf'].includes(extension(item.url)))
    if (!items.length || nested) {
      if (!data) this.unreachable('This playlist doesn’t allow other sites to read it.')
      else this.failed('Could not open this playlist.')
      return
    }
    this.replaceCurrent(items)
  }
  private async openFile(track: Track, position: number | null, crossfade: boolean) {
    const ticket = this.generation
    const blob = await files.blob(track.url)
    if (this.generation !== ticket) return
    if (!blob) {
      this.failed('The browser can no longer open this file. Add it again.')
      return
    }
    const name = isFile(track) ? files.name(track.url) : nameOf(new URL(track.url).pathname)
    const range = rangeOf(track.url)
    const decode = async (from: number | null, fading: boolean) => {
      const turn = this.generation
      try {
        const { openDecoder } = await import('./codecs/index')
        const decoder = await openDecoder(blob, name, songOf(track.url))
        if (this.generation !== turn) decoder.close()
        else this.begin(new DecodedDeck(decoder, range), track, from, fading)
      } catch (error) {
        if (this.generation === turn) this.failed((error as Error).message)
      }
    }
    if (!playsNatively(name) && !blob.type.startsWith('audio/')) {
      await decode(position, crossfade)
      return
    }
    const deck = new MediaDeck(URL.createObjectURL(blob), 'file', range, track.duration)
    this.begin(deck, track, position, crossfade)
    deck.failed = () => {
      const { elapsed } = this
      this.deck?.stop()
      this.deck = null
      void decode(elapsed || position, false)
    }
  }

  private begin(deck: Deck, track: Track, position: number | null, crossfade: boolean) {
    const { prefs } = this
    this.deck = deck
    if (deck instanceof MediaDeck) deck.channels = app.catalog.song(track).channels ?? 2
    this.duration = deck.duration || (track.duration ?? 0)
    const gains = prefs.byTrack[track.url]
    if (prefs.autoEQ && gains) {
      prefs.gains = [...gains]
      prefs.eq = true
    }
    deck.configure(app.catalog.levelling(track))
    deck.volume = crossfade ? 0 : this.gain
    deck.started = () => this.started()
    deck.finished = () => this.ended(deck)
    deck.failed = problem => this.broken(deck, track, problem)
    deck.titled = title => {
      if (this.deck !== deck) return
      if (deck.source !== 'youtube') this.announce(title)
      else if (track.title.startsWith('YouTube: ')) this.name(title)
    }
    if (position) deck.seek(Math.min(position, Math.max(0, (this.duration || Infinity) - 0.1)))
    if (this.status === 'paused') return
    deck.play()
  }
  private ended(deck: Deck) {
    // The server function that carries a station ends after a few minutes, and a station itself never does.
    if (this.deck === deck && this.current?.url === this.station.url && now() - this.station.since > 20) {
      this.playAt(this.prefs.queue.index, { keepOrder: true })
      return
    }
    this.next(1, { automatic: true })
  }
  private async broken(deck: Deck, track: Track, problem: string) {
    if (this.deck !== deck) return
    if (track.url === this.station.url && now() - this.station.since > 20) {
      this.ended(deck)
      return
    }
    const { handles, openDecoder } = await import('./codecs/index')
    if (this.deck !== deck) return
    const name = deck.source === 'stream' && !shoutcast.owns(track.url) ? nameOf(new URL(track.url).pathname) : ''
    if (handles(name)) {
      const ticket = this.generation
      const reply = await fetch(track.url).catch(() => null)
      const size = Number(reply?.headers.get('content-length'))
      const blob = reply?.ok && size && size < largestDownload ? await reply.blob().catch(() => null) : null
      const decoder = blob ? await openDecoder(blob, name).catch(() => null) : null
      if (this.generation !== ticket) {
        decoder?.close()
        return
      }
      if (decoder) {
        deck.stop()
        this.begin(new DecodedDeck(decoder), track, this.elapsed, false)
        return
      }
    }
    if (deck.source === 'file') this.failed(problem)
    else this.unreachable(problem)
  }
  private announce(title: string) {
    if (title === this.onAir) return
    this.onAir = title
    for (const view of this.surfaces) view.invalidate()
  }
  private unreachable(problem: string) {
    const { advancing } = this
    if (navigator.onLine || !advancing) {
      this.failed(navigator.onLine ? problem : 'There is no internet connection.')
      return
    }
    const queue = this.prefs.queue.copy()
    for (let i = 0; i < queue.tracks.length; i++) {
      if (!queue.advance(advancing.delta, advancing.automatic) || !queue.current) break
      if (!files.has(queue.current.url)) continue
      this.prefs.queue = queue
      this.playAt(queue.index, { keepOrder: true })
      return
    }
    this.failed('There is no internet connection, and no other song here is saved offline.')
  }
  failed(problem: string) {
    const title = this.current?.title ?? 'track'
    this.stop()
    this.flash(problem, 8)
    void tell('Playback Error', `Unable to play ${title}\n${problem}`)
  }
  blocked() {
    if (this.status !== 'loading' && this.status !== 'playing') return
    this.setStatus('paused')
    this.flash('Press Play to start the sound', 6)
  }
  pausedOutside() {
    if (this.status === 'playing') this.setStatus('paused')
  }
  pause() {
    const { deck, outgoing, prefs } = this
    if (this.status === 'paused') {
      if (this.restored || !deck) this.playAt(prefs.queue.index, { keepOrder: true, from: this.elapsed })
      else if (deck.isLive) this.playAt(prefs.queue.index, { keepOrder: true })
      else {
        deck.play()
        outgoing?.play()
        this.setStatus('playing')
      }
    } else if (this.status !== 'stopped') {
      deck?.pause()
      outgoing?.pause()
      this.setStatus('paused')
      this.spectrum.reset()
    }
    app.media.update(true)
  }
  fadeStop() {
    if (this.status !== 'playing') {
      this.stop()
      return
    }
    clearInterval(this.fade)
    this.outgoing?.stop()
    this.outgoing = null
    let step = 20
    this.fade = window.setInterval(() => {
      if (--step > 0 && this.deck) this.deck.volume = (this.gain * step) / 20
      else this.stop()
    }, 50)
  }
  // Podcasts continue from where they were left, even after other songs.
  protected rememberPosition() {
    const { playingTrack: track, duration, elapsed } = this
    if (!track || duration <= 0 || !app.catalog.podcast(track)) return
    app.catalog.update(track, song => (song.position = elapsed > 15 && elapsed < duration - 30 ? elapsed : undefined))
  }
  stop(keepTail = false) {
    this.rememberPosition()
    this.playingTrack = null
    clearInterval(this.fade)
    this.fade = 0
    this.generation++
    this.lookup?.abort()
    this.lookup = null
    if (!keepTail) {
      this.outgoing?.stop()
      this.outgoing = null
    }
    this.deck?.stop()
    this.deck = null
    this.onAir = null
    this.station.url = ''
    this.hasPictures = false
    this.endVideo()
    this.spectrum.reset()
    this.setStatus('stopped')
    this.elapsed = this.duration = 0
    this.counted = this.stopAfter = this.restored = false
    this.advancing = null
    app.media.update(true)
    this.player.invalidate()
  }
  next(delta: number, { automatic = false } = {}) {
    if (!automatic) this.prepareTransport()
    if (automatic && this.stopAfter) {
      this.stop()
      return
    }
    const { prefs } = this
    if (automatic && prefs.manualAdvance && prefs.queue.loop !== 2) {
      const more = prefs.queue.advance(1, true)
      this.stop()
      if (more) this.playlist.reveal(prefs.queue.index)
      this.refresh()
      return
    }
    if (prefs.queue.advance(delta, automatic)) {
      this.playAt(prefs.queue.index, { keepOrder: true, advancing: { delta, automatic } })
    } else {
      this.stop()
    }
  }
  seek(time: number) {
    const { deck } = this
    if (this.duration <= 0 || !Number.isFinite(time) || deck?.isSeekable === false) return
    const value = Math.min(this.duration, Math.max(0, time))
    this.outgoing?.stop()
    this.outgoing = null
    if (deck) {
      deck.volume = this.gain
      deck.seek(value)
    }
    this.spectrum.reset()
    this.elapsed = value
    app.media.update(true)
    this.player.invalidate()
  }
  openVideo() {
    const pictures = this.deck?.pictures ?? null
    this.isWatching = pictures !== null
    this.showVideo(pictures)
  }
  closeVideo() {
    const isYouTube = this.deck?.source === 'youtube' && this.video.surface !== this.scope
    if (this.video.surface !== this.scope) this.isWatching = false
    this.forgetVisuals()
    if (!isYouTube) {
      this.hideVideo()
      return
    }
    // Taking the picture away would end the video, so it only goes out of sight.
    this.video.hide()
  }

  protected tickPlayback() {
    const { deck, prefs, spectrum } = this
    if (deck) {
      deck.tick()
      if (this.deck !== deck) return
      if (this.status === 'playing' || this.status === 'loading') this.elapsed = deck.elapsed
      const total = deck.duration || (deck.isLive ? 0 : (this.current?.duration ?? 0))
      if (total !== this.duration) {
        this.duration = total
        if (total > 0 && this.current?.duration === undefined) this.name(this.current?.title ?? '')
      }
      if (!this.hasPictures && deck.pictures) {
        this.hasPictures = true
        if (this.isWatching) this.showVideo(deck.pictures)
      }
      if (this.status === 'playing') this.crossfade()
    }
    app.media.update()
    app.lyrics.update()
    const measured = now()
    const step = Math.min(0.1, measured - this.measured)
    this.measured = measured
    if (prefs.visual === 2 && !app.visualsRunning) return
    if (this.status === 'playing') {
      spectrum.fall = barFalls[prefs.barFall]
      spectrum.peakFall = peakFalls[prefs.peakFall]
      spectrum.isDetailed = app.visualsRunning || prefs.thinBands
      spectrum.update(this.deck?.samples ?? null, this.outgoing?.samples ?? null, this.progress, step)
    }
  }
  private crossfade() {
    const { deck, outgoing, prefs, duration, elapsed } = this
    if (outgoing) {
      this.applyVolume()
      if (this.progress < 1) return
      outgoing.stop()
      this.outgoing = null
      this.applyVolume()
      return
    }
    const left = duration - elapsed
    if (this.fade || !prefs.crossfade || this.stopAfter || prefs.manualAdvance || deck!.source !== 'file') return
    if (duration <= prefs.fadeSeconds || left > prefs.fadeSeconds) return
    const queue = prefs.queue.copy()
    if (!queue.advance(1, true) || !queue.current || !files.has(queue.current.url)) return
    prefs.queue = queue
    this.playAt(queue.index, { keepOrder: true, crossfade: true })
  }
  endCrossfade() {
    this.outgoing?.stop()
    this.outgoing = null
    this.applyVolume()
  }

  removeQueue(indexes: Set<number>) {
    const { queue } = this.prefs
    const old = queue.index
    if (indexes.has(old)) this.stop()
    const kept = queue.tracks.map((_, i) => i).filter(i => !indexes.has(i))
    const { selected } = this.playlist
    const chosen = kept.flatMap((i, place) => (selected.has(i) ? [place] : []))
    const before = [...indexes].filter(i => i < old).length
    queue.tracks = kept.map(i => queue.tracks[i])
    queue.select(Math.min(Math.max(0, old - before), Math.max(0, queue.tracks.length - 1)))
    this.playlist.rebuild()
    this.playlist.selected = new Set(chosen)
    this.refresh()
  }
  reorder(from: number, to: number) {
    const { queue } = this.prefs
    const playing = queue.index
    queue.tracks.splice(to, 0, ...queue.tracks.splice(from, 1))
    const shift = from > playing && to <= playing ? 1 : from < playing && to >= playing ? -1 : 0
    queue.select(playing === from ? to : playing + shift)
    this.refresh()
  }
  bookmark(track: Track) {
    const { bookmarks } = this.prefs
    const i = bookmarks.findIndex(other => other.url === track.url)
    if (i >= 0) bookmarks[i] = { ...track }
    else bookmarks.push({ ...track })
    this.flash('Bookmark saved')
    this.refresh()
  }
  updateEQ(saveGains = false) {
    const { prefs, current } = this
    if (saveGains && prefs.autoEQ && current && isFile(current)) prefs.byTrack[current.url] = [...prefs.gains]
    this.deck?.configure(current ? app.catalog.levelling(current) : 0)
    this.outgoing?.configure(0)
    this.player.invalidate()
  }
  reportEQ(message: string) {
    const { deck } = this
    this.flash(deck && (!deck.samples || deck.source === 'youtube') ? 'Equalizer unavailable for this stream' : message)
  }
}
