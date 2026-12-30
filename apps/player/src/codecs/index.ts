import codecsUrl from './codecs.wasm?url'
import instrumentsUrl from './instruments.bin?url'
import { extension, games, midi, playable } from './formats'
import type { Answers, Opened } from './worker'

export interface Details {
  duration: number | null
  channels: number
  sampleRate: number
  kbps: number | null
  format: string
  tags: Record<string, string>
  hasVideo: boolean
  cover: Blob | null
}
export interface Picture {
  time: number
  image: ImageBitmap
}
export interface Decoder {
  readonly details: Details
  /** Where the last read began, in seconds. Differs from the frame count when a file's own clock drifts. */
  readonly position: number
  read(frames: number): Promise<[Float32Array<ArrayBuffer>, Float32Array<ArrayBuffer>] | null>
  seek(seconds: number): Promise<void>
  /** Decodes for a short while, so ask often. The caller closes the images. */
  pictures?(until: number): Promise<Picture[]>
  close(): void
}

const OPENING_TIME = 60_000

export const handles = (name: string) => playable.has(extension(name))

function once<T>(load: () => Promise<T>) {
  let loading: Promise<T> | undefined
  return () => loading ??= load().catch(error => {
    loading = undefined
    throw error
  })
}
async function download(url: string) {
  const response = await fetch(url)
  if (!response.ok) throw new Error('The decoders for this kind of file couldn’t be downloaded.')
  return response
}
const loadCodecs = once(() => WebAssembly.compileStreaming(download(codecsUrl)))
const loadInstruments = once(async () => (await download(instrumentsUrl)).blob())

class Session {
  #worker = new Worker(new URL('./worker.ts', import.meta.url), { type: 'module' })
  #calls = new Map<number, { resolve(value: never): void; reject(error: Error): void }>()
  #last = 0
  #ended: Error | undefined

  constructor() {
    this.#worker.onmessage = ({ data: { id, result, problem } }) => {
      const call = this.#calls.get(id)
      this.#calls.delete(id)
      if (problem === undefined) call?.resolve(result as never)
      else call?.reject(new Error(problem))
    }
    this.#worker.onerror = event => {
      event.preventDefault()
      this.end(new Error('The decoder stopped. This file may be damaged.'))
    }
  }
  call<K extends keyof Answers>(name: K, ...args: Parameters<Answers[K]>): Promise<Awaited<ReturnType<Answers[K]>>> {
    if (this.#ended) return Promise.reject(this.#ended)
    return new Promise((resolve, reject) => {
      const id = ++this.#last
      this.#calls.set(id, { resolve, reject })
      this.#worker.postMessage({ id, name, args })
    })
  }
  end(reason: Error) {
    if (this.#ended) return
    this.#ended = reason
    this.#worker.terminate()
    for (const { reject } of this.#calls.values()) reject(reason)
    this.#calls.clear()
  }
}

async function open(file: Blob, name: string, song: number): Promise<{ session: Session; opened: Opened }> {
  const kind = extension(name)
  const [codecs, instruments] = await Promise.all([loadCodecs(), midi.includes(kind) ? loadInstruments() : null])
  const session = new Session()
  const timer = setTimeout(() => session.end(new Error('This file took too long to open.')), OPENING_TIME)
  try {
    return { session, opened: await session.call('open', codecs, instruments, file, kind, song) }
  } catch (error) {
    session.end(error as Error)
    throw error
  } finally {
    clearTimeout(timer)
  }
}

/** `song` counts from 0, in the order of `listSongs`. */
export async function openDecoder(file: Blob, name: string, song = 0): Promise<Decoder> {
  const { session, opened: { details } } = await open(file, name, song)
  let position = 0
  return {
    details,
    get position() {
      return position
    },
    async read(frames) {
      const block = await session.call('read', frames)
      if (block) position = block.time
      return block && [block.left, block.right]
    },
    seek: seconds => session.call('seek', seconds),
    ...details.hasVideo && { pictures: (until: number) => session.call('pictures', until) },
    close: () => session.end(new DOMException('The file was closed.', 'AbortError')),
  }
}

/** The songs of a game music file. Any other file is one song. */
export async function listSongs(file: Blob, name: string): Promise<{ title: string; duration: number | null }[]> {
  const title = name.replace(/\.[^.]*$/, '')
  if (!games.includes(extension(name))) return [{ title, duration: null }]
  const { session, opened: { songs } } = await open(file, name, 0)
  session.end(new DOMException('The file was closed.', 'AbortError'))
  return songs.map((duration, i) => ({ title: songs.length > 1 ? `${title} ${i + 1}` : title, duration }))
}
