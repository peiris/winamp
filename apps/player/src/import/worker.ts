import type { Source } from './builder'
import { convert, type OldSkin } from './convert'
import { Fault } from './picture'

interface Start {
  type: OldSkin
  name: string
  names: string[]
}
interface Answer {
  id: number
  bytes?: Uint8Array<ArrayBuffer>
  problem?: string
}
export type Report =
  | { kind: 'ready' }
  | { kind: 'read'; id: number; name: string; limit: number }
  | { kind: 'progress'; share: number }
  | { kind: 'done'; files: Map<string, Blob>; note: string | null }
  | { kind: 'failed'; problem: string | null; detail: string }

const send = (report: Report) => postMessage(report)
const waiting = new Map<number, { done: (bytes: Uint8Array<ArrayBuffer>) => void; fail: (error: Error) => void }>()
let count = 0

onmessage = async ({ data }: MessageEvent<Start | Answer>) => {
  if ('id' in data) {
    const { done, fail } = waiting.get(data.id)!
    waiting.delete(data.id)
    if (data.bytes) done(data.bytes)
    else fail(new Fault(data.problem))
    return
  }
  const source: Source = {
    names: data.names,
    read: (name, limit) =>
      new Promise((done, fail) => {
        const id = count++
        waiting.set(id, { done, fail })
        send({ kind: 'read', id, name, limit })
      }),
  }
  try {
    const { files, note } = await convert(source, data.type, data.name, share => send({ kind: 'progress', share }))
    send({ kind: 'done', files, note })
  } catch (error) {
    send({ kind: 'failed', problem: error instanceof Fault ? error.message : null, detail: String(error) })
  }
}
send({ kind: 'ready' })
