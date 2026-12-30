import { rect } from './geometry'
import { music } from './online'
import songs from './songs.json'
import { app } from './state'
import { theme, themes } from './theme'

type View = 'player' | 'equalizer' | 'playlist' | 'youtube'
export interface Wish {
  theme?: string
  // The site has this skin, so the player can download it.
  isOnSite?: boolean
  // Skins to download now, because someone can see them.
  warm?: string[]
  // Skins to download after those.
  later?: string[]
  // Skins to get ready to show, because someone may pick them next.
  prepare?: string[]
  view?: View
  search?: string
  // Plays the song that whips the llama.
  greet?: boolean
}

const isFramed = window.parent !== window
// Reading frameElement gives null when another site shows the player.
const frame = window.frameElement as HTMLElement | null

// A page of the same site can lay the player over all of itself. This element marks where the windows start.
// Next.js keeps earlier pages hidden in the document, so only the one beside the frame counts.
export const home = frame?.parentElement?.querySelector<HTMLElement>('[data-player-home]') ?? null

export function pageNow() {
  const { clientWidth, clientHeight } = document.documentElement
  return rect(0, 0, clientWidth, clientHeight)
}
export function viewportNow() {
  if (!frame || !home) return pageNow()
  const [outer, box] = [frame.getBoundingClientRect(), home.getBoundingClientRect()]
  const [x, y] = [Math.round(box.x - outer.x), Math.round(box.y - outer.y)]
  return rect(x, y, Math.round(box.width), Math.round(box.height))
}
export function sightNow() {
  if (!frame || !home) return pageNow()
  const { x, y } = frame.getBoundingClientRect()
  const { clientWidth, clientHeight } = frame.ownerDocument.documentElement
  return pageNow().intersection(rect(-x, -y, clientWidth, clientHeight))
}

// The page under the player gets every click that is not on a window.
function openToPage() {
  if (!frame || !home) return
  const cut = () => {
    const boxes = [...document.body.children].filter(child => !child.classList.contains('shield')).map(child => {
      const { e, f } = new DOMMatrix((child as HTMLElement).style.transform)
      const { width, height } = child.getBoundingClientRect()
      return rect(e, f, width, height)
    })
    for (const stage of document.querySelectorAll('.filling')) {
      const { x, y, width, height } = stage.getBoundingClientRect()
      boxes.push(rect(x, y, width, height))
    }
    const shapes = boxes.filter(({ w, h }) => w && h).map(({ x, y, w, h }) => `M${x} ${y}h${w}v${h}h${-w}z`)
    const clip = `path("M0 0${shapes.join('')}")`
    if (frame.style.clipPath !== clip) frame.style.clipPath = clip
  }
  new MutationObserver(cut).observe(document.body, {
    subtree: true, childList: true, attributes: true, attributeFilter: ['style', 'class', 'hidden'],
  })
  cut()
}

// A visitor who scrolls past the player on another page must not turn its volume or get stuck on it.
export const isIdle = () => isFramed && !document.hasFocus()

async function show(view: View, search = '') {
  const { prefs, player, lib, list, library } = app
  const wanted = {
    config: view === 'equalizer',
    pl: view === 'playlist' || (view === 'player' && app.isSpacious),
    ml: view === 'youtube' || (view === 'player' && (app.isRoomy || app.isSpacious)),
  }
  if (player.shaded) app.action('shade')
  if (player.canOpenDrawer && prefs.showEQ !== wanted.config) app.action('config')
  if (wanted.config) player.configTab = 0
  if (list.visible !== wanted.pl) app.action('pl')
  if (lib.visible !== wanted.ml) app.action('ml')
  app.arrange()
  app.focus(player)
  if (wanted.ml && search && !library.showingResults) library.findMusic(search, false)
  if (wanted.pl && search && !prefs.queue.tracks.length) {
    const found = await music.search(search, 'Songs').catch(() => null)
    if (found && !prefs.queue.tracks.length) await app.add(found.items, false)
  }
}

function greet() {
  const index = app.prefs.queue.tracks.findIndex(({ url }) => url === songs[0].url)
  if (index < 0) return
  app.playAt(index)
  app.stopAfter = true
  const { deck } = app
  const waiting = new AbortController()
  // A browser can hold sound back until the visitor's first click or key press.
  const start = () => {
    waiting.abort()
    if (app.deck === deck && app.status === 'loading') deck?.play()
  }
  for (const page of [document, frame?.ownerDocument]) {
    for (const name of ['pointerup', 'keydown']) page?.addEventListener(name, start, { capture: true, signal: waiting.signal })
  }
}

function tell(message: object) {
  window.parent.postMessage({ winamp: message }, location.origin)
}
export const tellTheme = () => {
  if (isFramed) tell({ theme: theme.key ?? theme.name })
}

let wearing = 0
async function wear(name: string, isOnSite = false) {
  const ticket = ++wearing
  let next = themes.find(({ key, name: title }) => (key ?? title) === name)
  if (!next && isOnSite) {
    next = await app.skins.download(name).catch(() => undefined)
    if (ticket !== wearing) return
    if (!next) app.flash(`${name} could not be downloaded`, 5)
  }
  if (next) await app.selectTheme(next)
  if (ticket !== wearing) return
  tellTheme()
  if (isOnSite) void freshen()
}

async function freshen() {
  const { key } = theme
  if (!key || !app.skins.isOwn(theme)) return
  const next = await app.skins.update(key)
  if (next && theme.key === key) await app.selectTheme(next, true)
}

// Lets a page of the same site steer the player it shows.
export function connectHost() {
  if (!isFramed) return
  openToPage()
  const mark = () => document.documentElement.classList.toggle('idle', isIdle())
  addEventListener('focus', mark)
  addEventListener('blur', mark)
  mark()
  addEventListener('message', ({ data, source, origin }: MessageEvent) => {
    if (source !== window.parent || origin !== location.origin || !data?.winamp) return
    const wish = data.winamp as Wish
    if (wish.theme) void wear(wish.theme, wish.isOnSite)
    if (wish.warm) app.skins.warm(wish.warm, wish.later)
    if (wish.prepare) void app.skins.prepare(wish.prepare)
    if (wish.view) void show(wish.view, wish.search)
    if (wish.greet) greet()
  })
  tell({ ready: true, isNew: app.isNew })
  tellTheme()
  void freshen()
}
