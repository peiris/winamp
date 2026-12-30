import { loadCodecs, MediaSource, Problem, type Source } from './media'
import { MidiSource } from './midi'

let source: Source | undefined
let broken = false

const answers = {
  async open(module: WebAssembly.Module, instruments: Blob | null, file: Blob, kind: string, song: number) {
    const codecs = await loadCodecs(module)
    source = instruments ? new MidiSource(codecs, instruments, file) : new MediaSource(codecs, file, kind, song)
    return { details: source.details, songs: source.songs }
  },
  read: (frames: number) => source!.read(Math.min(Math.max(1, Math.floor(frames)), 1 << 22)),
  seek: (seconds: number) => source!.seek(seconds),
  pictures: (until: number) => source!.pictures(until),
}
export type Answers = typeof answers
export type Opened = Awaited<ReturnType<Answers['open']>>

function transferable(result: unknown): Transferable[] {
  if (Array.isArray(result)) return result.map(({ image }) => image)
  if (result && typeof result === 'object' && 'left' in result && 'right' in result)
    return [result.left, result.right].map(channel => (channel as Float32Array<ArrayBuffer>).buffer)
  return []
}

let previous = Promise.resolve()
self.onmessage = ({ data: { id, name, args } }) => {
  previous = previous.then(async () => {
    try {
      if (broken) throw new Error()
      const result = await (answers[name as keyof Answers] as (...args: unknown[]) => unknown)(...args)
      self.postMessage({ id, result }, { transfer: transferable(result) })
    } catch (error) {
      if (!(error instanceof Problem)) broken = true
      self.postMessage({
        id, problem: error instanceof Problem ? error.message : 'The decoder stopped. This file may be damaged.',
      })
    }
  })
}
