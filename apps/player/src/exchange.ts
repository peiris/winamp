import { tell } from './dialog'
import { choose, download, files } from './files'
import { isFile, stem, trackTime, writePlaylist, type Track } from './model'
import { app } from './state'

// Winamp stores each slider as 0 (+12 dB) to 63 (-12 dB), ten bands first and the preamp last.
const header = [...new TextEncoder().encode('Winamp EQ library file v1.1'), 0x1a, ...new TextEncoder().encode('!--')]
const nameLength = 257

function readEqualizer(data: Uint8Array) {
  if (header.some((byte, i) => data[i] !== byte)) throw new Error('This isn’t a Winamp equalizer file.')
  const result: { name: string; gains: number[] }[] = []
  for (let at = header.length; at + nameLength + 11 <= data.length; at += nameLength + 11) {
    const bytes = data.subarray(at, at + nameLength + 11)
    const name = new TextDecoder('windows-1252').decode(bytes.subarray(0, Math.max(0, bytes.indexOf(0))))
    const gains = [...bytes.subarray(nameLength)].map(value => {
      const gain = 12 - (Math.min(63, value) * 24) / 63
      return Math.abs(gain) < 0.2 ? 0 : Math.round(gain * 10) / 10
    })
    result.push({ name, gains: [gains[10], ...gains.slice(0, 10)] })
  }
  if (!result.length) throw new Error('This equalizer file is empty.')
  return result
}
function writeEqualizer(name: string, gains: number[]) {
  const text = [...name].map(letter => (letter.charCodeAt(0) < 256 ? letter.charCodeAt(0) : 63)).slice(0, nameLength - 1)
  const values = [...gains.slice(1, 11), gains[0]].map(gain =>
    Math.max(0, Math.min(63, Math.round(((12 - gain) * 63) / 24 - 0.01))))
  return new Uint8Array([...header, ...text, ...new Array(nameLength - text.length).fill(0), ...values])
}

const same = (a: number[], b: number[]) => a.every((value, i) => value === b[i])

export function saveEqualizerFile() {
  const { gains } = app.prefs
  const name = Object.entries(app.presets).find(([, preset]) => same(preset, gains))?.[0] ?? 'Entry1'
  download(name + '.eqf', writeEqualizer(name, gains), 'application/octet-stream')
}
export async function loadEqualizerFile() {
  const { prefs } = app
  const found = await choose(['eqf', 'q1'])
  if (!found.length) return
  try {
    const taken = app.presets
    for (const { file } of found) {
      const entries = readEqualizer(new Uint8Array(await file.slice(0, 256_000).arrayBuffer()))
      entries.forEach(({ name: own, gains }, i) => {
        const isPlain = !own || own === 'Entry1'
        const base = isPlain ? stem(file.name) + (i > 0 ? ` ${i + 1}` : '') : own
        let name = base
        for (let copy = 2; taken[name] && !same(taken[name], gains); copy++) name = `${base} ${copy}`
        taken[name] = prefs.presets[name] = gains
      })
      prefs.gains = [...entries[0].gains]
    }
    prefs.eq = true
    app.updateEQ(true)
    app.reportEQ('Equalizer file loaded')
  } catch (error) {
    await tell('Load Equalizer File', (error as Error).message)
  }
}

export function savePlaylist() {
  const text = writePlaylist(app.prefs.queue.tracks, track => files.path(track.url))
  download('Playlist.m3u8', text, 'audio/x-mpegurl')
}

const safe = (text: string) =>
  text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;')

export function saveWebPage() {
  const { tracks } = app.prefs.queue
  if (!tracks.length) {
    app.flash('The playlist is empty')
    return
  }
  const lengths = tracks.map((track: Track) => app.catalog.duration(track))
  const total = trackTime(lengths.reduce<number>((sum, length) => sum + (length ?? 0), 0)) + (lengths.includes(null) ? '+' : '')
  const rows = tracks.map((track, i) => {
    const title = safe(track.title)
    const name = isFile(track) ? title : `<a href="${safe(track.url)}">${title}</a>`
    const length = lengths[i]
    return `<li><span>${name}</span><time>${length === null ? '' : trackTime(length)}</time></li>`
  })
  const page = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Winamp Playlist</title>
<style>
body { margin: 0; padding: 40px 20px; background: #14244a; color: #fff; font: 15px/1.5 Arial, sans-serif }
main { max-width: 640px; margin: auto }
h1 { margin: 0; font-size: 24px }
p { margin: 4px 0 24px; color: #b0d8ff }
ol { margin: 0; padding: 0; list-style: none; counter-reset: song }
li { display: flex; gap: 12px; padding: 7px 0; border-bottom: 1px solid #31508d; counter-increment: song }
li::before { content: counter(song) "."; min-width: 28px; text-align: right; color: #b0d8ff }
span { flex: 1; overflow-wrap: anywhere }
time { font-variant-numeric: tabular-nums; color: #b0d8ff }
a { color: inherit }
</style>
</head>
<body>
<main>
<h1>Winamp Playlist</h1>
<p>${tracks.length} ${tracks.length === 1 ? 'song' : 'songs'}, ${total}</p>
<ol>
${rows.join('\n')}
</ol>
</main>
</body>
</html>
`
  download('Playlist.html', page, 'text/html')
}
