import { tell } from './dialog'
import { files, walkHandle } from './files'
import { songsFrom } from './intake'
import { app } from './state'

export interface WatchedFolder {
  name: string
  handle: FileSystemDirectoryHandle
}
type Permission = { [name in 'queryPermission' | 'requestPermission']?: (how: { mode: 'read' }) => Promise<string> }
type Picker = { showDirectoryPicker?(options?: object): Promise<FileSystemDirectoryHandle> }

export const canWatch = () => window.top === window && 'showDirectoryPicker' in window

export async function watchFolder() {
  if (!canWatch()) {
    await tell('Watch Folders', 'This browser can’t watch folders. Chrome and Edge can, when the player is open in its own tab.')
    return
  }
  const handle = await (window as unknown as Picker).showDirectoryPicker!().catch(() => null)
  if (!handle) return
  const { folders } = app.catalog.store
  for (const folder of folders) if (await folder.handle.isSameEntry(handle)) return
  folders.push({ name: handle.name, handle })
  await rescan(true)
}

// A browser gives access to a folder again only after a click, unless the visitor chose to always allow it.
export async function rescan(isClick: boolean) {
  const { library } = app.prefs
  let count = 0
  for (const { handle } of app.catalog.store.folders) {
    const asking = handle as unknown as Permission
    const how = isClick ? 'requestPermission' : 'queryPermission'
    if ((await asking[how]?.({ mode: 'read' }).catch(() => '')) !== 'granted') continue
    const known = new Set([...files.table.values()].map(entry => `${entry.path} ${entry.size} ${entry.modified}`))
    const found = await walkHandle(handle, '').catch(() => [])
    const fresh = found.filter(({ file, path }) => !known.has(`${path} ${file.size} ${file.lastModified}`))
    const have = new Set(library.map(track => track.url))
    const songs = (await songsFrom(fresh)).filter(track => track.url.startsWith('file:') && !have.has(track.url))
    library.push(...songs)
    count += songs.length
  }
  if (count) {
    app.catalog.noteAdditions()
    void app.catalog.scan()
    app.refresh()
  }
  if (isClick || count) app.flash(count ? `Added ${count} new ${count === 1 ? 'song' : 'songs'}` : 'No new songs')
}
