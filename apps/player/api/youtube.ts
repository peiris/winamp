import type { Track } from '../src/model'
import { answer, Failure, json } from './_net'

const origin = 'https://music.youtube.com'
const agent =
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15'
const filters: Record<string, string> = {
  Songs: 'EgWKAQIIAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D',
  Videos: 'EgWKAQIQAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D',
}
let visitor = ''
let version = '1.20261130.07.00'
let refreshed = 0

class Node {
  constructor(readonly value: unknown) {}
  at(...path: string[]) {
    return new Node(path.reduce((node: any, key) => (node && !Array.isArray(node) ? node[key] : undefined), this.value))
  }
  get exists() {
    return this.value !== undefined && this.value !== null
  }
  get text() {
    return typeof this.value === 'string' ? this.value : undefined
  }
  get items() {
    return Array.isArray(this.value) ? this.value.map(item => new Node(item)) : []
  }
  get runs() {
    return this.at('runs').items.map(run => run.at('text').text ?? '').join('')
  }
}

async function configure() {
  if (Date.now() - refreshed < 3_600_000) return
  const reply = await fetch(origin, { headers: { 'User-Agent': agent }, signal: AbortSignal.timeout(10_000) })
  const page = await reply.text()
  const setting = (name: string) => new RegExp(`"${name}"\\s*:\\s*"([^"\\n]+)"`).exec(page)?.[1]
  visitor = setting('VISITOR_DATA') ?? ''
  version = setting('INNERTUBE_CLIENT_VERSION') ?? setting('INNERTUBE_CONTEXT_CLIENT_VERSION') ?? version
  refreshed = Date.now()
}

async function call(endpoint: string, body: Record<string, string>) {
  await configure()
  const client: Record<string, string> = {
    clientName: 'WEB_REMIX', clientVersion: version, hl: 'en', gl: 'US', userAgent: agent, platform: 'DESKTOP',
  }
  const headers: Record<string, string> = {
    'User-Agent': agent, 'Content-Type': 'application/json', Origin: origin,
    'X-YouTube-Client-Name': '67', 'X-YouTube-Client-Version': version,
  }
  if (visitor) {
    client.visitorData = visitor
    headers['X-Goog-Visitor-Id'] = visitor
  }
  const reply = await fetch(`${origin}/youtubei/v1/${endpoint}?prettyPrint=false`, {
    method: 'POST', headers, body: JSON.stringify({ ...body, context: { client } }), signal: AbortSignal.timeout(16_000),
  })
  if (!reply.ok) throw new Failure('YouTube is unavailable. Try again later.')
  const result = new Node(await reply.json())
  visitor ||= result.at('responseContext', 'visitorData').text ?? ''
  return result
}

function track(row: Node): Track[] {
  const flex = row.at('flexColumns').items.map(column =>
    column.at('musicResponsiveListItemFlexColumnRenderer', 'text'))
  const columns = flex.map(column => column.runs)
  const title = columns[0] ?? row.at('title').runs
  const kind = [
    row.at('overlay', 'musicItemThumbnailOverlayRenderer', 'content', 'musicPlayButtonRenderer', 'playNavigationEndpoint'),
    row.at('onTap'),
    row.at('navigationEndpoint'),
    flex[0]?.at('runs').items[0]?.at('navigationEndpoint') ?? new Node(null),
  ].map(place => place.at(
    'watchEndpoint', 'watchEndpointMusicSupportedConfigs', 'watchEndpointMusicConfig', 'musicVideoType').text)
    .find(Boolean)
  const id = row.at('playlistItemData', 'videoId').text ?? row.at('onTap', 'watchEndpoint', 'videoId').text
    ?? row.at('navigationEndpoint', 'watchEndpoint', 'videoId').text
  if (!id || !/^[\w-]{11}$/.test(id) || !title) return []
  const fields = (columns[1] ?? row.at('subtitle').runs).split(' \u2022 ')
  if (['Song', 'Video', 'Episode'].includes(fields[0])) fields.shift()
  const artist = fields[0] ?? ''
  const song: Track = { url: `${origin}/watch?v=${id}`, title: artist ? `${artist} - ${title}` : title }
  if (kind) song.video = kind !== 'MUSIC_VIDEO_TYPE_ATV'
  const fixed = row.at('fixedColumns')
  if (!song.video && (fields.length > 2 || (fields.length === 2 && fixed.exists))) song.album = fields[1]
  const time = fixed.items[0]?.at('musicResponsiveListItemFixedColumnRenderer', 'text').runs ?? fields.at(-1) ?? ''
  if (/^\d{1,3}(:\d{2}){1,2}$/.test(time)) {
    song.duration = time.split(':').reduce((sum, part) => sum * 60 + Number(part), 0)
  }
  return [song]
}

// Menus and suggested actions also contain video IDs, so only the result shelves are read.
function tracks(node: Node): Track[] {
  for (const kind of ['musicResponsiveListItemRenderer', 'musicCardShelfRenderer']) {
    if (node.at(kind).exists) return track(node.at(kind))
  }
  for (const key of [
    'sectionListRenderer', 'musicPlaylistShelfRenderer', 'musicShelfRenderer', 'itemSectionRenderer', 'contents',
  ]) {
    if (node.at(key).exists) return tracks(node.at(key))
  }
  return node.items.flatMap(tracks)
}

function page(result: Node, main = new Node(null)) {
  const shelf = [
    ...main.at('sectionListRenderer', 'contents').items.flatMap(section =>
      [section.at('musicPlaylistShelfRenderer'), section.at('musicShelfRenderer')]),
    result.at('continuationContents', 'musicPlaylistShelfContinuation'),
    result.at('continuationContents', 'musicShelfContinuation'),
  ].find(shelf => shelf.exists)
  const rows = shelf?.at('contents').items ?? result.at('onResponseReceivedActions').items.flatMap(action =>
    action.at('appendContinuationItemsAction', 'continuationItems').items)
  const next = shelf?.at('continuations').items[0]?.at('nextContinuationData', 'continuation').text
    ?? rows.at(-1)?.at('continuationItemRenderer', 'continuationEndpoint', 'continuationCommand', 'token').text
  return { items: rows.flatMap(tracks), next: next ?? null }
}

async function search(query: string, filter: string) {
  const result = await call('search', { query, params: filters[filter] ?? filters.Songs })
  const content = result.at('contents', 'tabbedSearchResultsRenderer', 'tabs').items[0]?.at('tabRenderer', 'content')
  if (!content) throw new Failure('YouTube returned an unreadable search response.')
  const items = new Map(tracks(content).reverse().map(song => [song.url, song]))
  return { items: [...items.values()].reverse(), next: page(result, content).next }
}

async function playlist(list: string) {
  if (!/^[\w-]{2,128}$/.test(list)) throw new Failure('No playable items in this YouTube playlist.')
  const songs: Track[] = []
  const visited = new Set<string>()
  let body: Record<string, string> = { browseId: 'VL' + list }
  while (visited.size < 100) {
    const result = await call('browse', body)
    const found = page(result, result.at('contents', 'twoColumnBrowseResultsRenderer', 'secondaryContents'))
    songs.push(...found.items)
    if (!found.next || visited.has(found.next)) break
    visited.add(found.next)
    body = { continuation: found.next }
  }
  if (!songs.length) throw new Failure('No playable items in this YouTube playlist.')
  return songs
}

async function suggest(input: string) {
  const result = await call('music/get_search_suggestions', { input })
  const shelves = result.at('contents').items.flatMap(section =>
    section.at('searchSuggestionsSectionRenderer').exists
      ? section.at('searchSuggestionsSectionRenderer')
      : section.at('sectionListRenderer', 'contents').items.map(shelf => shelf.at('musicShelfRenderer')))
  return shelves.flatMap(shelf => shelf.at('contents').items)
    .filter(row => row.at('searchSuggestionRenderer').exists)
    .map(row => row.at('searchSuggestionRenderer', 'suggestion'))
    .map(text => text.at('simpleText').text ?? text.runs)
}

export const GET = (request: Request) =>
  answer(async () => {
    const query = new URL(request.url).searchParams
    const value = (name: string) => query.get(name)?.slice(0, 4000)
    const [input, text, more, list] = ['suggest', 'search', 'more', 'list'].map(value)
    if (input) return json(await suggest(input), 200, 3600)
    if (text) return json(await search(text, value('filter') ?? 'Songs'), 200, 600)
    if (more) return json(page(await call('search', { continuation: more })), 200, 600)
    if (list) return json(await playlist(list), 200, 600)
    return json({ error: 'Nothing was asked for.' }, 400)
  })
