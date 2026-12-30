interface Frame {
  data: Uint8Array<ArrayBuffer>
  codec: string
  rate: number
  channels: number
  length: number
  kbps: number
}

const mpegRates = [44100, 48000, 32000]
const aacRates = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350]
const kilobits = {
  one: [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
  two: [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
}

function frameAt(bytes: Uint8Array<ArrayBuffer>, at: number): Omit<Frame, 'data'> & { size: number } | null {
  const [first, second, third, fourth] = bytes.subarray(at, at + 4)
  if (first !== 0xff || (second & 0xe0) !== 0xe0) return null
  if ((second & 0xf6) === 0xf0) {
    const rate = aacRates[(third >> 2) & 15]
    const size = ((fourth & 3) << 11) | (bytes[at + 4] << 3) | (bytes[at + 5] >> 5)
    if (!rate || size < 8) return null
    // Low rates are how high-efficiency AAC announces itself without a description.
    const codec = rate <= 24000 ? 'mp4a.40.5' : 'mp4a.40.2'
    const channels = ((third & 1) << 2) | (fourth >> 6)
    return { codec, rate, channels: channels || 2, length: 1024 / rate, kbps: (size * 8 * rate) / 1024 / 1000, size }
  }
  const version = (second >> 3) & 3
  const layer = (second >> 1) & 3
  const base = mpegRates[(third >> 2) & 3]
  const kbps = kilobits[version === 3 ? 'one' : 'two'][third >> 4]
  if (version === 1 || layer !== 1 || !base || !kbps) return null
  const rate = version === 3 ? base : version === 2 ? base / 2 : base / 4
  const count = version === 3 ? 1152 : 576
  const size = Math.floor((count * 125 * kbps) / rate) + ((third >> 1) & 1)
  return { codec: 'mp3', rate, channels: fourth >> 6 === 3 ? 1 : 2, length: count / rate, kbps, size }
}

class Frames {
  private bytes = new Uint8Array()
  private isAligned = false

  add(part: Uint8Array): Frame[] {
    const bytes = new Uint8Array(this.bytes.length + part.length)
    bytes.set(this.bytes)
    bytes.set(part, this.bytes.length)
    const found: Frame[] = []
    let at = 0
    while (at + 7 <= bytes.length) {
      const frame = frameAt(bytes, at)
      if (!frame) {
        this.isAligned = false
        at++
        continue
      }
      const { size, ...rest } = frame
      const next = at + size
      if (next + 7 > bytes.length) break
      if (!this.isAligned && frameAt(bytes, next)?.codec !== rest.codec) {
        at++
        continue
      }
      this.isAligned = true
      found.push({ ...rest, data: bytes.slice(at, next) })
      at = next
    }
    this.bytes = bytes.slice(at)
    return found
  }
}

const ahead = 0.6

// Safari hands silence to Web Audio for endless streams, so their sound is decoded here.
export class LiveSound {
  kbps: number | null = null
  rate: number | null = null
  channels = 2
  started: (() => void) | null = null
  finished: ((wasHeard: boolean) => void) | null = null
  private readonly frames = new Frames()
  private readonly nodes = new Set<AudioBufferSourceNode>()
  private decoder: AudioDecoder | null = null
  private codec = ''
  private time = 0
  private next = 0
  private from: number | null = null
  private isClosed = false

  constructor(
    private readonly context: AudioContext,
    private readonly output: AudioNode,
    private readonly reply: Response,
    private readonly request: AbortController,
  ) {}
  static canRead(reply: Response) {
    const type = reply.headers.get('content-type') ?? ''
    return typeof AudioDecoder === 'function' && /^audio\/(mpeg|mp3|aacp?|x-aac)\b/i.test(type)
  }
  get elapsed() {
    return this.from === null ? 0 : Math.max(0, Math.min(this.context.currentTime, this.next) - this.from)
  }
  async run() {
    const reader = this.reply.body!.getReader()
    try {
      while (!this.isClosed) {
        const { value, done } = await reader.read()
        if (done) break
        for (const frame of this.frames.add(value)) this.decode(frame)
      }
    } catch {}
    this.end()
  }
  private decode(frame: Frame) {
    if (this.isClosed) return
    if (!this.decoder || this.codec !== frame.codec) {
      this.decoder?.close()
      this.codec = frame.codec
      this.decoder = new AudioDecoder({ output: data => this.schedule(data), error: () => this.end() })
      this.decoder.configure({ codec: frame.codec, sampleRate: frame.rate, numberOfChannels: frame.channels })
    }
    this.kbps = Math.round(this.kbps === null || frame.codec === 'mp3' ? frame.kbps : this.kbps * 0.98 + frame.kbps * 0.02)
    this.decoder.decode(new EncodedAudioChunk({ type: 'key', timestamp: this.time * 1e6, data: frame.data }))
    this.time += frame.length
  }
  private schedule(data: AudioData) {
    const { context } = this
    if (this.isClosed) {
      data.close()
      return
    }
    this.rate = data.sampleRate
    this.channels = data.numberOfChannels
    const buffer = new AudioBuffer({
      length: data.numberOfFrames, numberOfChannels: data.numberOfChannels, sampleRate: data.sampleRate,
    })
    for (let side = 0; side < data.numberOfChannels; side++) {
      data.copyTo(buffer.getChannelData(side), { planeIndex: side, format: 'f32-planar' })
    }
    data.close()
    if (this.next < context.currentTime) this.next = context.currentTime + ahead
    const node = new AudioBufferSourceNode(context, { buffer })
    node.connect(this.output)
    node.onended = () => this.nodes.delete(node)
    node.start(this.next)
    this.nodes.add(node)
    this.next += buffer.duration
    if (this.from !== null) return
    this.from = this.next - buffer.duration
    this.started?.()
  }
  private end() {
    if (this.isClosed) return
    const { finished } = this
    const left = Math.max(0, this.next - this.context.currentTime)
    const wasHeard = this.from !== null
    setTimeout(() => {
      if (!this.isClosed) finished?.(wasHeard)
    }, left * 1000)
  }
  close() {
    this.isClosed = true
    this.request.abort()
    if (this.decoder?.state !== 'closed') this.decoder?.close()
    for (const node of this.nodes) {
      node.onended = null
      node.stop()
      node.disconnect()
    }
    this.nodes.clear()
  }
}
