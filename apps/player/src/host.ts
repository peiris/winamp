import { music } from './online'
import { app } from './state'
import { theme, themes } from './theme'

type View = 'player' | 'equalizer' | 'playlist' | 'youtube'
export interface Wish {
  theme?: string
  view?: View
  search?: string
}

const isFramed = window.parent !== window

// A visitor who scrolls past the player on another page must not turn its volume or get stuck on it.
export const isIdle = () => isFramed && !document.hasFocus()

async function show(view: View, search = '') {
  const { prefs, player, lib, list, library } = app
  const wanted = {
    config: view === 'equalizer', pl: view === 'playlist', ml: view === 'youtube' || (view === 'player' && app.isRoomy),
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

function tell(message: object) {
  window.parent.postMessage({ winamp: message }, location.origin)
}
export const tellTheme = () => {
  if (isFramed) tell({ theme: theme.key ? null : theme.name })
}

// Lets a page of the same site steer the player it shows.
export function connectHost() {
  if (!isFramed) return
  const mark = () => document.documentElement.classList.toggle('idle', isIdle())
  addEventListener('focus', mark)
  addEventListener('blur', mark)
  mark()
  addEventListener('message', ({ data, source, origin }: MessageEvent) => {
    if (source !== window.parent || origin !== location.origin || !data?.winamp) return
    const wish = data.winamp as Wish
    const next = themes.find(({ key, name }) => !key && name === wish.theme)
    if (next) void app.selectTheme(next)
    if (wish.view) void show(wish.view, wish.search)
  })
  tell({ ready: true, isNew: app.isNew })
  tellTheme()
}
