import { makeTrack, type Track } from './model'

export type MusicFilter = 'Songs' | 'Videos'
export interface MusicPage {
  items: Track[]
  next: string | null
}

async function ask<T>(address: string, signal?: AbortSignal): Promise<T> {
  let reply: Response
  try {
    reply = await fetch(address, { signal })
  } catch (error) {
    if ((error as Error).name === 'AbortError') throw error
    throw new Error('There is no internet connection.')
  }
  const type = reply.headers.get('content-type') ?? ''
  if (!type.includes('json')) throw new Error('This part of the player needs its server.')
  const data = await reply.json()
  if (!reply.ok) throw new Error(data.error ?? 'The service is unavailable. Try again later.')
  return data
}
const api = (path: string, query: Record<string, string>) => `./api/${path}?${new URLSearchParams(query)}`

export const music = {
  suggestions: (input: string, signal?: AbortSignal) => ask<string[]>(api('youtube', { suggest: input }), signal),
  search: (query: string, filter: MusicFilter, signal?: AbortSignal) =>
    ask<MusicPage>(api('youtube', { search: query, filter }), signal),
  more: (token: string, signal?: AbortSignal) => ask<MusicPage>(api('youtube', { more: token }), signal),
  playlist: (list: string, signal?: AbortSignal) => ask<Track[]>(api('youtube', { list }), signal),
}

export async function radioStations(): Promise<Track[]> {
  interface Station {
    name: string
    url_resolved: string
  }
  for (const server of ['de1', 'de2', 'at1']) {
    try {
      const reply = await fetch(
        `https://${server}.api.radio-browser.info/json/stations/topclick/500?hidebroken=true`,
        { signal: AbortSignal.timeout(8000) },
      )
      const stations = (await reply.json()) as Station[]
      const found = stations.slice(0, 500).flatMap(station => {
        if (!station.url_resolved?.startsWith('https://')) return []
        return [makeTrack(station.url_resolved, station.name.trim().slice(0, 200) || undefined)]
      })
      if (found.length) return found
    } catch {}
  }
  return []
}

export interface Station {
  id: number
  name: string
  details: string
  isTV: boolean
}
export const shoutcast = {
  owns: (url: string) => url.startsWith('https://yp.shoutcast.com/'),
  address: (id: number) => `https://yp.shoutcast.com/sbin/tunein-station.pls?id=${id}`,
  stations: (text: string, signal?: AbortSignal) => ask<Station[]>(api('shoutcast', { search: text }), signal),
  // Browsers refuse the plain addresses that most stations have, so the sound comes through the server.
  stream: (url: string) => api('shoutcast', { play: new URL(url).searchParams.get('id') ?? '' }),
}

export async function itunes<T>(query: Record<string, string>): Promise<T[]> {
  const reply = await fetch('https://itunes.apple.com/search?' + new URLSearchParams(query))
  if (!reply.ok) throw new Error('The directory is unavailable. Try again later.')
  return ((await reply.json()) as { results: T[] }).results
}

export interface Podcast {
  feed: string
  title: string
  image: string | null
  episodes: Track[]
  dates: Record<string, number>
}

export async function readFeed(feed: string): Promise<Podcast> {
  let reply = await fetch(feed, { signal: AbortSignal.timeout(20_000) }).catch(() => null)
  if (!reply?.ok) reply = await fetch(api('feed', { url: feed })).catch(() => null)
  const problem = new Error('This address is not a podcast feed.')
  if (!reply?.ok) throw problem
  const page = new DOMParser().parseFromString(await reply.text(), 'application/xml')
  const channel = page.querySelector('channel')
  const child = (node: Element, name: string) => [...node.children].find(child => child.nodeName === name)
  const value = (node: Element, name: string) => child(node, name)?.textContent?.trim() ?? ''
  const title = channel ? value(channel, 'title').slice(0, 1000) : ''
  if (!channel || !title) throw problem
  const secure = (address: string) => address.replace(/^http:/, 'https:')
  const podcast: Podcast = {
    feed, title, image: null, episodes: [], dates: {},
  }
  const image = child(channel, 'itunes:image')?.getAttribute('href') ?? channel.querySelector('image > url')?.textContent
  if (image?.startsWith('http')) podcast.image = secure(image)
  for (const item of channel.querySelectorAll('item')) {
    if (podcast.episodes.length === 1000) break
    const sound = [...item.getElementsByTagName('enclosure')].find(node =>
      /^(audio|video)/.test(node.getAttribute('type') ?? 'audio/'))
    const url = sound?.getAttribute('url')
    if (!url || !/^https?:/.test(url)) continue
    const track = makeTrack(secure(url), value(item, 'title').slice(0, 1000) || 'Episode')
    const seconds = value(item, 'itunes:duration').split(':').reduce((sum, part) => sum * 60 + (Number(part) || 0), 0)
    if (seconds > 0 && seconds < 1e8) track.duration = seconds
    const day = Date.parse(value(item, 'pubDate'))
    if (day) podcast.dates[track.url] = day / 1000
    podcast.episodes.push(track)
  }
  return podcast
}
