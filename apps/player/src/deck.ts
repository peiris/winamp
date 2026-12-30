import type { Decoder } from './codecs/index'
import { LiveSound } from './live'
import { SongSamples } from './songsamples'
import { windowLength, type Samples } from './spectrum'
import { app } from './state'

export const frequencies = [70, 180, 320, 600, 1000, 3000, 6000, 12000, 14000, 16000]

let shared: AudioContext | null = null
export function audio() {
  if (!shared) {
    shared = new AudioContext({ latencyHint: 'playback' })
    const wake = () => {
      if (shared!.state !== 'running') void shared!.resume()
    }
    for (const name of ['pointerdown', 'keydown'] as const) document.addEventListener(name, wake, true)
  }
  return shared
}

// One chain per song allows adjacent songs to overlap during a crossfade.
class Chain implements Samples {
  readonly input: GainNode
  readonly stereo = true
  private readonly bands: BiquadFilterNode[]
  private readonly pan: StereoPannerNode
  private readonly output: GainNode
  private readonly meters: AnalyserNode[]
  constructor(private readonly context: AudioContext) {
    this.input = new GainNode(context, { channelCount: 2, channelCountMode: 'explicit' })
    this.bands = frequencies.map(frequency =>
      new BiquadFilterNode(context, { type: 'peaking', frequency: Math.min(frequency, context.sampleRate * 0.48), Q: Math.SQRT2 }))
    this.pan = new StereoPannerNode(context)
    this.output = new GainNode(context)
    const last = this.bands.reduce<AudioNode>((from, band) => from.connect(band), this.input)
    last.connect(this.pan).connect(this.output).connect(context.destination)
    const sides = new ChannelSplitterNode(context, { numberOfOutputs: 2 })
    last.connect(sides)
    this.meters = [0, 1].map(side => {
      const meter = new AnalyserNode(context, { fftSize: windowLength * 2 })
      sides.connect(meter, side)
      return meter
    })
  }
  get rate() {
    return this.context.sampleRate
  }
  read(left: Float32Array<ArrayBuffer>, right: Float32Array<ArrayBuffer>) {
    this.meters[0].getFloatTimeDomainData(left)
    this.meters[1].getFloatTimeDomainData(right)
    return true
  }
  configure(level: number) {
    const { eq, gains, balance } = app.prefs
    this.input.gain.value = 10 ** (((eq ? gains[0] : 0) + level) / 20)
    this.bands.forEach((band, i) => (band.gain.value = eq ? gains[i + 1] : 0))
    this.pan.pan.value = balance
  }
  set volume(value: number) {
    this.output.gain.setTargetAtTime(value, this.context.currentTime, 0.012)
  }
  close() {
    this.input.disconnect()
    this.pan.disconnect()
    this.output.disconnect()
  }
}

export interface Range {
  start: number
  end: number | null
}

export abstract class Deck {
  readonly source: 'file' | 'stream' | 'youtube' = 'file'
  isLive = false
  isSeekable = true
  channels = 2
  kbps: number | null = null
  rate: number | null = null
  started: (() => void) | null = null
  finished: (() => void) | null = null
  failed: ((message: string) => void) | null = null
  titled: ((title: string) => void) | null = null
  abstract readonly duration: number
  abstract readonly elapsed: number
  abstract readonly samples: Samples | null
  // The element that shows the pictures of this song, if it has any.
  abstract readonly pictures: HTMLElement | null
  abstract volume: number
  abstract configure(level: number): void
  abstract play(): void
  abstract pause(): void
  abstract seek(time: number): void
  protected abstract close(): void
  tick() {}
  stop() {
    this.started = this.finished = this.failed = this.titled = null
    this.close()
  }
}

const isSafari = 'GestureEvent' in window
const clickToStart = isSafari ? 'Click Play in the video window' : 'Press Play to start the sound'

export class MediaDeck extends Deck {
  readonly source
  private element = document.createElement('video')
  private chain: Chain | null = null
  private live: LiveSound | null = null
  private search: AbortController | null = null
  private level = 0
  private gain = 1
  private wanted = false
  private hasEnded = false
  private isRetrying = false
  private origin: number | null = null

  constructor(
    private readonly address: string,
    kind: 'file' | 'stream',
    private readonly range: Range | null = null,
    private readonly known = 0,
  ) {
    super()
    this.source = kind
    if (isSafari && kind === 'stream') void this.look()
    else this.load(true)
  }
  // Without permission from the other site its sound may play, but not pass through the equalizer.
  private load(isShared: boolean) {
    const { element } = this
    if (isShared) element.crossOrigin = 'anonymous'
    else element.removeAttribute('crossorigin')
    element.playsInline = true
    element.preload = 'auto'
    element.src = this.address
    if (isShared) {
      this.chain = new Chain(audio())
      audio().createMediaElementSource(element).connect(this.chain.input)
      this.chain.volume = this.gain
      this.chain.configure(this.level)
    }
    element.onplaying = () => {
      // Safari sends this even when it has just refused to start.
      if (element.paused) return
      if (element.duration === Infinity) this.origin ??= element.currentTime
      this.started?.()
    }
    element.onended = () => this.end()
    element.onerror = () => {
      if (isShared && this.source === 'stream' && !this.isRetrying) {
        this.isRetrying = true
        const time = this.elapsed
        this.chain?.close()
        this.chain = null
        element.onplaying = element.onended = element.onerror = null
        this.element = document.createElement('video')
        this.load(false)
        this.volume = this.gain
        if (time > 0) this.seek(time)
        if (this.wanted) this.play()
        return
      }
      this.failed?.(
        element.error?.code === 2 || (this.source === 'stream' && !element.currentTime)
          ? 'The stream is unavailable.'
          : 'The browser cannot play this file.',
      )
    }
  }
  private async look() {
    const search = (this.search = new AbortController())
    const timer = setTimeout(() => search.abort(), 8000)
    const reply = await fetch(this.address, { signal: search.signal }).catch(() => null)
    clearTimeout(timer)
    if (this.search !== search) return
    if (reply?.ok && !reply.headers.get('content-length') && LiveSound.canRead(reply)) {
      this.listen(reply, search)
      return
    }
    search.abort()
    this.load(!!reply?.ok && !!reply.headers.get('content-length'))
    this.volume = this.gain
    if (this.wanted) this.play()
  }
  private listen(reply: Response, search: AbortController) {
    this.chain = new Chain(audio())
    this.chain.volume = this.gain
    this.chain.configure(this.level)
    this.isLive = true
    const live = (this.live = new LiveSound(audio(), this.chain.input, reply, search))
    live.started = () => {
      if (audio().state !== 'running') {
        this.pause()
        app.blocked()
        return
      }
      this.kbps = live.kbps
      this.rate = live.rate
      this.channels = live.channels
      this.started?.()
    }
    live.finished = wasHeard => {
      if (wasHeard) {
        this.end()
        return
      }
      live.close()
      this.live = null
      this.chain?.close()
      this.chain = null
      this.load(false)
      this.volume = this.gain
      if (this.wanted) this.play()
    }
    void live.run()
  }
  private end() {
    if (this.hasEnded) return
    this.hasEnded = true
    this.finished?.()
  }
  get canShare() {
    return this.chain !== null
  }
  get duration() {
    if (this.live) return 0
    const { duration } = this.element
    const whole = Number.isFinite(duration) ? duration : 0
    this.isLive = duration === Infinity
    if (this.isLive) return 0
    const { range } = this
    if (range) return Math.max(0, Math.min(range.end ?? (whole || Infinity), whole || Infinity) - range.start) || this.known
    return whole || this.known
  }
  get elapsed() {
    if (this.live) return this.live.elapsed
    return Math.max(0, this.element.currentTime - (this.range?.start ?? this.origin ?? 0))
  }
  get samples() {
    return this.chain
  }
  get pictures() {
    return this.element.videoWidth > 0 ? this.element : null
  }
  get volume() {
    return this.gain
  }
  set volume(value: number) {
    this.gain = value
    if (this.chain) this.chain.volume = value
    else this.element.volume = Math.min(1, Math.max(0, value))
  }
  configure(level: number) {
    this.level = level
    this.chain?.configure(this.level)
  }
  play() {
    this.wanted = true
    if (this.chain || isSafari) void audio().resume()
    if (this.live) return
    if (isSafari && this.source === 'stream' && !this.search && !this.element.src) void this.look()
    // Safari lets this element play later only if it is asked to during the click, even with nothing to play yet.
    this.element.play().catch((error: DOMException) => {
      if (error.name !== 'NotAllowedError' || !this.wanted) return
      this.pause()
      app.blocked()
    })
  }
  pause() {
    this.wanted = false
    this.element.pause()
    if (!this.search || this.element.src) return
    // A station goes on without its listener, so playing again joins it where it is by then.
    const { search } = this
    this.search = null
    search.abort()
    this.live?.close()
    this.live = null
    this.chain?.close()
    this.chain = null
  }
  seek(time: number) {
    this.hasEnded = false
    if (this.live) return
    const { element } = this
    const place = time + (this.range?.start ?? 0)
    if (element.readyState > 0) element.currentTime = place
    else element.addEventListener('loadedmetadata', () => (element.currentTime = place), { once: true })
  }
  tick() {
    const end = this.range?.end
    if (end && this.element.currentTime >= end) {
      this.element.pause()
      this.end()
    }
  }
  protected close() {
    const { element } = this
    const { search } = this
    this.search = null
    search?.abort()
    this.live?.close()
    element.onplaying = element.onended = element.onerror = null
    element.pause()
    element.removeAttribute('src')
    element.load()
    element.remove()
    if (this.address.startsWith('blob:')) URL.revokeObjectURL(this.address)
    this.chain?.close()
  }
}

interface Piece {
  buffer: AudioBuffer
  time: number
}

// Plays what a decoder produces, a few seconds ahead of the speakers.
export class DecodedDeck extends Deck {
  readonly source = 'file'
  readonly duration: number
  private readonly chain = new Chain(audio())
  private gain = 1
  private queue: { piece: Piece; at: number; node: AudioBufferSourceNode }[] = []
  private waiting: Piece[] = []
  private position = 0
  private next = 0
  private isPlaying = false
  private isDone = false
  private isReading = false
  private serial = 0
  private readTo: number
  private readonly screen: HTMLCanvasElement | null
  private frames: { time: number; image: ImageBitmap }[] = []
  private isDrawing = false

  constructor(private readonly decoder: Decoder, private readonly range: Range | null = null) {
    super()
    const { details } = decoder
    const whole = details.duration ?? 0
    this.duration = range ? Math.max(0, (range.end ?? whole) - range.start) : whole
    this.channels = details.channels
    this.kbps = details.kbps
    this.rate = details.sampleRate
    this.readTo = range?.start ?? 0
    this.screen = details.hasVideo ? document.createElement('canvas') : null
  }
  get samples() {
    return this.chain
  }
  get pictures() {
    return this.screen
  }
  get volume() {
    return this.gain
  }
  set volume(value: number) {
    this.gain = value
    this.chain.volume = value
  }
  configure(level: number) {
    this.chain.configure(level)
  }
  private get start() {
    return this.range?.start ?? 0
  }
  get elapsed() {
    if (this.isPlaying) {
      const { currentTime } = audio()
      const heard = this.queue.findLast(({ at }) => at <= currentTime)
      if (heard) this.position = Math.min(heard.piece.buffer.duration, currentTime - heard.at) + heard.piece.time - this.start
    }
    return Math.max(0, this.position)
  }
  play() {
    if (this.isPlaying) return
    void audio().resume()
    setTimeout(() => {
      if (!this.isPlaying || audio().state === 'running') return
      this.pause()
      app.blocked()
    }, 1000)
    this.isPlaying = true
    this.next = 0
    const pieces = this.waiting
    this.waiting = []
    for (const piece of pieces) this.schedule(piece)
    this.fill()
    this.started?.()
  }
  pause() {
    if (!this.isPlaying) return
    const { elapsed } = this
    this.isPlaying = false
    this.waiting = this.queue.map(({ piece }) => piece).filter(p => p.time + p.buffer.duration > elapsed + this.start)
    this.silence()
    this.position = elapsed
  }
  private silence() {
    for (const { node } of this.queue) {
      node.stop()
      node.disconnect()
    }
    this.queue = []
  }
  private schedule(piece: Piece) {
    const context = audio()
    const skip = Math.max(0, this.position + this.start - piece.time)
    if (skip >= piece.buffer.duration) return
    const at = Math.max(this.next, context.currentTime + 0.03)
    const node = new AudioBufferSourceNode(context, { buffer: piece.buffer })
    node.connect(this.chain.input)
    node.start(at, this.queue.length ? 0 : skip)
    const from = this.queue.length ? 0 : skip
    this.queue.push({ piece: from ? { ...piece, time: piece.time } : piece, at: at - from, node })
    this.next = at + piece.buffer.duration - from
  }
  private async fill() {
    if (this.isReading || this.isDone) return
    this.isReading = true
    const ticket = this.serial
    const { decoder, range } = this
    const rate = decoder.details.sampleRate
    try {
      while (this.isPlaying && !this.isDone && this.next - audio().currentTime < 3) {
        const sound = await decoder.read(Math.round(rate / 4))
        if (ticket !== this.serial) break
        const time = this.readTo
        if (!sound || !sound[0].length || (range?.end && time >= range.end)) {
          this.isDone = true
          break
        }
        const left = range?.end ? Math.ceil((range.end - time) * rate) : Infinity
        const count = Math.max(1, Math.min(sound[0].length, left))
        const buffer = new AudioBuffer({ length: count, numberOfChannels: 2, sampleRate: rate })
        sound.forEach((data, side) => buffer.copyToChannel(data.subarray(0, count), side))
        this.readTo = time + sound[0].length / rate
        const piece = { buffer, time }
        if (this.isPlaying) this.schedule(piece)
        else this.waiting.push(piece)
      }
    } catch (error) {
      if (ticket === this.serial) this.failed?.((error as Error).message)
      this.isDone = true
    } finally {
      this.isReading = false
      if (ticket !== this.serial) void this.fill()
    }
  }
  seek(time: number) {
    this.serial++
    this.silence()
    this.waiting = []
    this.isDone = false
    this.position = time
    this.next = 0
    this.readTo = time + this.start
    for (const { image } of this.frames) image.close()
    this.frames = []
    void this.decoder.seek(this.readTo).catch((error: Error) => this.failed?.(error.message))
    if (this.isPlaying) void this.fill()
  }
  tick() {
    if (!this.isPlaying) return
    const { currentTime } = audio()
    while (this.queue.length > 1 && this.queue[1].at + 0.5 < currentTime) this.queue.shift()
    void this.fill()
    if (this.isDone && currentTime >= this.next && this.next > 0) {
      this.isPlaying = false
      this.finished?.()
    }
    if (this.screen) void this.show()
  }
  private async show() {
    const { screen, decoder } = this
    const time = this.elapsed + this.start
    let due: ImageBitmap | null = null
    while (this.frames.length && this.frames[0].time <= time) {
      due?.close()
      due = this.frames.shift()!.image
    }
    if (due) {
      if (screen!.width !== due.width || screen!.height !== due.height) [screen!.width, screen!.height] = [due.width, due.height]
      screen!.getContext('2d')!.drawImage(due, 0, 0)
      due.close()
    }
    if (this.isDrawing || !decoder.pictures || !screen!.isConnected || this.frames.length > 8) return
    this.isDrawing = true
    const ticket = this.serial
    const fresh = await decoder.pictures(time + 0.3).catch(() => [])
    this.isDrawing = false
    if (ticket === this.serial) this.frames.push(...fresh)
    else for (const { image } of fresh) image.close()
  }
  protected close() {
    this.serial++
    this.isPlaying = false
    this.isDone = true
    this.silence()
    for (const { image } of this.frames) image.close()
    this.frames = []
    this.chain.close()
    this.decoder.close()
  }
}

// YouTube allows its videos to play only in its own visible player.
export class YouTubeDeck extends Deck {
  readonly source = 'youtube'
  readonly samples: Samples
  readonly pictures = document.createElement('iframe')
  duration = 0
  title = ''
  private gain = 1
  private time = 0
  private measured = 0
  private state = -1
  private wanted = true
  private hasStarted = false
  private isReady = false
  private readonly greeting: number
  private reminder = 0

  constructor(readonly video: string, start: number) {
    super()
    this.time = start
    this.samples = new SongSamples(video, () => this.elapsed)
    const query = new URLSearchParams({
      enablejsapi: '1', autoplay: '1', playsinline: '1', rel: '0', start: String(Math.floor(start)),
      origin: location.origin,
    })
    this.pictures.src = `https://www.youtube.com/embed/${video}?${query}`
    this.pictures.allow = 'autoplay; encrypted-media; picture-in-picture; fullscreen'
    this.pictures.referrerPolicy = 'strict-origin-when-cross-origin'
    this.pictures.title = 'YouTube'
    window.addEventListener('message', this.hear)
    // The player answers only after this greeting, and it isn't listening until it has loaded.
    this.greeting = window.setInterval(() => this.send({ event: 'listening', id: 1, channel: 'widget' }), 250)
  }
  private send(message: object) {
    this.pictures.contentWindow?.postMessage(JSON.stringify(message), 'https://www.youtube.com')
  }
  private command(func: string, ...args: unknown[]) {
    if (this.isReady) this.send({ event: 'command', func, args, id: 1, channel: 'widget' })
  }
  private readonly hear = ({ data, source, origin }: MessageEvent) => {
    if (source !== this.pictures.contentWindow || origin !== 'https://www.youtube.com' || typeof data !== 'string') return
    interface Info {
      currentTime?: number
      duration?: number
      playerState?: number
      videoData?: { title?: string; author?: string; isLive?: boolean }
    }
    let message: { event?: string; info?: Info | number }
    try {
      message = JSON.parse(data)
    } catch {
      return
    }
    clearInterval(this.greeting)
    if (!this.isReady) {
      this.isReady = true
      this.volume = this.gain
      if (!this.wanted) this.pause()
      // Safari starts sound inside another site's frame only after a click in that frame.
      this.reminder = window.setTimeout(() => {
        if (this.wanted && !this.hasStarted) app.flash(clickToStart, 10)
      }, 2500)
    }
    if (message.event === 'onError') {
      const blocked = [101, 150, 153].includes(Number(message.info))
      this.failed?.(blocked ? 'Its owner allows this video only on YouTube.' : 'This video is unavailable.')
      return
    }
    const { info } = message
    if (typeof info !== 'object' || info === null) return
    if (info.duration) this.duration = info.duration
    if (info.videoData?.isLive) [this.isLive, this.duration] = [true, 0]
    if (info.videoData?.title && !this.title) {
      const { title, author = '' } = info.videoData
      this.title = author.endsWith(' - Topic') ? author.slice(0, -8) + ' - ' + title : title
      this.titled?.(this.title)
    }
    if (info.currentTime !== undefined) {
      this.time = info.currentTime
      this.measured = performance.now()
    }
    if (info.playerState !== undefined && info.playerState !== this.state) this.change(info.playerState)
  }
  private change(state: number) {
    this.time = this.elapsed
    this.measured = performance.now()
    this.state = state
    if (state === 0) {
      if (this.hasStarted) this.finished?.()
    } else if (state === 1) {
      if (!this.hasStarted && app.message === clickToStart) app.messageUntil = 0
      this.hasStarted = true
      this.wanted = true
      this.started?.()
    } else if (state === 2 && this.hasStarted && this.wanted) {
      this.wanted = false
      app.pausedOutside()
    }
  }
  get elapsed() {
    const ahead = this.state === 1 ? (performance.now() - this.measured) / 1000 : 0
    return this.time + Math.min(ahead, 1.5)
  }
  get volume() {
    return this.gain
  }
  set volume(value: number) {
    this.gain = value
    this.command('setVolume', Math.round(value * 100))
    this.command(value > 0 ? 'unMute' : 'mute')
  }
  configure() {}
  play() {
    this.wanted = true
    this.command('playVideo')
  }
  pause() {
    this.wanted = false
    this.command('pauseVideo')
  }
  seek(time: number) {
    this.time = time
    this.measured = performance.now()
    this.command('seekTo', time, true)
  }
  protected close() {
    clearInterval(this.greeting)
    clearTimeout(this.reminder)
    window.removeEventListener('message', this.hear)
    this.pictures.remove()
  }
}
