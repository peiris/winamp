import { Archive } from '../skin/archive'
import { SkinError } from '../skin/art'
import type { Source } from './builder'
import type { OldSkin } from './convert'
import { md5 } from './md5'
import { damaged, Fault } from './picture'
import type { Report } from './worker'

export type { OldSkin }

interface Converted {
  files: Map<string, Blob>
  note: string | null
}
type Progress = (share: number) => void

const directory = 'https://raw.githubusercontent.com/peiris/winamp-skins/main/skins/'
const largest = 128 << 20
const patience = 10_000
const broken = 'Couldn’t convert this skin'
class Unsupported extends Error {}

export async function convertSkin(file: Blob, type: OldSkin, name: string, progress: Progress): Promise<Converted> {
  const archive = await Archive.open(file)
  const source: Source = {
    names: archive.names,
    async read(name, limit) {
      const bytes = await archive.read(name, limit)
      if (bytes.length > limit) throw new SkinError(damaged)
      return bytes
    },
  }
  let latest = 0
  const report = (share: number) => {
    latest = Math.min(1, Math.max(latest, share))
    progress(latest)
  }
  try {
    return await inWorker(source, type, name, report)
  } catch (error) {
    if (!(error instanceof Unsupported)) throw error
  }
  const { convert } = await import('./convert')
  try {
    return await convert(source, type, name, report)
  } catch (error) {
    if (error instanceof SkinError) throw error
    throw new SkinError(error instanceof Fault ? error.message : broken, { cause: error })
  }
}

function inWorker(source: Source, type: OldSkin, name: string, progress: Progress) {
  return new Promise<Converted>((done, fail) => {
    if (typeof Worker === 'undefined' || typeof OffscreenCanvas === 'undefined') throw new Unsupported()
    const worker = new Worker(new URL('./worker.ts', import.meta.url), { type: 'module' })
    const stop = (error: Error) => {
      worker.terminate()
      fail(error)
    }
    let isReady = false
    worker.onerror = event => stop(isReady ? new SkinError(broken, { cause: event.message }) : new Unsupported())
    worker.onmessage = async ({ data }: MessageEvent<Report>) => {
      if (data.kind === 'ready') {
        isReady = true
        worker.postMessage({ type, name, names: source.names })
      } else if (data.kind === 'progress') {
        progress(data.share)
      } else if (data.kind === 'read') {
        const { id } = data
        try {
          const bytes = await source.read(data.name, data.limit)
          worker.postMessage({ id, bytes }, [bytes.buffer])
        } catch (error) {
          worker.postMessage({ id, problem: error instanceof SkinError ? error.message : damaged })
        }
      } else if (data.kind === 'done') {
        worker.terminate()
        done({ files: data.files, note: data.note })
      } else {
        stop(new SkinError(data.problem ?? broken, { cause: data.detail }))
      }
    }
  })
}

export async function redrawn(file: Blob, progress: Progress): Promise<Blob | null> {
  if (file.size > largest) return null
  const abort = new AbortController()
  let timer = 0
  const wait = () => {
    clearTimeout(timer)
    timer = window.setTimeout(() => abort.abort(), patience)
  }
  try {
    const name = md5(new Uint8Array(await file.arrayBuffer()))
    wait()
    const response = await fetch(`${directory}${name.slice(0, 2)}/${name}.msz`, { signal: abort.signal })
    if (response.status !== 200 || !response.body) return null
    const total = Number(response.headers.get('content-length'))
    const parts: Uint8Array<ArrayBuffer>[] = []
    let size = 0
    for (const reader = response.body.getReader(); ; ) {
      const { done, value } = await reader.read()
      if (done) break
      wait()
      parts.push(value)
      size += value.length
      if (size > largest) return null
      if (total > 0) progress(Math.min(1, size / total))
    }
    return new Blob(parts)
  } catch {
    return null
  } finally {
    clearTimeout(timer)
    abort.abort()
  }
}
