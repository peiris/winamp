import { type LibraryView } from './library'
import { ask, open as dialogs } from './dialog'
import { files } from './files'
import { pt } from './geometry'
import { isFile, linkTrack, makeTrack } from './model'
import { scales } from './settings'
import { app } from './state'
import { VideoView } from './video'

export const helpPages: [string, string][] = [
  ['Playback', `On a Mac, use Option for Alt and Control for Ctrl.
Z / X / C / V / B    Previous, play, pause, stop, next
Shift+V    Fade out       Ctrl+V    Stop after this track
Left / Right    Seek 5 seconds      Up / Down    Volume
S    Shuffle       R    Repeat       M    Mute       T    Time
J    Find a track       Ctrl+J    Go to a time
L    Open files       Shift+L or Insert    Open a folder
Ctrl+L    Open a URL       Alt+3    Track information
Ctrl+Alt+B    Bookmark       Ctrl+H    Recently played
Ctrl+F    Search YouTube
Shift+Return in search    Add to the queue

Numeric keypad
4 / 5 / 6    Previous, play, next       8 / 2    Volume
1 / 3    Skip ten tracks       7 / 9    Seek five seconds
0    Open files       Ctrl+0    Open URL       Dot    Find track`],
  ['Windows', `Alt+W    Main player       Alt+M    Minimize
Alt+E    Playlist       Alt+L    Library       Alt+V    Video
Ctrl+W    Collapse or expand player or active playlist
Ctrl+D    Toggle double size
Alt+F    Main menu       Ctrl+P    Options
Alt+S    Color themes       Alt+G    Equalizer
Alt+K or Ctrl+K    Visualization settings
Ctrl+Shift+K    Show or hide the visualization window
Alt+Return    Fullscreen video or visuals, Escape to leave
F1    Keyboard help       Ctrl+F1    About

On Windows and Linux the browser keeps Ctrl+W, Ctrl+T, Ctrl+N
and Ctrl+Tab for itself.`],
  ['Playlist', `L    Add files       Shift+L or Insert    Add a folder
Ctrl+L or Ctrl+Pad 0    Add a URL
Ctrl+N    Clear       Ctrl+O    Open       Ctrl+S    Save
Alt+3    Track info       Ctrl+E    Change entry locations
Alt+I    Bookmark current track
Up / Down    Move selection       Shift    Extend selection
Home / End or Ctrl+Z / Ctrl+B    First or last row
Page Up / Down    Move by one fifth of the visible rows
Return    Play       Alt+Up / Down    Move selected rows
Ctrl+A    Select all       Ctrl+I    Invert selection
Delete    Remove       Ctrl+Delete    Keep only selection
Alt+Delete    Drop missing local files from the list
Ctrl+Shift+Delete    Clear all entries
Ctrl+Shift+1 / 2 / 3    Sort by title, filename or path
Ctrl+R    Reverse       Ctrl+Shift+R    Randomize
Ctrl+Alt+G    Save as a web page`],
  ['Equalizer', `Press Alt+G or click the EQ panel to focus it.
Click the player above the drawer to return to playback keys.

1 2 3 4 5 6 7 8 9 0    Raise bands 1 through 10
Q W E R T Y U I O P    Lower bands 1 through 10
Grave accent / Tab    Raise or lower the preamp
N    Switch the EQ on or off
A    Remember gain settings for each local file
S    Preset menu       Ctrl+Alt+S    Load a preset

The EQ works on your own files, and on streams that let
other sites read their sound.`],
]

const common: Record<string, string> = {
  F1: 'help', 'Ctrl+F1': 'about', 'Ctrl+F4': 'close', 'Ctrl+W': 'shade', 'Ctrl+D': 'doubleSize', 'Ctrl+T': 'time',
  'Alt+W': 'main', 'Alt+E': 'pl', 'Alt+G': 'equalizer', 'Alt+V': 'video', 'Alt+L': 'ml', 'Ctrl+Tab': 'cycle',
  'Ctrl+Shift+Tab': 'cycleBack', 'Alt+S': 'themes', 'Ctrl+P': 'preferences', 'Alt+F': 'system', 'Alt+K': 'visualSettings',
  'Ctrl+K': 'visualSettings', 'Ctrl+Shift+K': 'toggleScope', 'Ctrl+J': 'jumpTime', J: 'jump', 'Pad .': 'jump',
  'Ctrl+Alt+B': 'bookmarkCurrent', 'Alt+M': 'minimize', 'Ctrl+H': 'history', 'Alt+3': 'info', R: 'repeat', S: 'shuffle',
  Z: 'previous', X: 'play', C: 'pause', V: 'stop', 'Shift+V': 'fade', 'Ctrl+V': 'after', B: 'next', L: 'open',
  'Ctrl+L': 'url', 'Shift+L': 'folder', Left: 'back', Right: 'forward', Up: 'volumeUp', Down: 'volumeDown',
  'Pad 1': 'minusTen', 'Pad 3': 'plusTen', 'Pad 4': 'previous', 'Pad 5': 'play', 'Pad 6': 'next', 'Pad 7': 'back',
  'Pad 9': 'forward', 'Pad 8': 'volumeUp', 'Pad 2': 'volumeDown', 'Pad 0': 'open', 'Ctrl+Pad 0': 'url',
  Insert: 'folder', 'Ctrl+Z': 'first', 'Ctrl+B': 'last', 'Alt+I': 'menu:View', 'Alt+O': 'menu:Options',
  'Alt+P': 'menu:Play', 'Alt+H': 'menu:Help', 'Ctrl+O': 'load', 'Ctrl+S': 'save', 'Ctrl+F': 'search', 'Ctrl+0': 'url',
  'Shift+Z': 'back', 'Shift+B': 'forward', 'Alt+Return': 'fullscreen', M: 'mute', T: 'time', Space: 'space', Return: 'play',
}
const table: Record<string, string> = {
  'Ctrl+A': 'selectAll', Return: 'playSelection', Delete: 'delete', Up: 'rowUp', Down: 'rowDown', Home: 'start', End: 'end',
  'Page Up': 'pageUp', 'Page Down': 'pageDown', 'Shift+Up': 'extendUp', 'Shift+Down': 'extendDown',
}
const playlist: Record<string, string> = {
  'Ctrl+W': 'playlistShade', 'Ctrl+Z': 'start', 'Ctrl+B': 'end', 'Alt+I': 'bookmarkCurrent', L: 'addFiles',
  'Ctrl+L': 'addURL', 'Shift+L': 'addFolder', 'Ctrl+N': 'clear', 'Ctrl+O': 'load', 'Ctrl+S': 'save',
  'Ctrl+E': 'editLocation', 'Pad 0': 'addFiles', 'Ctrl+Pad 0': 'addURL', Insert: 'addFolder', 'Ctrl+I': 'invert',
  'Ctrl+Delete': 'crop', 'Ctrl+Shift+Delete': 'clear', 'Alt+Down': 'moveDown', 'Alt+Up': 'moveUp', 'Alt+Delete': 'missing',
  'Ctrl+Alt+G': 'saveWeb', 'Ctrl+Shift+1': 'sortTitle', 'Ctrl+Shift+2': 'sortFile', 'Ctrl+Shift+3': 'sortPath',
  'Ctrl+R': 'reverse', 'Ctrl+Shift+R': 'random', 'Alt+P': 'menu:Playlist',
}
const eq: Record<string, string> = {
  N: 'eq', A: 'autoEQ', S: 'presets', 'Ctrl+Alt+S': 'loadPreset', '`': 'gainUp0', Tab: 'gainDown0',
}
const special: Record<string, string> = {
  Space: 'Space', Enter: 'Return', NumpadEnter: 'Return', Backspace: 'Delete', PageUp: 'Page Up', PageDown: 'Page Down',
  ArrowLeft: 'Left', ArrowRight: 'Right', ArrowUp: 'Up', ArrowDown: 'Down', NumpadDecimal: 'Pad .', Backquote: '`',
}
const repeating = [
  'volumeUp', 'volumeDown', 'forward', 'back', 'rowUp', 'rowDown', 'moveDown', 'moveUp', 'pageUp', 'pageDown', 'extendUp',
  'extendDown',
]

// Winamp's Alt is Option on a Mac. Only exact modifier combinations match.
function chord({ code, key, ctrlKey, altKey, shiftKey }: KeyboardEvent) {
  let name = special[code]
  if (!name) {
    if (/^Numpad\d$/.test(code)) name = 'Pad ' + code.slice(6)
    // With Option held, a Mac reports the accented letter instead of the key.
    else if (altKey || shiftKey || ctrlKey) name = code.replace(/^(Key|Digit)/, '')
    else name = key.length === 1 ? key.toUpperCase() : key
  }
  return (ctrlKey ? 'Ctrl+' : '') + (altKey ? 'Alt+' : '') + (shiftKey ? 'Shift+' : '') + name
}

function command(chord: string, view: LibraryView | null, equalizer: boolean) {
  if (view) {
    const id = (view.isQueue && playlist[chord]) || table[chord]
    if (id) return id
  } else if (equalizer) {
    if (eq[chord]) return eq[chord]
    if (chord.length === 1) {
      const up = '1234567890'.indexOf(chord)
      const down = 'QWERTYUIOP'.indexOf(chord)
      if (up >= 0) return 'gainUp' + (up + 1)
      if (down >= 0) return 'gainDown' + (down + 1)
    }
  }
  return common[chord]
}

export function connectKeyboard() {
  document.addEventListener('keydown', event => {
    if (event.isComposing || event.defaultPrevented) return
    if (handle(event)) event.preventDefault()
  })
  document.addEventListener('paste', event => {
    if (event.target instanceof HTMLInputElement || dialogs.length || !event.clipboardData) return
    const found = [...event.clipboardData.files].map(file => ({ file, path: file.name }))
    const link = linkTrack(event.clipboardData.getData('text'))
    if (found.length) void app.receive(found, true)
    else if (link) void app.add([link], true)
    else return
    event.preventDefault()
  })
}

function handle(event: KeyboardEvent) {
  if (app.popup.key(event)) return true
  if (app.inspector.isOn && event.key === 'Escape') {
    app.inspector.toggle()
    return true
  }
  if (app.fullscreen) {
    if (event.key === 'Escape' || chord(event) === 'Alt+Return') app.leaveFullscreen()
    else if (event.key.toLowerCase() === 'n' && app.fullscreen === app.scope.stage) app.action('nextScene')
    else if (press(event)) app.fullscreen?.say()
    else return false
    return true
  }
  const dialog = dialogs.at(-1)
  if (dialog) return dialog.key(event) || (dialog.isModal && !(event.target instanceof HTMLInputElement) && !event.metaKey)
  if (event.target instanceof HTMLInputElement) {
    const view = [app.library, app.playlist].find(view => view.search.input === event.target)
    return view?.typed(event) ?? false
  }
  return press(event)
}

function press(event: KeyboardEvent) {
  const { player, prefs } = app
  const focused = app.keyWindow?.surface
  const view = focused === app.library ? app.library : focused === app.playlist ? app.playlist : null
  if (view === app.library && view.showingResults && event.key === 'Enter' && !event.altKey && !event.ctrlKey) {
    view.activateMusic(event.shiftKey)
    return true
  }
  const isPlain = !event.ctrlKey && !event.altKey && !event.metaKey
  if (focused === player && player.showingThemes && isPlain && player.themes.key(event.key)) {
    player.invalidate()
    return true
  }
  if (event.metaKey) {
    if (event.key.toLowerCase() !== 'a' || !view) return false
    app.action('selectAll', view)
    return true
  }
  const name = chord(event)
  if (view?.savedPlaylist && view.canReorder && view.selected.size === 1 && (name === 'Alt+Up' || name === 'Alt+Down')) {
    const [from] = view.selected
    const to = from + (name === 'Alt+Up' ? -1 : 1)
    if (view.savedPlaylist.tracks[to]) {
      view.reorderSaved(from, to)
      view.reveal(to)
    }
    return true
  }
  const equalizer = focused === player && player.eqFocused && !player.shaded &&
    (!!player.skinPlan || (prefs.showEQ && player.configTab === 0))
  const id = command(name, view, equalizer)
  if (!id) return false
  if (event.repeat && !id.startsWith('gain') && !repeating.includes(id)) return true
  perform(id, view)
  return true
}

function perform(id: string, view: LibraryView | null) {
  const { player, prefs, popup } = app
  if (id.startsWith('gain')) {
    const band = Number(id.replace(/\D/g, ''))
    prefs.gains[band] = Math.min(12, Math.max(-12, prefs.gains[band] + (id.startsWith('gainUp') ? 1 : -1)))
    const gain = prefs.gains[band]
    app.updateEQ(true)
    app.reportEQ(`${app.hint('band' + band) ?? 'EQ'}  ${gain < 0 ? '' : '+'}${gain.toFixed(1)} dB`)
    return
  }
  const { queue } = prefs
  switch (id) {
    case 'volumeDown':
    case 'volumeUp':
      app.changeVolume(prefs.volume + (id === 'volumeUp' ? 5 : -5))
      break
    case 'space':
      if (app.status === 'stopped') app.play()
      else app.pause()
      break
    case 'fade':
      app.fadeStop()
      break
    case 'first':
    case 'last':
      app.prepareTransport()
      app.playAt(id === 'first' ? 0 : queue.tracks.length - 1)
      break
    case 'minusTen':
    case 'plusTen':
      app.prepareTransport()
      app.playAt(Math.min(Math.max(0, queue.index + (id === 'minusTen' ? -10 : 10)), queue.tracks.length - 1))
      break
    case 'doubleSize':
      app.action(prefs.scale === scales.at(-1) ? 'scale0' : 'scale3')
      break
    case 'history':
      app.action('bookmarks')
      app.library.choose('Recently Played')
      break
    case 'main':
      if (app.main.visible) app.minimize()
      else app.reopen()
      break
    case 'cycle':
    case 'cycleBack': {
      const visible = app.windows.filter(window => window.visible)
      const at = visible.findIndex(window => window === app.keyWindow)
      const next = visible[(at + visible.length + (id === 'cycle' ? 1 : -1)) % visible.length]
      if (next) app.focus(next.surface)
      break
    }
    case 'preferences':
    case 'themes':
    case 'equalizer':
      if (!app.main.visible) app.reopen()
      app.focus(player)
      if (player.skinPlan) {
        if (id === 'equalizer') player.eqFocused = !player.eqFocused
        else {
          popup.open(id === 'themes' ? 'Skins' : 'Options', player, pt(player.w / 2, 24))
          popup.step(1)
        }
      } else {
        const tab = id === 'preferences' ? 1 : id === 'themes' ? 2 : 0
        const close = tab === 0 && player.configTab === 0 && prefs.showEQ && !player.shaded
        player.configTab = tab
        player.eqFocused = tab === 0 && !close
        player.shaded = false
        prefs.showEQ = !close
        app.resizeMain()
      }
      break
    case 'presets':
    case 'loadPreset':
      popup.open(id === 'presets' ? 'Presets' : 'Load Preset', player, pt(player.eqLeft + 7, 289))
      popup.step(1)
      break
    case 'system':
    case 'visualSettings':
      popup.open(id === 'system' ? 'System' : 'Visualization', app.keyWindow?.surface ?? player, pt(6, 21.5))
      popup.step(1)
      break
    case 'toggleScope':
      if (app.video.visible && app.video.surface instanceof VideoView) app.flash('Video window in use')
      else if (app.video.visible) app.hideVideo()
      else {
        if (prefs.visual === 2) prefs.visual = 0
        app.showVideo()
      }
      break
    case 'rowUp':
    case 'rowDown':
    case 'start':
    case 'end':
    case 'extendUp':
    case 'extendDown':
    case 'pageUp':
    case 'pageDown':
      view?.moveCursor(id)
      break
    case 'moveUp':
    case 'moveDown':
      moveSelected(id === 'moveUp' ? -1 : 1)
      break
    case 'playlistShade':
      app.playlist.toggleShade()
      break
    case 'editLocation':
      void editLocations()
      break
    case 'missing':
      void removeMissing()
      break
    default:
      if (!id.startsWith('menu:')) {
        app.action(id, view)
        return
      }
      {
        const surface = view ?? player
        const heading = surface === app.library && id === 'menu:View' ? 'menu:Library.View' : id
        if (surface.hits.some(([name]) => name === heading)) surface.showHeading(heading)
        else popup.open(id.slice(5), surface, pt(6, 21.5))
        popup.step(1)
      }
  }
}

// Move in queue order so contiguous and disjoint selections retain their order.
function moveSelected(delta: number) {
  const { playlist } = app
  const { queue } = app.prefs
  const selection = new Set(playlist.selected)
  if (!selection.size) return
  let current = queue.index
  const indexes = [...selection].sort((a, b) => (a - b) * -delta)
  for (const i of indexes) {
    const target = i + delta
    if (!queue.tracks[target] || selection.has(target)) continue
    ;[queue.tracks[i], queue.tracks[target]] = [queue.tracks[target], queue.tracks[i]]
    if (current === i) current = target
    else if (current === target) current = i
    if (playlist.anchor === i) playlist.anchor = target
    selection.delete(i)
    selection.add(target)
  }
  queue.select(current)
  const { anchor } = playlist
  playlist.reveal(delta > 0 ? Math.max(...selection) : Math.min(...selection))
  playlist.selected = selection
  playlist.anchor = anchor
  app.refresh()
}
async function removeMissing() {
  const { tracks } = app.prefs.queue
  const missing = new Set<number>()
  for (const [i, track] of tracks.entries()) {
    if (isFile(track) && !(files.has(track.url) && (await files.quiet(track.url)))) missing.add(i)
  }
  if (missing.size) app.removeQueue(missing)
  app.flash(`Removed ${missing.size} missing files`)
}
async function editLocations() {
  const { queue } = app.prefs
  for (const i of [...app.playlist.selected]) {
    const old = queue.tracks[i]
    if (!old) continue
    const before = files.path(old.url)
    const value = await ask('Edit Playlist Entry', 'Filename or URL', before)
    if (!value) break
    if (value === before) continue
    const id = [...files.table].find(([, entry]) => entry.path === value)?.[0]
    const url = id ? 'file:' + id : linkTrack(value)?.url
    if (!url) {
      app.flash('Invalid location')
      break
    }
    if (i === queue.index) app.stop()
    queue.tracks[i] = makeTrack(url, id ? value.split('/').pop() : undefined)
  }
  app.refresh()
}
