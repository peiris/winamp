import { SkinError } from './art'

const limit = 128 << 20
export const fileLimit = 16 << 20
const damaged = () => new SkinError('The skin file is damaged or incomplete')

interface Entry {
  method: number
  packed: number
  size: number
  offset: number
}

// Reads a zip in memory.
export class Archive {
  readonly names: string[] = []
  private entries = new Map<string, Entry>()
  private constructor(
    private readonly bytes: Uint8Array<ArrayBuffer>,
    private readonly view: DataView,
  ) {}

  static async open(file: Blob) {
    if (file.size > limit) throw new SkinError('The skin file is larger than 128 MB')
    const data = await file.arrayBuffer()
    const zip = new Archive(new Uint8Array(data), new DataView(data))
    const { view } = zip
    let end = data.byteLength - 22
    while (end >= 0 && end >= data.byteLength - 22 - 65535 && view.getUint32(end, true) !== 0x06054b50) end--
    if (end < 0 || view.getUint32(end, true) !== 0x06054b50) throw damaged()
    let at = view.getUint32(end + 16, true)
    const latin = new TextDecoder('latin1')
    for (let i = view.getUint16(end + 10, true); i > 0; i--) {
      if (at + 46 > data.byteLength || view.getUint32(at, true) !== 0x02014b50) throw damaged()
      const length = view.getUint16(at + 28, true)
      if (at + 46 + length > data.byteLength) throw damaged()
      const raw = zip.bytes.subarray(at + 46, at + 46 + length)
      let name: string
      try {
        name = new TextDecoder('utf-8', { fatal: true }).decode(raw)
      } catch {
        name = latin.decode(raw)
      }
      const path = name.replaceAll('\\', '/')
      zip.names.push(path)
      zip.entries.set(path, {
        method: view.getUint16(at + 10, true),
        packed: view.getUint32(at + 20, true),
        size: view.getUint32(at + 24, true),
        offset: view.getUint32(at + 42, true),
      })
      at += 46 + length + view.getUint16(at + 30, true) + view.getUint16(at + 32, true)
    }
    return zip
  }
  has(name: string) {
    return this.entries.has(name)
  }
  async read(name: string, most = fileLimit): Promise<Uint8Array<ArrayBuffer>> {
    const entry = this.entries.get(name)
    if (!entry) throw new SkinError(name + ' is missing from the skin')
    if (entry.size > most) throw new SkinError('The skin contains a file that is too large')
    if (entry.offset + 30 > this.bytes.length || this.view.getUint32(entry.offset, true) !== 0x04034b50) throw damaged()
    const start =
      entry.offset + 30 + this.view.getUint16(entry.offset + 26, true) + this.view.getUint16(entry.offset + 28, true)
    if (start + entry.packed > this.bytes.length) throw damaged()
    const packed = this.bytes.slice(start, start + entry.packed)
    if (entry.method === 0) return packed
    if (entry.method !== 8) throw new SkinError('The skin uses an unknown kind of compression')
    const result = new Uint8Array(entry.size)
    let at = 0
    const reader = new Blob([packed]).stream().pipeThrough(new DecompressionStream('deflate-raw')).getReader()
    try {
      for (;;) {
        const { done, value } = await reader.read()
        if (done) break
        if (at + value.length > entry.size) throw damaged()
        result.set(value, at)
        at += value.length
      }
    } catch {
      void reader.cancel().catch(() => {})
      throw damaged()
    }
    if (at !== entry.size) throw damaged()
    return result
  }
}
