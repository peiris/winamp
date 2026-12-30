import { extension, fileId, fragment, songOf } from './model'

export interface Entry {
  path: string
  size: number
  modified: number
  handle?: FileSystemFileHandle
}
type Store = 'state' | 'files' | 'blobs' | 'skins' | 'pictures' | 'lyrics'
const stores: Store[] = ['state', 'files', 'blobs', 'skins', 'pictures', 'lyrics']

export interface Found {
  file: File
  path: string
  handle?: FileSystemFileHandle
}

const largestCopy = 600 << 20

function hash(text: string) {
  let a = 0xdeadbeef
  let b = 0x41c6ce57
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i)
    a = Math.imul(a ^ c, 2654435761)
    b = Math.imul(b ^ c, 1597334677)
  }
  a = Math.imul(a ^ (a >>> 16), 2246822507) ^ Math.imul(b ^ (b >>> 13), 3266489909)
  b = Math.imul(b ^ (b >>> 16), 2246822507) ^ Math.imul(a ^ (a >>> 13), 3266489909)
  return (b >>> 0).toString(36) + (a >>> 0).toString(36)
}

// Everything the player keeps. A browser may refuse storage inside a frame, and then
// the player works with what it holds in memory until the page closes.
class Files {
  readonly table = new Map<string, Entry>()
  readonly offline = new Set<string>()
  private database: Promise<IDBDatabase | null> | null = null
  private readonly held = new Map<string, Blob>()

  private open() {
    this.database ??= new Promise(resolve => {
      try {
        const request = indexedDB.open('winamp', 1)
        request.onupgradeneeded = () => {
          for (const name of stores) request.result.createObjectStore(name)
        }
        request.onsuccess = () => resolve(request.result)
        request.onerror = () => resolve(null)
      } catch {
        resolve(null)
      }
    })
    return this.database
  }
  private async run<T>(store: Store, mode: IDBTransactionMode, body: (store: IDBObjectStore) => IDBRequest) {
    const database = await this.open()
    if (!database) return undefined
    return new Promise<T | undefined>((resolve, reject) => {
      const work = database.transaction(store, mode)
      const request = body(work.objectStore(store))
      work.oncomplete = () => resolve(request.result as T)
      work.onerror = work.onabort = () => reject(work.error)
    })
  }
  get<T>(store: Store, key: string) {
    return this.run<T>(store, 'readonly', from => from.get(key)).catch(() => undefined)
  }
  async put(store: Store, key: string, value: unknown) {
    try {
      await this.run(store, 'readwrite', into => into.put(value, key))
      return true
    } catch {
      return false
    }
  }
  delete(store: Store, key: string) {
    return this.run(store, 'readwrite', from => from.delete(key)).catch(() => undefined)
  }
  async all<T>(store: Store) {
    const [keys, values] = await Promise.all([
      this.run<string[]>(store, 'readonly', from => from.getAllKeys()).catch(() => []),
      this.run<T[]>(store, 'readonly', from => from.getAll()).catch(() => []),
    ])
    return (keys ?? []).map((key, i) => [key, values![i]] as [string, T])
  }

  async load() {
    for (const [id, entry] of await this.all<Entry>('files')) this.table.set(id, entry)
    const copies = await this.run<string[]>('blobs', 'readonly', from => from.getAllKeys()).catch(() => [])
    for (const key of copies ?? []) if (key.startsWith('offline:')) this.offline.add(key.slice(8))
  }
  async add({ file, path, handle }: Found) {
    const id = hash(`${path}\n${file.size}\n${file.lastModified}`) + '.' + extension(file.name)
    if (!this.table.has(id)) {
      const entry: Entry = { path, size: file.size, modified: file.lastModified, ...(handle && { handle }) }
      this.table.set(id, entry)
      this.held.set(id, file)
      void this.put('files', id, entry)
      if (!handle && file.size <= largestCopy) void this.keep(id, file)
    }
    return 'file:' + id
  }
  private async keep(key: string, blob: Blob) {
    return this.put('blobs', key, blob)
  }
  // Must run inside a click the first time after a reload, because the browser asks for permission.
  async blob(url: string): Promise<Blob | null> {
    if (!url.startsWith('file:')) return (await this.get<Blob>('blobs', 'offline:' + url)) ?? null
    const id = fileId(url)
    const held = this.held.get(id)
    if (held) return held
    const handle = this.table.get(id)?.handle
    if (!handle) return (await this.get<Blob>('blobs', id)) ?? null
    try {
      const file = await handle.getFile()
      this.held.set(id, file)
      return file
    } catch {
      const asking = handle as FileSystemFileHandle & { requestPermission?(how: { mode: 'read' }): Promise<string> }
      if ((await asking.requestPermission?.({ mode: 'read' }).catch(() => '')) !== 'granted') return null
      const file = await handle.getFile().catch(() => null)
      if (file) this.held.set(id, file)
      return file
    }
  }
  // Reads without asking, for work that happens in the background.
  async quiet(url: string): Promise<Blob | null> {
    const id = fileId(url)
    const handle = this.table.get(id)?.handle
    if (this.held.has(id) || !handle || !url.startsWith('file:')) return this.blob(url)
    return handle.getFile().catch(() => null)
  }
  has(url: string) {
    return url.startsWith('file:') ? this.table.has(fileId(url)) : this.offline.has(url)
  }
  async saveOffline(url: string, blob: Blob) {
    if (!(await this.put('blobs', 'offline:' + url, blob))) return false
    this.offline.add(url)
    return true
  }
  forget(url: string) {
    if (url.startsWith('file:')) {
      const id = fileId(url)
      this.table.delete(id)
      this.held.delete(id)
      void this.delete('files', id)
      void this.delete('blobs', id)
    } else if (this.offline.delete(url)) {
      void this.delete('blobs', 'offline:' + url)
    }
  }
  path(url: string) {
    const entry = url.startsWith('file:') ? this.table.get(fileId(url)) : null
    if (!entry) return url
    const song = songOf(url)
    const part = fragment(url)
    return entry.path + (song !== undefined ? ` (song ${song + 1})` : part ? '#' + part : '')
  }
  name(url: string) {
    return this.path(url).split('#')[0].split('/').pop() ?? ''
  }
}
export const files = new Files()

export async function dropped(data: DataTransfer): Promise<Found[]> {
  interface Item extends DataTransferItem {
    getAsFileSystemHandle?(): Promise<FileSystemHandle | null>
  }
  const items = [...data.items].filter(item => item.kind === 'file') as Item[]
  // Every item must be read before the first pause, because the browser empties the list.
  const waiting = items.map(item => {
    const entry = item.webkitGetAsEntry()
    const file = item.getAsFile()
    return { entry, file, handle: item.getAsFileSystemHandle?.().catch(() => null) }
  })
  const found = await Promise.all(
    waiting.map(async ({ entry, file, handle }) => {
      const kept = await handle
      if (kept) return walkHandle(kept, '')
      if (entry && (entry.isDirectory || !file)) return walkEntry(entry)
      return file ? [{ file, path: file.name }] : []
    }),
  )
  return found.flat()
}

const mostFiles = 20_000
export async function walkHandle(handle: FileSystemHandle, folder: string, found: Found[] = []): Promise<Found[]> {
  if (handle.name.startsWith('.') || found.length >= mostFiles) return found
  if (handle.kind === 'file') {
    const own = handle as FileSystemFileHandle
    const file = await own.getFile().catch(() => null)
    if (file) found.push({ file, path: folder + handle.name, handle: own })
    return found
  }
  const inside: FileSystemHandle[] = []
  const own = handle as FileSystemDirectoryHandle & { values(): AsyncIterable<FileSystemHandle> }
  for await (const child of own.values()) inside.push(child)
  inside.sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true }))
  for (const child of inside) await walkHandle(child, folder + handle.name + '/', found)
  return found
}
async function walkEntry(entry: FileSystemEntry): Promise<Found[]> {
  if (entry.name.startsWith('.')) return []
  if (entry.isFile) {
    const file = await new Promise<File | null>(resolve =>
      (entry as FileSystemFileEntry).file(resolve, () => resolve(null)))
    return file ? [{ file, path: entry.fullPath.slice(1) }] : []
  }
  const reader = (entry as FileSystemDirectoryEntry).createReader()
  const inside: FileSystemEntry[] = []
  for (;;) {
    const batch = await new Promise<FileSystemEntry[]>(resolve => reader.readEntries(resolve, () => resolve([])))
    if (!batch.length) break
    inside.push(...batch)
  }
  inside.sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true }))
  const found: Found[] = []
  for (const child of inside) found.push(...(await walkEntry(child)))
  return found
}

export async function choose(types: string[], how: { folder?: boolean; many?: boolean } = {}): Promise<Found[]> {
  interface Pickers {
    showOpenFilePicker?(options: object): Promise<FileSystemFileHandle[]>
    showDirectoryPicker?(options?: object): Promise<FileSystemDirectoryHandle>
  }
  const pickers = window as unknown as Pickers
  // Other sites' frames may not use these pickers, and the plain input works everywhere.
  if (window.top === window) {
    try {
      if (how.folder && pickers.showDirectoryPicker) return await walkHandle(await pickers.showDirectoryPicker(), '')
      if (!how.folder && pickers.showOpenFilePicker) {
        const handles = await pickers.showOpenFilePicker({
          multiple: how.many ?? true,
          types: [{ description: 'Winamp', accept: { 'application/x-winamp': types.map(type => '.' + type) } }],
        })
        return (await Promise.all(handles.map(handle => walkHandle(handle, '')))).flat()
      }
    } catch (error) {
      if ((error as Error).name === 'AbortError') return []
    }
  }
  const input = document.createElement('input')
  input.type = 'file'
  input.multiple = how.many ?? true
  if (how.folder) input.webkitdirectory = true
  else input.accept = types.map(type => '.' + type).join(',')
  return new Promise(resolve => {
    input.oncancel = () => resolve([])
    input.onchange = () =>
      resolve([...(input.files ?? [])].map(file => ({ file, path: file.webkitRelativePath || file.name })))
    input.click()
  })
}

export function download(name: string, data: BlobPart, type: string) {
  const link = document.createElement('a')
  link.href = URL.createObjectURL(new Blob([data], { type }))
  link.download = name
  link.click()
  setTimeout(() => URL.revokeObjectURL(link.href), 60_000)
}
