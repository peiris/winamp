import start, { type Codecs } from './codecs.js'
import type { Details, Picture } from './index'

export class Problem extends Error {}

export interface Source {
  readonly details: Details
  readonly songs: number[]
  read(frames: number): { left: Float32Array<ArrayBuffer>; right: Float32Array<ArrayBuffer>; time: number } | null
  seek(seconds: number): void
  pictures(until: number): Promise<Picture[]>
}

const MOST_SONGS = 256
const MOST_PICTURES = 12
const DRAWING_TIME = 40

export const loadCodecs = (module: WebAssembly.Module) => start({
  instantiateWasm(imports, done) {
    WebAssembly.instantiate(module, imports).then(instance => done(instance, module))
  },
})

const utf8 = new TextDecoder('utf-8', { fatal: true })
const windows = new TextDecoder('windows-1252')
function decodeText(bytes: Uint8Array<ArrayBuffer>) {
  try {
    return utf8.decode(bytes)
  } catch {
    return windows.decode(bytes)
  }
}

function imageType(bytes: Uint8Array) {
  const start = String.fromCharCode(...bytes.subarray(0, 12))
  if (start.startsWith('\xff\xd8')) return 'image/jpeg'
  if (start.startsWith('\x89PNG')) return 'image/png'
  if (start.startsWith('GIF8')) return 'image/gif'
  if (start.startsWith('BM')) return 'image/bmp'
  return start.startsWith('RIFF') && start.endsWith('WEBP') ? 'image/webp' : null
}

export class MediaSource implements Source {
  readonly details: Details
  readonly songs: number[] = []
  #codecs: Codecs
  #results: number
  #rotation: number

  constructor(codecs: Codecs, file: Blob, kind: string, song: number) {
    this.#codecs = codecs
    this.#results = codecs._web_results() / 8
    codecs.FS.mkdir('/file')
    codecs.FS.mount(codecs.WORKERFS, { blobs: [{ name: `song.${kind}`, data: file }] }, '/file')
    const path = new TextEncoder().encode(`/file/song.${kind}\0`)
    const address = codecs._malloc(path.length)
    codecs.HEAPU8.set(path, address)
    if (codecs._web_open(address, song, true)) {
      const problem = this.#text(codecs._web_problem())
      // Anything else is a system error in FFmpeg's words.
      throw new Problem(problem.startsWith('This ') ? problem : 'This file is damaged and can’t be played.')
    }
    const [duration, sampleRate, channels, kbps, songs, hasVideo, rotation] = this.#take(7)
    this.#rotation = rotation
    const { format = '', ...tags } = this.#tags()
    this.details = {
      duration: duration > 0 ? duration : null, channels, sampleRate, kbps: kbps || null, format, tags,
      hasVideo: hasVideo > 0, cover: this.#cover(),
    }
    for (let i = 0; i < Math.min(songs, MOST_SONGS); i++) this.songs.push(codecs._web_song_length(i))
  }
  #take(count: number) {
    return this.#codecs.HEAPF64.slice(this.#results, this.#results + count)
  }
  #text(address: number) {
    const { HEAPU8 } = this.#codecs
    return decodeText(HEAPU8.slice(address, HEAPU8.indexOf(0, address)))
  }
  #tags() {
    const tags: Record<string, string> = {}
    for (let i = 0, key; (key = this.#codecs._web_tag(i, false)); i++) {
      const name = this.#text(key).toLowerCase().replace(/^(unsynced)?lyrics(-\w+)?$/, 'lyrics')
      const text = this.#text(this.#codecs._web_tag(i, true))
      const value = name === 'lyrics' ? text.replace(/\r\n?/g, '\n') : text.replace(/[\0-\x1f\x7f-\x9f]/g, ' ')
      if (value.trim()) tags[name] ??= value.trim()
    }
    return tags
  }
  #cover() {
    const address = this.#codecs._web_cover()
    if (!address) return null
    const bytes = this.#codecs.HEAPU8.slice(address, address + this.#take(1)[0])
    const type = imageType(bytes)
    return type && new Blob([bytes], { type })
  }

  read(frames: number) {
    const left = new Float32Array(frames)
    const right = new Float32Array(frames)
    let count = 0
    let time = 0
    while (count < frames) {
      const part = this.#codecs._web_read(frames - count)
      if (part <= 0) break
      const [at, start] = this.#take(2)
      if (!count) time = at
      for (const [channel, output] of [left, right].entries()) {
        const from = this.#codecs._web_sound(channel) / 4 + start
        output.set(this.#codecs.HEAPF32.subarray(from, from + part), count)
      }
      count += part
    }
    if (!count) return null
    return count < frames ? { left: left.slice(0, count), right: right.slice(0, count), time } : { left, right, time }
  }
  seek(seconds: number) {
    if (this.#codecs._web_seek(Math.max(0, seconds))) throw new Problem('This file can’t jump to another place.')
  }
  async pictures(until: number) {
    const pictures: Picture[] = []
    const end = performance.now() + DRAWING_TIME
    while (pictures.length < MOST_PICTURES && performance.now() < end && this.#codecs._web_picture(until) === 1) {
      const [time, width, height, shape] = this.#take(4)
      const address = this.#codecs._web_pixels()
      const pixels = new Uint8ClampedArray(this.#codecs.HEAPU8.buffer, address, width * height * 4)
      const image = await createImageBitmap(new ImageData(pixels, width, height), { premultiplyAlpha: 'none' })
      pictures.push({ time, image: this.#rotation || shape !== 1 ? this.#turn(image, shape) : image })
    }
    return pictures
  }
  #turn(image: ImageBitmap, shape: number) {
    const width = shape > 1 ? Math.round(image.width * shape) : image.width
    const height = shape < 1 ? Math.round(image.height / shape) : image.height
    const sideways = this.#rotation % 180 !== 0
    const canvas = new OffscreenCanvas(sideways ? height : width, sideways ? width : height)
    const context = canvas.getContext('2d', { alpha: false })!
    context.translate(canvas.width / 2, canvas.height / 2)
    context.rotate(this.#rotation * Math.PI / 180)
    context.drawImage(image, -width / 2, -height / 2, width, height)
    image.close()
    return canvas.transferToImageBitmap()
  }
}
