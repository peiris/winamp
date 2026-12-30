import { Catalog, columnWidth, type Column } from './catalog'
import { ask, confirm, open as dialogs, PlayerDialog, tell } from './dialog'
import { JumpDialog, SmartListDialog, SongDialog } from './dialogs'
import { frequencies } from './deck'
import { loadEqualizerFile, saveEqualizerFile, savePlaylist, saveWebPage } from './exchange'
import { choose, dropped, files } from './files'
import { pt, rect } from './geometry'
import { home, tellTheme } from './host'
import { SkinInspector } from './inspector'
import { connectKeyboard, helpPages } from './keyboard'
import { LibraryView } from './library'
import { Lyrics } from './lyrics'
import { MediaSessionKeys } from './mediasession'
import { menu } from './menus'
import { clockText, isFile, linkTrack, makeTrack, nameOf, Queue, trackTime, youtube, type Track } from './model'
import { Notifier } from './notifier'
import { painting } from './painting'
import { Playback } from './playback'
import { PlayerMenu } from './popup'
import { scales, type Settings } from './settings'
import { actions } from './skin/layout'
import { SkinScript } from './skin/script'
import { packages, Skins } from './skins'
import { setApp } from './state'
import type { Surface } from './surface'
import { installed, setTheme, theme, themes, type SkinTheme } from './theme'
import { doubleSize, normalSize, VideoView } from './video'
import { shaderProblem, type SkinVisualizer } from './visual/shader'
import { classics, sceneNames, VisualView } from './visual/view'
import { rescan, watchFolder } from './watched'

const standardPresets: Record<string, number[]> = {
  Flat: new Array(11).fill(0), Rock: [-3, 5, 3, -3, -5, -2, 3, 6, 7, 7, 7], Pop: [-2, -1, 3, 5, 6, 4, 0, -2, -2, -1, -1],
  Classical: [0, 0, 0, 0, 0, 0, 0, -4, -4, -4, -6], Dance: [-3, 6, 5, 2, 0, 0, -4, -5, -5, 0, 0],
  Live: [-2, -3, 0, 2, 3, 4, 4, 2, 2, 2, 2], Bass: [-4, 6, 6, 5, 2, 0, 0, 0, 0, 0, 0],
}
const hints: Record<string, string> = {
  open: 'Open files, right-click for URL', quit: 'Close Winamp', ml: 'Media Library', pl: 'Playlist Editor',
  video: 'Video / Visualization', config: 'Configuration drawer', time: 'Elapsed / remaining time', shade: 'Windowshade mode',
  playPause: 'Play or pause, hold to stop', mute: 'Toggle mute', seek: 'Seek', info: 'Click for lyrics, double-click for file info',
  repeat: 'Repeat: Off / Playlist / Track', shuffle: 'Shuffle playlist', eq: 'Equalizer for local files and compatible streams',
  cross: 'Crossfade local tracks', autoEQ: 'Remember EQ for this file', fadeUp: 'Increase fade time',
  fadeDown: 'Decrease fade time', system: 'Main menu', about: 'About Winamp', ticker: 'Scroll title',
  themeSwitch: 'Apply selected theme', themePrevious: 'Previous theme', themeNext: 'Next theme', Add: 'Add', Rem: 'Remove',
  Sel: 'Select', Misc: 'Miscellaneous', searchSubmit: 'Search YouTube', searchClear: 'Clear search',
  libraryMenu: 'Library menu', playSelection: 'Play selection', external: 'Open on YouTube', fullscreen: 'Fullscreen',
  normalVideo: 'Video size 1×', doubleVideo: 'Video size 2×', enqueue: 'Enqueue selection', bookmark: 'Bookmark selection',
  edit: 'Edit bookmark', reload: 'Reload stations', remove: 'Remove selection', 'music:Songs': 'Search songs',
  'music:Videos': 'Search videos',
}
const plainHints = ['play', 'stop', 'next', 'previous', 'pause', 'minimize', 'volume', 'balance', 'presets']
const compare = new Intl.Collator(undefined, { numeric: true, sensitivity: 'base' }).compare
const rest = (id: string) => id.slice(id.indexOf(':') + 1)

export class App extends Playback {
  readonly catalog = new Catalog()
  readonly lyrics = new Lyrics()
  readonly media = new MediaSessionKeys()
  readonly skins = new Skins()
  readonly popup = new PlayerMenu()
  readonly inspector = new SkinInspector()
  notifier!: Notifier
  readonly menu = menu
  script: SkinScript | null = null
  skinScene: number | null = null
  classics: SkinVisualizer[] = []
  playingTime = 0
  isNew = true
  private skinTrack: string | null = null
  private wanted = 0
  private ticked = 0
  private isReady = false

  constructor() {
    super()
    setApp(this)
  }
  async start() {
    await files.load()
    const saved = await files.get<Partial<Settings>>('state', 'settings')
    if (saved) {
      this.isNew = false
      Object.assign(this.prefs, saved)
      this.prefs.queue = Queue.from(saved.queue)
    }
    await this.catalog.load()
    await this.skins.load()
    if (VisualView.isAvailable) this.classics = await classics()
    const first = this.skins.find(this.prefs.skin)
    const ready = await this.skins.open(first).catch(() => null)
    if (ready) setTheme(ready)
    this.openWindows()
    this.notifier = new Notifier()
    this.player.themes.select(this.themeIndex)
    await this.adoptScript()
    this.adoptVisualizers()
    this.refresh()
    this.restorePlayback()
    this.focus(this.player)
    this.media.connect()
    connectKeyboard()
    this.connectPage()
    this.isReady = true
    requestAnimationFrame(this.frame)
    // A hidden page gets no frames, but the next song still has to start.
    setInterval(() => {
      if (document.hidden) this.tick()
    }, 250)
    setInterval(() => this.save(), 15_000)
    // A browser drops what a page starts to store while it closes, so a new layout is stored right away.
    let stored = this.layout
    setInterval(() => {
      if (stored === this.layout) return
      stored = this.layout
      this.saveSettings()
    }, 250)
    void rescan(false)
  }
  private connectPage() {
    addEventListener('pagehide', () => this.save())
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) this.save()
    })
    document.addEventListener('fullscreenchange', () => {
      if (!document.fullscreenElement && this.fullscreen && !this.fullscreen.element.classList.contains('filling')) {
        this.leaveFullscreen()
      }
    })
    const drop = (event: DragEvent) => {
      event.preventDefault()
      const { dataTransfer: data } = event
      if (!data) return
      const place = pt(event.clientX, event.clientY)
      const append = event.view === window && this.list.visible && this.list.frame.contains(place)
      const link = linkTrack(data.getData('text/uri-list').split('\n')[0] || data.getData('text/plain'))
      if (![...data.items].some(item => item.kind === 'file')) {
        if (link) void this.add([link], !append)
        return
      }
      void dropped(data).then(found => this.receive(found, !append))
    }
    for (const place of [document, home]) {
      place?.addEventListener('dragover', event => event.preventDefault())
      place?.addEventListener('drop', event => drop(event as DragEvent))
    }
    document.fonts.addEventListener('loadingdone', () => {
      for (const view of this.surfaces) view.invalidate()
    })
  }
  save() {
    if (!this.isReady) return
    this.saveSettings()
    void this.catalog.save()
  }
  private saveSettings() {
    const { prefs } = this
    prefs.resume = this.status !== 'stopped' && this.duration > 0 ? this.elapsed : null
    prefs.skin = theme.key ?? theme.name
    this.saveFrames()
    this.rememberPosition()
    void files.put('state', 'settings', { ...prefs, queue: { ...prefs.queue } })
  }

  private readonly frame = (now: number) => {
    requestAnimationFrame(this.frame)
    if (now - this.ticked >= 24) {
      this.ticked = now
      this.tick()
    }
    this.scope.run(now)
    if (this.video.surface instanceof VideoView && this.video.visible && !this.fullscreen) this.video.surface.place()
    for (const window of this.windows) if (window.visible) window.surface.draw()
    if (this.notifier.window.visible) this.notifier.card.draw()
    for (const dialog of dialogs) dialog.draw()
    for (const list of this.popup.lists) list.draw()
  }
  private last = performance.now()
  private tick() {
    const now = performance.now()
    const step = (now - this.last) / 1000
    this.last = now
    this.tickPlayback()
    if (this.status === 'playing') this.playingTime += Math.min(step, 0.5)
    const url = this.current?.url ?? null
    if (url && url !== this.skinTrack) {
      if (this.skinTrack) this.playSound('track')
      this.skinTrack = url
    }
    if (document.hidden) return
    const views = this.surfaces.filter(view => view.window.visible)
    this.script?.tick([...views, ...this.popup.lists])
    for (const view of views) view.refreshLive()
    this.refreshDisplays()
  }
  // Leave static hardware alone during analyzer and ticker updates.
  private refreshDisplays() {
    const { player, status, prefs } = this
    const moves = status === 'playing' || status === 'loading' || this.lyrics.showing || this.isShowingMessage ||
      (prefs.scrollTitle && player.tickerOverflows)
    if (moves !== this.wasMoving) player.invalidate()
    this.wasMoving = moves
    if (!moves) return
    if (this.main.visible && !player.skinPlan) {
      if (player.shaded) player.invalidate()
      else {
        player.invalidate(rect(14, 57, player.w - 71, 62))
        player.invalidate(rect(8, 130, player.w - 120, 18))
      }
    }
    if (this.video.visible && this.video.surface === this.scope && !this.scope.isRunning) this.scope.invalidate()
  }
  private wasMoving = false
  private get isShowingMessage() {
    return this.messageUntil > performance.now() / 1000
  }

  get activeTable() {
    const { owner } = this.popup
    if (owner instanceof LibraryView) return owner
    return this.keyWindow === this.list ? this.playlist : this.library
  }
  get visualizationNames() {
    const isSilent = this.status === 'playing' && !!this.deck && !this.deck.samples
    const note = isSilent ? ' (no samples)' : ''
    return ['Spectrum Analyzer' + note, 'Oscilloscope' + note, 'Off']
  }
  get presets(): Record<string, number[]> {
    return { ...standardPresets, ...this.prefs.presets }
  }
  hint(id: string) {
    if (id.startsWith('allBands:')) return `Set all bands to ${rest(id)} dB`
    const band = /^band(\d+)$/.exec(id)
    if (band) return Number(band[1]) ? frequencies[Number(band[1]) - 1] + ' Hz' : 'Preamp'
    if (id === 'visual') {
      const { prefs, skinVisual } = this
      const plain = this.visualizationNames[prefs.visual]
      return (skinVisual?.name ?? (prefs.milkdrop ? sceneNames[prefs.scene] : plain)) + ', click to change'
    }
    if (id === 'filter') return this.library.filter ? 'Clear filter' : 'Filter library'
    return hints[id] ?? (plainHints.includes(id) ? id[0].toUpperCase() + id.slice(1) : null)
  }
  location(track: Track) {
    return files.path(track.url)
  }
  get nowPlaying() {
    const { current } = this
    if (!current) return null
    return this.onAir ? `${this.onAir} (${current.title})` : current.title
  }
  get artistAndTitle(): [string, string] {
    const name = this.onAir ?? this.current?.title ?? ''
    const dash = name.indexOf(' - ')
    return dash < 0 ? ['', name] : [name.slice(0, dash), name.slice(dash + 3)]
  }
  get kbps() {
    const kbps = this.deck?.kbps ?? (this.deck && this.current ? this.catalog.song(this.current).kbps : null)
    return kbps ? String(kbps) : ''
  }
  get khz() {
    const rate = this.deck?.rate ?? (this.deck && this.current ? this.catalog.song(this.current).rate : null)
    return rate ? String(Math.floor(rate / 1000)) : ''
  }

  skinValue(name: string) {
    const { levels } = this.spectrum
    const average = (from: number, to: number) => {
      let sum = 0
      for (let i = from; i < to; i++) sum += levels[i]
      return sum / (to - from)
    }
    switch (name) {
      case 'volume':
        return this.prefs.volume / 100
      case 'seek':
        return this.player.seekFraction
      case 'balance':
        return (this.prefs.balance + 1) / 2
      case 'offcenter':
        return Math.abs(this.prefs.balance)
      case 'band':
        return painting.view?.bandValue ?? 0.5
      case 'bass':
        return Math.max(...levels.subarray(0, 5))
      case 'mid':
        return average(5, 13)
      case 'treble':
        return average(13, 20)
      case 'level':
        return Math.min(1, average(0, 20) * 1.6)
      default:
        return 0
    }
  }
  skinCondition(name: string, view: Surface): boolean {
    if (name.startsWith('!')) return !this.skinCondition(name.slice(1), view)
    const own = view.row?.condition(name)
    if (own !== undefined && own !== null) return own
    const { status, prefs } = this
    const mono = this.deck?.channels === 1
    switch (name) {
      case 'playing':
      case 'paused':
      case 'stopped':
      case 'loading':
        return status === name
      case 'stereo':
        return status !== 'stopped' && !mono
      case 'mono':
        return status !== 'stopped' && mono
      case 'shuffle':
        return prefs.queue.shuffle
      case 'repeat':
        return prefs.queue.loop > 0
      case 'repeatOne':
        return prefs.queue.loop === 2
      case 'muted':
        return prefs.muted
      case 'eq':
        return prefs.eq
      case 'autoEQ':
        return prefs.autoEQ
      case 'drawer':
        return prefs.showEQ
      case 'video':
        return this.video.visible
      case 'playlist':
        return this.list.visible
      case 'library':
        return this.lib.visible
      case 'remaining':
        return prefs.remaining
      case 'active':
        return view.isActive
      default:
        return false
    }
  }
  skinText(template: string) {
    if (!template.includes('{')) return template
    return template.replace(/\{([A-Za-z]+)\}/g, (whole, name: string) => {
      const row = painting.view?.row?.text(name)
      if (row !== undefined && row !== null) return row
      const { current, prefs, duration, elapsed } = this
      const sum = (tracks: Track[]) => trackTime(tracks.reduce((sum, track) => sum + (track.duration ?? 0), 0))
      switch (name) {
        case 'title':
          return this.artistAndTitle[1]
        case 'artist':
          return this.artistAndTitle[0]
        case 'song':
          return this.nowPlaying ?? ''
        case 'album':
        case 'year':
        case 'genre':
          return current ? (this.catalog.tags(current)[name] ?? '') : ''
        case 'elapsed':
          return clockText(elapsed)
        case 'remaining':
          return clockText(Math.max(0, duration - elapsed))
        case 'duration':
          return duration > 0 ? trackTime(duration) : ''
        case 'kbps':
          return this.kbps
        case 'khz':
          return this.khz
        case 'volume':
          return String(prefs.volume)
        case 'index':
          return current ? String(prefs.queue.index + 1) : '0'
        case 'count':
          return String(prefs.queue.tracks.length)
        case 'items':
          return String(this.library.rows.length)
        case 'selected':
          return sum(this.playlist.selectedTracks)
        case 'total':
          return sum(prefs.queue.tracks) + (prefs.queue.tracks.some(track => track.duration === undefined) ? '+' : '')
        case 'message':
          return this.isShowingMessage ? this.message : ''
        case 'status':
          return this.status[0].toUpperCase() + this.status.slice(1)
        default:
          return whole
      }
    })
  }
  skinAction(name: string, view: Surface) {
    const id = actions[name]
    if (!id || id === 'none') return
    if (id === 'close') {
      const closing: Record<string, string> = {
        player: 'quit', windowshade: 'quit', playlist: 'pl', library: 'ml', video: 'video', visualizer: 'video',
      }
      this.action(closing[view.skinWindow ?? ''] ?? '')
    } else if (id === 'drawer') {
      this.player.shaded = false
      this.prefs.showEQ = !this.prefs.showEQ
      this.relayout()
    } else if (id.startsWith('open:') || ['system', 'presets', 'skins'].includes(id)) {
      const area = view.hits.findLast(([name]) => name === view.lastPressed)?.[1]
      let title = ({ system: 'System', presets: 'Presets', skins: 'Skins' } as Record<string, string>)[id] ?? id.slice(5)
      if (view === this.library && ['File', 'View'].includes(title)) title = 'Library.' + title
      this.popup.open(title, view, pt(area?.x ?? 0, area?.maxY ?? 0))
    } else {
      this.action(id, view)
    }
  }

  // A sound can be named for one control, or for "click", "hover", "menu", "start" and "track".
  playSound(...names: string[]) {
    const { sounds } = theme.content
    const { prefs } = this
    if (!sounds.size || !prefs.skinSounds || prefs.muted) return
    const name = names.find(name => sounds.has(name))
    const sound = name && sounds.get(name)
    if (!sound) return
    sound.currentTime = 0
    sound.volume = prefs.volume / 100
    sound.play().catch(() => {})
  }
  get themeIndex() {
    return Math.max(0, themes.findIndex(one => one === theme || (theme.key !== undefined && one.key === theme.key)))
  }
  async selectTheme(next: SkinTheme, isRefresh = false) {
    const ticket = ++this.wanted
    let ready: SkinTheme
    try {
      ready = await this.skins.open(next)
    } catch (error) {
      this.flash('Skin: ' + (error as Error).message, 8)
      this.player.themes.select(this.themeIndex)
      return
    }
    if (ticket !== this.wanted) return
    if (this.playlist.expandedHeight !== null && ready !== theme) this.playlist.toggleShade()
    this.script?.dispose()
    this.script = null
    for (const art of ready.content.art.values()) art.restart()
    setTheme(ready)
    this.relayout()
    await this.adoptScript()
    this.adoptVisualizers()
    tellTheme()
    this.player.themes.select(this.themeIndex)
    this.refresh()
    for (const view of this.surfaces) view.invalidate()
    if (!isRefresh) this.playSound('start')
    this.save()
    void this.sharpen()
  }
  private async sharpen() {
    const { key } = theme
    if (!key || this.player.zoom * devicePixelRatio < 2.4) return
    const next = await this.skins.sharpen(key)
    if (next && theme.key === key) await this.selectTheme(next, true)
  }
  private async adoptScript() {
    if (!theme.content.script) return
    const wanted = theme
    try {
      const script = await SkinScript.load(wanted)
      if (theme === wanted) this.script = script
      else script?.dispose()
    } catch (error) {
      this.flash('Skin: ' + (error as Error).message, 8)
    }
  }
  private adoptVisualizers() {
    const { visualizers } = theme.content
    this.skinScene = visualizers.length ? 0 : null
    for (const visual of visualizers) {
      const problem = shaderProblem(visual)
      if (problem) this.flash('Skin: ' + problem, 8)
    }
    this.scope.invalidate()
  }
  get skinVisual(): SkinVisualizer | null {
    const own = this.skinScene === null ? null : theme.content.visualizers[this.skinScene]
    return own ?? this.classics.find(visual => visual.file === this.prefs.classic) ?? null
  }
  get wantsVisuals() {
    return this.prefs.milkdrop || this.skinVisual !== null
  }
  get visualsRunning() {
    return this.scope.isRunning
  }
  private announceVisual() {
    const { skinVisual } = this
    if (!skinVisual) return
    this.flash(skinVisual.name)
    this.fullscreen?.say(skinVisual.name)
    const problem = shaderProblem(skinVisual)
    if (problem) this.flash('Skin: ' + problem, 8)
    this.scope.invalidate()
  }
  private chooseVisual(index: number) {
    this.skinScene = index
    this.announceVisual()
  }
  private chooseClassic(index: number) {
    this.skinScene = null
    this.prefs.classic = this.classics[index].file
    this.announceVisual()
  }
  chooseScene(index: number, announce = true) {
    const scene = index % sceneNames.length
    this.prefs.scene = scene
    if (!announce) return
    this.flash(sceneNames[scene])
    this.fullscreen?.say(sceneNames[scene])
  }

  private choosePlain(mode: number) {
    this.skinScene = null
    this.prefs.classic = null
    this.prefs.milkdrop = false
    this.prefs.visual = mode
    if (mode === 2) this.spectrum.reset()
    this.scope.invalidate()
  }
  private chooseMilkdrop(scene: number) {
    this.skinScene = null
    this.prefs.classic = null
    this.prefs.milkdrop = true
    this.chooseScene(scene)
    this.scope.invalidate()
  }
  // The display in the player draws only the first two, so the rest need the visualizer's own window.
  private nextVisual() {
    const { prefs, classics, skinScene, skinVisual } = this
    const own = theme.content.visualizers.length
    const isOpen = this.video.visible && this.video.surface === this.scope && VisualView.isAvailable
    if (!isOpen) {
      prefs.visual = prefs.visual === 0 ? 1 : 0
      this.flash(this.visualizationNames[prefs.visual])
      return
    }
    let place = prefs.visual === 2 ? 0 : prefs.visual + 1
    if (skinVisual) {
      const classic = classics.indexOf(skinVisual)
      place = 3 + (classic < 0 ? skinScene! : own + classic)
    } else if (prefs.milkdrop) {
      place = 3 + own + classics.length + prefs.scene
    }
    place %= 2 + own + classics.length + sceneNames.length
    if (place < 2) {
      this.choosePlain(place)
      this.flash(this.visualizationNames[place])
    } else if (place < 2 + own) this.chooseVisual(place - 2)
    else if (place < 2 + own + classics.length) this.chooseClassic(place - 2 - own)
    else this.chooseMilkdrop(place - 2 - own - classics.length)
  }

  enter(text: string, enqueue = false) {
    const link = linkTrack(text)
    if (link) void this.add([link], !enqueue)
    else if (text.includes('://')) this.flash('Invalid media URL', 4)
    else {
      this.showLibrary()
      this.library.findMusic(text, enqueue)
    }
  }
  async editBookmark(track: Track) {
    const { bookmarks } = this.prefs
    const i = bookmarks.indexOf(track)
    if (i < 0) return
    const dialog = new PlayerDialog('Edit Bookmark', {
      inputs: [['Title', track.title], ['URL', files.path(track.url)]], primary: 'Save', secondary: 'Cancel',
    })
    if ((await dialog.run()) !== 'ok') return
    const [title, address] = dialog.text
    const url = address === files.path(track.url) ? track.url : linkTrack(address)?.url
    if (!url) this.flash('Invalid URL')
    else bookmarks[i] = makeTrack(url, title || undefined)
    this.refresh()
  }
  showInfo(tracks: Track[]) {
    if (tracks.length) void new SongDialog(tracks).run()
  }
  private async editSmartList(id: string | null) {
    const { smart } = this.catalog.store
    const old = smart.findIndex(list => list.id === id)
    const dialog = new SmartListDialog(smart[old] ?? null)
    if ((await dialog.run()) !== 'ok') return
    if (old >= 0) smart[old] = dialog.list
    else smart.push(dialog.list)
    this.library.choose('smart:' + dialog.list.id)
    this.refresh()
  }
  private async newPlaylist(id: string, chosen: Track[]) {
    const name = await ask('New Playlist', 'Name')
    if (!name) return
    const songs = id === 'saveToLibrary' ? this.prefs.queue.tracks : id === 'newPlaylist' ? [] : chosen
    const list = this.catalog.create(name, songs)
    if (id === 'newPlaylist') this.library.choose('playlist:' + list.id)
    else this.flash('Saved ' + name)
  }
  private async renameTarget() {
    const target = this.library.navTarget
    if (target.startsWith('smart:')) {
      await this.editSmartList(rest(target))
      return
    }
    const list = this.catalog.store.playlists.find(list => 'playlist:' + list.id === target)
    const name = list && (await ask('Rename Playlist', 'Name', list.name))
    if (name) list.name = name
    this.refresh()
  }
  private async deleteTarget() {
    const { library, catalog: { store } } = this
    const target = library.navTarget
    const name = library.nameOf(target)
    if (!(await confirm('Delete', `Delete “${name}” from the library? Your songs stay.`, 'Delete'))) return
    store.playlists = store.playlists.filter(list => 'playlist:' + list.id !== target)
    store.smart = store.smart.filter(list => 'smart:' + list.id !== target)
    store.podcasts = store.podcasts.filter(show => 'podcast:' + show.feed !== target)
    if (library.section === target) library.choose('Audio')
    this.refresh()
  }
  private async help() {
    for (const [i, [name, text]] of helpPages.entries()) {
      const more = i + 1 < helpPages.length
      const dialog = new PlayerDialog('Keys: ' + name, {
        text, primary: more ? 'Next' : 'Done', ...(more && { secondary: 'Close' }),
      })
      if ((await dialog.run()) !== 'ok') return
    }
  }
  private about() {
    return tell('About Winamp', `Winamp for Mac
Made by Kasun Peiris @khpeiris

A tribute to the original Winamp, created in 1997 by
Justin Frankel and Dmitry Boldyrev at Nullsoft.
Winamp belongs to Winamp Group. This independent player
is not affiliated with or endorsed by Winamp.

Winamp Modern++ skin by Eris Lund / WACUP
Radio directories by Radio Browser and SHOUTcast
Uses FFmpeg, libopenmpt and Game_Music_Emu`, [
      ['GitHub', 'https://github.com/peiris/winamp'], ['winamp.com', 'https://winamp.com/'],
    ])
  }
  private async jumpToTime() {
    const text = await ask('Jump to Time', 'mm:ss')
    if (!text) return
    const seconds = text.split(':').reduce((sum, part) => sum * 60 + (part.trim() ? Number(part) : NaN), 0)
    if (Number.isFinite(seconds)) this.seek(seconds)
    else this.flash('Invalid time')
  }
  private sortQueue(id: string) {
    // Sort indexes so repeated titles and duplicate URLs keep their identity.
    const { queue } = this.prefs
    const { tracks, index: old } = queue
    const { playlist } = this
    const order = tracks.map((_, i) => i)
    if (id === 'random') {
      for (let i = order.length - 1; i > 0; i--) {
        const j = Math.floor(Math.random() * (i + 1))
        ;[order[i], order[j]] = [order[j], order[i]]
      }
    } else if (id === 'reverse') {
      order.reverse()
    } else {
      const keys = tracks.map(track => {
        const path = files.path(track.url)
        return id === 'sortFile' ? nameOf(path) : id === 'sortPath' ? path : track.title
      })
      order.sort((a, b) => compare(keys[a], keys[b]))
    }
    const { selected } = playlist
    queue.tracks = order.map(i => tracks[i])
    const now = order.indexOf(old)
    if (now < 0) return
    queue.select(now)
    playlist.rebuild()
    playlist.reveal(now)
    if (!selected.size) return
    playlist.selected = new Set(order.flatMap((i, place) => (selected.has(i) ? [place] : [])))
    playlist.anchor = [...playlist.selected][0] ?? now
  }

  action(id: string, owner: Surface | null = null) {
    if (owner instanceof SmartListDialog) {
      owner.pick(id)
      return
    }
    const { prefs, catalog, library, playlist, player } = this
    const { queue } = prefs
    const table = owner instanceof LibraryView ? owner : this.activeTable
    const chosen = table.selectedTracks
    const all = () => new Set(playlist.rows.map((_, i) => i))
    switch (id) {
      case 'fullscreen':
        this.toggleFullscreen()
        break
      case 'manual':
        prefs.manualAdvance = !prefs.manualAdvance
        this.flash(prefs.manualAdvance ? 'Stop after every song' : 'Continuous playback')
        break
      case 'evenVolume':
        prefs.evenVolume = !prefs.evenVolume
        this.updateEQ()
        void catalog.measureAll()
        this.flash(prefs.evenVolume ? 'Even volume on' : 'Even volume off')
        break
      case 'notifications':
        prefs.notifications = !prefs.notifications
        if (prefs.notifications && 'Notification' in window && Notification.permission === 'default') {
          void Notification.requestPermission()
        }
        break
      case 'browsing':
        catalog.store.browsing = !catalog.store.browsing
        library.clearPanes()
        break
      case 'details':
        catalog.store.details = !catalog.store.details
        break
      case 'milkdrop':
        prefs.milkdrop = !prefs.milkdrop || this.skinVisual !== null
        this.skinScene = null
        prefs.classic = null
        if (prefs.milkdrop && !this.video.visible) this.showVideo()
        this.scope.invalidate()
        break
      case 'nextScene': {
        const own = theme.content.visualizers.length
        const classic = this.classics.findIndex(visual => visual.file === prefs.classic)
        if (this.skinScene !== null && own) this.chooseVisual((this.skinScene + 1) % own)
        else if (classic >= 0) this.chooseClassic((classic + 1) % this.classics.length)
        else this.chooseScene(prefs.scene + 1)
        break
      }
      case 'thinBands':
        prefs.thinBands = !prefs.thinBands
        break
      case 'peaks':
        prefs.hidePeaks = !prefs.hidePeaks
        break
      case 'loadEQF':
        void loadEqualizerFile()
        break
      case 'saveEQF':
        saveEqualizerFile()
        break
      case 'saveWeb':
        saveWebPage()
        break
      case 'newSmart':
        void this.editSmartList(null)
        break
      case 'newPodcast':
        this.showLibrary()
        library.choose('Podcasts')
        library.findPodcasts('')
        library.search.focus()
        break
      case 'updatePodcasts':
        catalog.refreshPodcasts()
        break
      case 'watchFolder':
        void watchFolder()
        break
      case 'rescan':
        void rescan(true)
        break
      case 'newPlaylist':
      case 'saveToLibrary':
      case 'listFromSelection':
        void this.newPlaylist(id, chosen)
        break
      case 'navPlay':
      case 'navEnqueue':
        library.choose(library.navTarget)
        void this.add(library.rows, id === 'navPlay')
        break
      case 'navRename':
        void this.renameTarget()
        break
      case 'navDelete':
        void this.deleteTarget()
        break
      case 'quit':
        this.stop()
        this.save()
        this.minimize()
        break
      case 'minimize':
        this.minimize()
        break
      case 'close':
        this.action(
          this.keyWindow === this.lib ? 'ml' : this.keyWindow === this.list ? 'pl' : this.keyWindow === this.video ? 'video' : 'quit')
        break
      case 'about':
        void this.about()
        break
      case 'guide':
        window.open('https://www.ux1.eiu.edu/~bbeakley/howto/winamp/winamp1.htm', '_blank', 'noopener')
        break
      case 'help':
        void this.help()
        break
      case 'previous':
        this.next(-1)
        break
      case 'next':
        this.next(1)
        break
      case 'play':
        this.play()
        break
      case 'pause':
        this.pause()
        break
      case 'playPause':
        this.playPause()
        break
      case 'stop':
        this.stop()
        break
      case 'after':
        this.stopAfter = !this.stopAfter
        this.flash(this.stopAfter ? 'Stop after current' : 'Continuous playback')
        break
      case 'forward':
        this.seek(this.elapsed + 5)
        break
      case 'back':
        this.seek(this.elapsed - 5)
        break
      case 'shuffle':
        queue.shuffle = !queue.shuffle
        queue.resetShuffle()
        this.flash('Shuffle ' + (queue.shuffle ? 'on' : 'off'))
        break
      case 'repeat':
        queue.loop = (queue.loop + 1) % 3
        this.flash(['Repeat off', 'Repeat playlist', 'Repeat track'][queue.loop])
        break
      case 'all':
        queue.loop = queue.loop === 1 ? 0 : 1
        break
      case 'one':
        queue.loop = queue.loop === 2 ? 0 : 2
        break
      case 'mute':
        prefs.muted = !prefs.muted
        this.applyVolume()
        this.flash(prefs.muted ? 'Mute on' : 'Mute off')
        break
      case 'time':
        prefs.remaining = !prefs.remaining
        break
      case 'open':
        void this.openFiles()
        break
      case 'folder':
        void this.openFiles({ folder: true })
        break
      case 'addFiles':
        void this.openFiles({ append: true })
        break
      case 'addFolder':
        void this.openFiles({ append: true, folder: true })
        break
      case 'load':
        void this.openFiles({ playlist: true })
        break
      case 'save':
        savePlaylist()
        break
      case 'url':
      case 'addURL':
        void ask(id === 'url' ? 'Play URL' : 'Enqueue', 'YouTube link, station URL or search').then(text => {
          if (text) this.enter(text, id === 'addURL')
        })
        break
      case 'searchQueue':
        void ask('Search YouTube', 'Song, artist or YouTube link').then(text => {
          if (text) this.enter(text, true)
        })
        break
      case 'search':
      case 'bookmarks':
        this.showLibrary()
        library.choose(id === 'search' ? 'YouTube' : 'Bookmarks')
        break
      case 'bookmarkCurrent':
        if (this.current) this.bookmark(this.current)
        break
      case 'ticker':
        prefs.scrollTitle = !prefs.scrollTitle
        break
      case 'ml':
        this.toggleLibrary()
        break
      case 'pl':
        this.togglePlaylist()
        break
      case 'shade':
        player.shaded = !player.shaded
        this.relayout()
        break
      case 'config':
        if (!player.canOpenDrawer) {
          const key = player.hits.findLast(([name]) => name === 'config')?.[1]
          this.popup.open('System', player, pt(key?.midX ?? player.w / 2, key?.maxY ?? 24))
          break
        }
        prefs.showEQ = player.shaded || !prefs.showEQ
        player.shaded = false
        if (player.showingThemes) player.themes.select(this.themeIndex)
        player.eqFocused = prefs.showEQ && player.configTab === 0
        this.relayout()
        break
      case 'arrange':
        this.arrange()
        break
      case 'video':
        if (this.video.visible) this.closeVideo()
        else this.openVideo()
        break
      case 'normalVideo':
      case 'doubleVideo':
        this.video.resizeToFit(id === 'normalVideo' ? normalSize : doubleSize)
        this.video.keepOnScreen()
        break
      case 'external':
        if (this.current && youtube(this.current.url)) {
          this.pauseForLink()
          window.open(this.current.url, '_blank', 'noopener')
        }
        break
      case 'visual':
        this.nextVisual()
        break
      case 'eq':
        prefs.eq = !prefs.eq
        this.updateEQ()
        this.reportEQ(prefs.eq ? 'Equalizer on' : 'Equalizer off')
        break
      case 'autoEQ': {
        prefs.autoEQ = !prefs.autoEQ
        const { current } = this
        if (prefs.autoEQ && current && isFile(current)) {
          const saved = prefs.byTrack[current.url]
          if (saved) [prefs.gains, prefs.eq] = [[...saved], true]
          else prefs.byTrack[current.url] = [...prefs.gains]
        }
        this.updateEQ()
        break
      }
      case 'cross':
        prefs.crossfade = !prefs.crossfade
        if (!prefs.crossfade) this.endCrossfade()
        else if (this.deck && this.deck.source !== 'file') this.flash('Local files only')
        break
      case 'fadeUp':
      case 'fadeDown':
        if (prefs.crossfade) prefs.fadeSeconds = Math.min(20, Math.max(1, prefs.fadeSeconds + (id === 'fadeUp' ? 1 : -1)))
        break
      case 'installSkin':
        void choose(packages).then(found => this.receive(found, false))
        break
      case 'removeSkin':
        void this.skins.remove(theme)
        break
      case 'skinSounds':
        prefs.skinSounds = !prefs.skinSounds
        break
      case 'pickPart':
        this.inspector.toggle()
        break
      case 'saveEQ':
        void ask('Save Equalizer Preset', 'Name').then(name => {
          if (name) prefs.presets[name] = [...prefs.gains]
        })
        break
      case 'jumpTime':
        void this.jumpToTime()
        break
      case 'jump': {
        const dialog = new JumpDialog()
        void dialog.run().then(answer => {
          if (answer === 'ok' && dialog.choice !== null) this.playAt(dialog.choice)
        })
        break
      }
      case 'info': {
        const focused = owner instanceof LibraryView ? owner : this.keyWindow?.surface
        const picked = focused instanceof LibraryView ? focused.selectedTracks : []
        const songs = picked.length ? picked : this.current ? [this.current] : chosen
        if (songs.length) this.showInfo(songs)
        else this.flash('No track selected')
        break
      }
      case 'playSelection':
      case 'bookmark':
      case 'enqueue':
      case 'edit':
        table.perform(id)
        break
      case 'copyURL':
        if (chosen[0]) {
          navigator.clipboard.writeText(files.path(chosen[0].url)).then(
            () => this.flash('Copied'), () => this.flash('The browser did not allow copying', 4))
        }
        break
      case 'delete':
        if (table === playlist || !library.isDirectory) table.perform('remove')
        break
      case 'crop':
        this.removeQueue(new Set([...all()].filter(i => !playlist.selected.has(i))))
        break
      case 'clear':
        this.removeQueue(all())
        break
      case 'selectAll':
        table.selected = new Set(table.rows.map((_, i) => i))
        break
      case 'none':
        playlist.selected = new Set()
        break
      case 'invert':
        playlist.selected = new Set([...all()].filter(i => !playlist.selected.has(i)))
        break
      case 'sortTitle':
      case 'sortFile':
      case 'sortPath':
      case 'random':
      case 'reverse':
        this.sortQueue(id)
        break
      default:
        this.choice(id, chosen)
    }
    this.refresh()
    for (const view of this.surfaces) view.invalidate()
  }
  private pauseForLink() {
    if (this.status === 'playing') this.pause()
  }
  // Commands that carry a value after a colon.
  private choice(id: string, chosen: Track[]) {
    const { prefs, catalog } = this
    const value = rest(id)
    const index = Number(value)
    const showVisual = () => {
      if (!this.video.visible) this.showVideo()
    }
    switch (id.slice(0, Math.max(0, id.indexOf(':')))) {
      case 'allBands':
        prefs.gains = prefs.gains.map((gain, i) => (i ? index : gain))
        this.updateEQ(true)
        this.reportEQ(`All bands  ${index} dB`)
        break
      case 'column': {
        const { columns } = catalog.store
        const at = columns.findIndex(({ column }) => column === value)
        if (at >= 0) columns.splice(at, 1)
        else columns.push({ column: value as Column, width: columnWidth[value as Column] })
        break
      }
      case 'skinScene':
        this.chooseVisual(index)
        showVisual()
        break
      case 'classic':
        this.chooseClassic(index)
        showVisual()
        break
      case 'scene':
        this.chooseMilkdrop(index)
        showVisual()
        break
      case 'analyzerColors':
        prefs.analyzerColors = value
        break
      case 'scopeStyle':
        prefs.scopeStyle = value
        break
      case 'barFall':
        prefs.barFall = index
        break
      case 'peakFall':
        prefs.peakFall = index
        break
      case 'unwatch':
        catalog.store.folders.splice(index, 1)
        break
      case 'stars':
        catalog.rate(chosen, index)
        break
      case 'addTo':
        catalog.add(chosen, value)
        break
      case 'openList': {
        const list = catalog.store.playlists.find(list => list.id === value)
        if (list) void this.add(list.tracks, true)
        break
      }
      case 'bm':
        if (prefs.bookmarks[index]) void this.add([prefs.bookmarks[index]], true)
        break
      case 'preset':
        prefs.gains = [...this.presets[value]]
        prefs.eq = true
        this.updateEQ(true)
        this.reportEQ('Preset: ' + value)
        break
      case 'skin':
        void this.selectTheme(value ? installed.find(skin => skin.key === value)! : themes[0])
        break
      default: {
        const place = Number(id.at(-1))
        if (id.startsWith('scale') && scales[place]) {
          prefs.scale = scales[place]
          this.relayout()
          void this.sharpen()
        } else if (/^vis\d$/.test(id)) {
          this.choosePlain(place)
        }
      }
    }
  }
}
