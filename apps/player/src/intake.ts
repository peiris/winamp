import { files, type Found } from './files'
import {
  decodeText, extension, formats, linkTrack, lists, makeTrack, media, nameOf, parsePlaylist, readCue, stem, type Track,
} from './model'

const flat = (path: string) => path.replaceAll('\\', '/').replace(/^(\.\/)+/, '').toLowerCase()

// Turns chosen files and folders into songs. A list finds its songs among the files that came with it,
// or among those the player already has.
export async function songsFrom(found: Found[]): Promise<Track[]> {
  const urls = new Map<string, string>()
  const known: [string, string][] = []
  for (const item of found) {
    if (!media.includes(extension(item.file.name))) continue
    const url = await files.add(item)
    urls.set(item.path, url)
    known.push([flat(item.path), url])
  }
  for (const [id, { path }] of files.table) known.push([flat(path), 'file:' + id])

  const find = (line: string, folder: string) => {
    let wanted = line
    if (/^file:/i.test(line)) {
      try {
        wanted = decodeURIComponent(new URL(line).pathname)
      } catch {}
    }
    const path = flat(wanted)
    const near = flat(folder + wanted)
    const name = nameOf(path)
    return (known.find(([other]) => other === near) ?? known.find(([other]) => path.endsWith('/' + other) || other.endsWith('/' + path)) ??
      known.find(([other]) => nameOf(other) === name))?.[1] ?? null
  }

  const result: Track[] = []
  const covered = new Set<string>()
  const inLists = found.filter(({ file }) => lists.includes(extension(file.name)))
  const songs = new Map<Found, Track[]>()
  for (const item of inLists) {
    const { file, path } = item
    if (file.size > 32 << 20) continue
    const folder = path.slice(0, -nameOf(path).length)
    const content = decodeText(await file.arrayBuffer())
    const tracks = extension(file.name) === 'cue'
      ? readCue(content, name => find(name, folder))
      : parsePlaylist(content, file.name, '', line => linkTrack(line)?.url ?? find(line, folder))
    songs.set(item, tracks.filter(track => track.url))
    if (tracks.length && (extension(file.name) === 'cue' || found.length > 1)) {
      for (const track of tracks) covered.add(track.url.split('#')[0])
    }
  }
  for (const item of found) {
    const listed = songs.get(item)
    if (listed) {
      result.push(...listed)
      continue
    }
    const url = urls.get(item.path)
    if (!url || covered.has(url)) continue
    if (formats.games.includes(extension(item.file.name))) {
      const { listSongs } = await import('./codecs/index')
      const inside = await listSongs(item.file, item.file.name).catch(() => [])
      if (inside.length > 1) {
        inside.forEach(({ title, duration }, i) =>
          result.push({ ...makeTrack(`${url}#song=${i + 1}`, title), ...(duration && { duration }) }))
        continue
      }
    }
    result.push(makeTrack(url, stem(item.file.name)))
  }
  return result
}
