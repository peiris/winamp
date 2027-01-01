import { Readable } from 'node:stream'
import { answer, Failure, json, open, read } from './_net'

interface Listing {
  ID: number
  Name?: string
  Format?: string
  Genre?: string
  CurrentTrack?: string
  Bitrate?: number
}
const line = (text?: string) => (text ?? '').replace(/[\0-\x1f\x7f-\x9f]+/g, ' ').slice(0, 200).trim()

async function stations(text: string) {
  const reply = await fetch('https://directory.shoutcast.com/' + (text ? 'Search/UpdateSearch' : 'Home/Top'), {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded', 'User-Agent': 'Winamp/1.0' },
    body: new URLSearchParams({ query: text }).toString(),
    signal: AbortSignal.timeout(15_000),
  })
  if (!reply.ok) throw new Failure('The SHOUTcast directory is unavailable. Try again later.')
  return ((await reply.json()) as Listing[]).slice(0, 500).map(station => {
    const isTV = station.Format === 'video/nsv'
    const rate = station.Bitrate && station.Bitrate > 0 ? `${station.Bitrate} kbps` : ''
    return {
      id: station.ID,
      name: line(station.Name) || `Station ${station.ID}`,
      details: [isTV ? 'TV' : '', rate, line(station.Genre), line(station.CurrentTrack)].filter(Boolean).join(', '),
      isTV,
    }
  })
}

const types = new Set([
  'audio/mpeg', 'audio/aac', 'audio/aacp', 'audio/ogg', 'audio/opus', 'audio/flac', 'audio/mp4', 'audio/webm',
  'application/ogg', 'video/nsv', 'video/ogg', 'video/mp4', 'video/webm',
])
const aliases: Record<string, string> = {
  'audio/mp3': 'audio/mpeg', 'audio/x-mpeg': 'audio/mpeg', 'audio/x-mp3': 'audio/mpeg', 'audio/x-aac': 'audio/aac',
  'audio/x-flac': 'audio/flac', 'audio/x-ogg': 'audio/ogg',
}

async function stream(id: string, signal: AbortSignal) {
  if (!/^\d{1,12}$/.test(id)) throw new Failure('This station is unavailable.')
  const list = await open(`https://yp.shoutcast.com/sbin/tunein-station.pls?id=${id}`, { secure: true, signal })
  const servers = [...(await read(list, 100_000)).toString().matchAll(/^File\d+=(.+)$/gim)].map(found => found[1].trim())
  for (const server of servers.slice(0, 3)) {
    try {
      const reply = await open(server, { signal })
      const sent = String(reply.headers['content-type'] ?? 'audio/mpeg').split(';')[0].trim().toLowerCase()
      const type = aliases[sent] ?? sent
      if (reply.statusCode !== 200 || !types.has(type)) {
        reply.destroy()
        continue
      }
      const headers: Record<string, string> = {
        'Content-Type': type, 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff',
        'Content-Security-Policy': "default-src 'none'; sandbox", 'Content-Disposition': 'attachment; filename="stream"',
      }
      return new Response(Readable.toWeb(reply) as ReadableStream, { headers })
    } catch (error) {
      if (signal.aborted) throw error
    }
  }
  throw new Failure('This station is unavailable.')
}

export const GET = (request: Request) =>
  answer(async () => {
    const query = new URL(request.url).searchParams
    const id = query.get('play')
    if (id !== null) return stream(id, request.signal)
    return json(await stations((query.get('search') ?? '').slice(0, 200)), 200, 60)
  })
