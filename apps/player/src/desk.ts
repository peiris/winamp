import type { Deck } from './deck'
import { clamp, pt, rect, type P, type R, type Size } from './geometry'
import { home, pageNow, sightNow, viewportNow } from './host'
import { LibraryView } from './library'
import { PlayerView } from './player'
import { defaults } from './settings'
import { app, startWidth } from './state'
import type { Surface } from './surface'
import { leastVideo, leastVisual, ScopeView, VideoView, normalSize, type Stage } from './video'
import type { Press } from './view'
import { AmpWindow } from './window'

type Side = 'below' | 'above' | 'right' | 'left'
interface Joint {
  window: AmpWindow
  parent: AmpWindow
  side: Side
  shift: number
}

const near = (a: number, b: number, reach = 5) => Math.abs(a - b) < reach
const slack = 8

function sideOf(r: R, parent: R): Side | null {
  if (r.x < parent.maxX && r.maxX > parent.x) {
    if (near(r.y, parent.maxY, slack)) return 'below'
    if (near(r.maxY, parent.y, slack)) return 'above'
  }
  if (r.y < parent.maxY && r.maxY > parent.y) {
    if (near(r.x, parent.maxX, slack)) return 'right'
    if (near(r.maxX, parent.x, slack)) return 'left'
  }
  return null
}

export class Desk {
  prefs = defaults()
  // Where the windows start out, and all of the page they can be moved over.
  viewport = viewportNow()
  page = pageNow()
  keyWindow: AmpWindow | null = null
  fullscreen: Stage | null = null
  main!: AmpWindow
  lib!: AmpWindow
  list!: AmpWindow
  video!: AmpWindow
  player!: PlayerView
  library!: LibraryView
  playlist!: LibraryView
  scope!: ScopeView
  private grouped: [AmpWindow, R][] = []
  private grip: { screen: P; frame: R; size: Size } | null = null
  // The arrangement to return to while someone tries skins without moving a window.
  private arrangement: { joints: Joint[]; place: P; isInside: boolean; result: string } | null = null
  private visualsBehindVideo = false
  private loadedVideo: VideoView | null = null
  private visualSize: Size | null = null
  private videoSize: Size | null = null
  private hidden: AmpWindow[] = []
  // The windows stay in the middle of the page until someone moves them.
  private isPlaced = false
  // The playlist is as wide as the player until someone gives it another width.
  private isListMatched = true
  private readonly badge = document.createElement('button')

  get windows() {
    return [this.main, this.lib, this.list, this.video]
  }
  get surfaces(): Surface[] {
    return this.windows.map(window => window.surface)
  }

  get area() {
    return !this.isPlaced || this.isAtHome ? this.viewport : this.page
  }
  private get isAtHome() {
    const { midX, midY } = this.main.frame
    return this.viewport.contains(pt(midX, midY))
  }
  center({ w, h }: Size) {
    const room = this.area === this.viewport ? this.viewport : sightNow()
    return pt(room.midX - w / 2, Math.max(room.y, room.midY - h / 2))
  }

  get isRoomy() {
    return this.viewport.h >= (197 + 300) * Math.min(this.prefs.scale, this.viewport.w / startWidth)
  }
  get isSpacious() {
    return this.viewport.w >= 510 && this.viewport.h >= 324
  }

  protected openWindows() {
    this.main = new AmpWindow('Winamp', { w: startWidth, h: 197 })
    this.lib = new AmpWindow('Media Library', { w: startWidth, h: 419 })
    this.list = new AmpWindow('Playlist Editor', { w: startWidth, h: 318 })
    this.video = new AmpWindow('Video', normalSize)
    this.player = new PlayerView()
    this.library = new LibraryView(false)
    this.playlist = new LibraryView(true)
    this.scope = new ScopeView()
    this.main.setSurface(this.player)
    this.lib.setSurface(this.library)
    this.list.setSurface(this.playlist)
    this.video.setSurface(this.scope)
    this.badge.className = 'reopen'
    this.badge.hidden = true
    this.badge.title = 'Open Winamp'
    const picture = new Image()
    picture.src = new URL('./bolt.svg', import.meta.url).href
    picture.alt = 'Open Winamp'
    this.badge.append(picture)
    this.badge.onclick = () => this.reopen()
    document.body.append(this.badge)

    const { prefs } = this
    const saved = Object.keys(prefs.frames).length > 0
    if (home) prefs.frames = {}
    for (const window of this.windows) {
      const frame = prefs.frames[window.title]
      window.moveTo(this.viewport.x + (frame?.x ?? 0), this.viewport.y + (frame?.y ?? 0))
      if (!frame) continue
      window.resize({ w: frame.w, h: frame.h })
      this.isPlaced = true
    }
    const opensAll = this.isSpacious && (home !== null || app.isNew)
    if (opensAll || (prefs.showLibrary && (this.isRoomy || saved))) this.lib.show(false)
    if (opensAll || (prefs.showPlaylist && (this.isRoomy || saved))) this.list.show(false)
    if (opensAll) this.video.show(false)
    this.main.show()
    for (const window of [this.lib, this.list, this.video]) window.adoptSkin(size => window.resize(size))
    this.isListMatched = !this.isPlaced
    this.resizeMain()
    this.isListMatched = near(this.list.frame.w, this.main.frame.w, 2) || !this.isPlaced
    if (!this.isPlaced) this.position()
    else for (const window of this.windows) window.keepOnScreen()
    const fit = () => this.fitPage()
    window.addEventListener('resize', fit)
    document.addEventListener('fullscreenchange', fit)
    home?.ownerDocument.defaultView?.addEventListener('resize', fit)
  }
  private fitPage() {
    if (document.fullscreenElement) return
    const { viewport: old, page, prefs } = this
    const next = viewportNow()
    const nextPage = pageNow()
    const isSame = (a: R, b: R) => a.x === b.x && a.y === b.y && a.w === b.w && a.h === b.h
    if (isSame(next, old) && isSame(nextPage, page)) return
    this.viewport = next
    this.page = nextPage
    if (!next.w || !next.h) return
    const [dx, dy] = [next.x - old.x, next.y - old.y]
    const { joints } = this
    const { midX, midY } = this.main.frame
    const isInside = old.contains(pt(midX, midY))
    prefs.fit = 1
    for (const window of this.windows) {
      window.applyZoom()
      window.moveTo(window.x + dx, window.y + dy)
    }
    this.rejoin(joints)
    if (!this.badge.hidden) this.placeBadge()
    if (this.isPlaced) {
      if (isInside) this.fitInto(next)
      else this.slideInto(nextPage)
      for (const window of this.windows) window.keepOnScreen()
    } else {
      this.position()
    }
    for (const view of this.surfaces) view.invalidate()
  }
  saveFrames() {
    const { prefs, viewport } = this
    if (!this.isPlaced) return
    for (const window of this.windows) {
      const { w, h } = window.standardSize ?? window.logicalSize
      prefs.frames[window.title] = { x: window.x - viewport.x, y: window.y - viewport.y, w, h }
    }
    if (this.playlist.expandedHeight) prefs.frames[this.list.title].h = this.playlist.expandedHeight
  }

  arrange() {
    this.isPlaced = false
    this.prefs.frames = {}
    this.position()
  }
  // The windows stand in one or two columns, whichever way they stay largest.
  position() {
    const { main, lib, list, video, viewport, prefs } = this
    prefs.fit = 1
    this.unshrink()
    for (const window of this.windows) window.applyZoom()
    if (this.tile()) return
    const shown = (...windows: AmpWindow[]) => windows.filter(window => window.visible)
    const under = shown(list, lib).slice(0, 1)
    const layouts = [
      [[main, ...under], shown(video, lib).filter(window => !under.includes(window))],
      [[main], shown(video, list, lib)],
      [[main, ...shown(video, list, lib)], []],
    ]
    const sum = (column: AmpWindow[], size: (window: AmpWindow) => number) =>
      column.reduce((total, window) => total + size(window), 0)
    const width = (columns: AmpWindow[][]) =>
      columns.reduce((total, column) => total + Math.max(0, ...column.map(window => window.frame.w)), 0)
    const fitOf = (columns: AmpWindow[][]) => {
      const height = Math.max(...columns.map(column => sum(column, window => this.leastHeight(window))))
      return Math.min(1, viewport.w / width(columns), viewport.h / height)
    }
    const columns = layouts.reduce((best, next) => (fitOf(next) > fitOf(best) + 0.01 ? next : best))
    prefs.fit = fitOf(columns)
    for (const window of this.windows) window.applyZoom()
    for (const column of columns) {
      let extra = sum(column, window => window.frame.h) - viewport.h
      for (const window of column.toReversed()) {
        const less = Math.min(extra, window.frame.h - this.leastHeight(window))
        if (less <= 0) continue
        this.shrink(window, window.frame.h - less)
        extra -= less
      }
    }
    const height = Math.max(...columns.map(column => sum(column, window => window.frame.h)))
    const top = viewport.y + Math.max(0, Math.round((viewport.h - height) / 2))
    let x = viewport.x + Math.max(0, Math.round((viewport.w - width(columns)) / 2))
    for (const column of columns) {
      let y = top
      for (const window of column) {
        window.moveTo(x, y)
        y = window.frame.maxY
      }
      x += width([column])
    }
    for (const window of [list, lib, video]) if (!window.visible) window.moveTo(main.x, main.frame.maxY)
  }
  // All four windows fill one rectangle: in two columns, or in three when the player is too tall to stand on another.
  private tile() {
    const { main, lib, list, video, viewport, prefs } = this
    if (!this.isSpacious || !this.windows.every(window => window.visible)) return false
    if (video.surface !== this.scope || this.playlist.expandedHeight !== null) return false
    const edges = ({ surface: { skinMargins: { left, right, top, bottom } } }: AmpWindow) => ({ w: left + right, h: top + bottom })
    const outer = (window: AmpWindow, { w, h }: Size) => ({ w: w + edges(window).w, h: h + edges(window).h })
    const least = (window: AmpWindow, size: Size) => outer(window, window.surface.skinPlan?.clamp({ w: 0, h: 0 }, false) ?? size)
    const player = outer(main, main.logicalSize)
    const [songs, shelf, visual] = [
      least(list, { w: startWidth, h: 197 }), least(lib, { w: startWidth, h: 342 }), least(video, leastVisual),
    ]
    type Column = { w: number; windows: [AmpWindow, number][] }
    const under = () => {
      const top = Math.max(player.h, visual.h)
      const h = Math.max(player.h + songs.h, top + shelf.h)
      const columns: Column[] = [
        { w: Math.max(player.w, songs.w), windows: [[main, player.h], [list, h - player.h]] },
        { w: Math.max(shelf.w, visual.w), windows: [[video, top], [lib, h - top]] },
      ]
      return { h, columns }
    }
    const beside = () => {
      const h = Math.max(player.h, visual.h + songs.h, shelf.h)
      const low = Math.max(songs.h, Math.min(h - visual.h, Math.round(h * 0.55)))
      const { w } = outer(list, list.preferredSize ?? list.logicalSize)
      const columns: Column[] = [
        { w: player.w, windows: [[main, player.h]] },
        { w: Math.max(songs.w, visual.w, Math.min(w, startWidth)), windows: [[video, h - low], [list, low]] },
        { w: shelf.w, windows: [[lib, h]] },
      ]
      return { h, columns }
    }
    const zoomOf = ({ h, columns }: ReturnType<typeof under>) =>
      Math.min(prefs.scale, viewport.w / columns.reduce((sum, { w }) => sum + w, 0), viewport.h / h)
    const [two, three] = [under(), beside()]
    const best = zoomOf(three) > zoomOf(two) * 1.1 ? three : two
    const zoom = zoomOf(best)
    prefs.fit = zoom / prefs.scale
    for (const window of this.windows) window.applyZoom()
    let x = viewport.x + (viewport.w - best.columns.reduce((sum, { w }) => sum + w, 0) * zoom) / 2
    for (const { w, windows } of best.columns) {
      const height = windows.reduce((sum, [, h]) => sum + h, 0)
      let y = viewport.y + (viewport.h - height * zoom) / 2
      for (const [window, h] of windows) {
        if (window !== main) this.stretch(window, { w: w - edges(window).w, h: h - edges(window).h })
        window.moveTo(x + (w * zoom - window.frame.w) / 2, y)
        y += h * zoom
      }
      x += w * zoom
    }
    return true
  }
  private shrink(window: AmpWindow, height: number) {
    this.stretch(window, { w: window.logicalSize.w, h: height / window.zoom })
  }
  // Gives a window a size for now, and keeps the size it returns to.
  private stretch(window: AmpWindow, size: Size) {
    const { preferredSize, surface } = window
    const { skinSizes } = this.prefs
    const saved = skinSizes[surface.skinKey]
    window.resize(size)
    window.preferredSize = preferredSize
    if (saved) skinSizes[surface.skinKey] = saved
    else delete skinSizes[surface.skinKey]
    if (surface instanceof LibraryView) surface.rebuild()
  }
  // From here on the windows stay where someone puts them, at the sizes they have now.
  private release() {
    if (this.isPlaced) return
    this.isPlaced = true
    for (const window of this.windows) window.preferredSize = window.logicalSize
  }
  private unshrink() {
    for (const window of [this.list, this.lib, this.video]) {
      const { preferredSize: size, logicalSize } = window
      if (!size || (size.w === logicalSize.w && size.h === logicalSize.h)) continue
      if (window === this.video && window.surface !== this.scope) continue
      window.resize(size)
      if (window.surface instanceof LibraryView) window.surface.rebuild()
    }
  }
  private leastHeight(window: AmpWindow) {
    const { surface, logicalSize, zoom, frame } = window
    if (window === this.main || window === this.video) return frame.h
    const least = surface.skinPlan?.clamp({ w: logicalSize.w, h: 0 }, surface.drawerOpen).h ?? (window === this.list ? 197 : 342)
    return Math.min(frame.h, least * zoom)
  }
  // A window under the player lifts it, gets lower or moves beside it when the page is too short for both.
  private fitUnder(window: AmpWindow, area: R) {
    const { main } = this
    if (!this.isDockedBelow(window, main.frame) || window.frame.maxY <= area.maxY) return
    const room = area.maxY - Math.min(main.y, area.y) - main.frame.h
    if (this.leastHeight(window) > room + slack && this.moveBeside(window, area)) return
    const lift = Math.min(window.frame.maxY - area.maxY, Math.max(0, main.y - area.y))
    if (lift > 0) for (const one of new Set([main, window, ...this.attached])) one.moveTo(one.x, one.y - lift)
    if (window.frame.maxY <= area.maxY) return
    this.shrink(window, Math.max(this.leastHeight(window), area.maxY - main.frame.maxY))
  }
  private moveBeside(window: AmpWindow, area: R) {
    const { main } = this
    const { w, h } = window.frame
    const y = clamp(main.y, area.y, Math.max(area.y, area.maxY - h))
    const others = this.windows.filter(other => other !== main && other !== window && other.visible)
    const isFree = (x: number) =>
      x >= area.x && x + w <= area.maxX && !others.some(other => other.frame.intersects(rect(x, y, w, h)))
    const x = [main.frame.maxX, main.x - w].find(isFree)
    if (x === undefined) {
      const shifted = area.maxX - w - main.frame.w
      if (others.length || shifted < area.x) return false
      main.moveTo(shifted, main.y)
    }
    window.moveTo(x ?? main.frame.maxX, y)
    return true
  }

  // The windows that hang on the player, directly or through another window, and the edge each one hangs on.
  private get joints() {
    const { fit } = this.prefs
    const joints: Joint[] = []
    const parents = [this.main]
    for (const parent of parents) {
      for (const window of this.windows) {
        if (window === this.main || joints.some(joint => joint.window === window)) continue
        const side = sideOf(window.frame, parent.frame)
        if (!side) continue
        const shift = side === 'below' || side === 'above' ? window.x - parent.x : window.y - parent.y
        joints.push({ window, parent, side, shift: near(shift, 0) ? 0 : shift / fit })
        if (window.visible) parents.push(window)
      }
    }
    return joints
  }
  private rejoin(joints: Joint[]) {
    const { fit } = this.prefs
    const placed = [this.main]
    for (const { window, parent, side, shift } of joints) {
      const { frame: p } = parent
      const { w, h } = window.frame
      const x = p.x + clamp(shift * fit, Math.min(0, 60 - w), Math.max(0, p.w - 60))
      const y = p.y + clamp(shift * fit, Math.min(0, 60 - h), Math.max(0, p.h - 60))
      const put = (o: R) => {
        if (side === 'below') window.moveTo(x, o.maxY)
        else if (side === 'above') window.moveTo(x, o.y - h)
        else if (side === 'right') window.moveTo(o.maxX, y)
        else window.moveTo(o.x - w, y)
      }
      put(p)
      if (!window.visible) continue
      for (const { frame } of placed) if (window.frame.inset(1).intersects(frame)) put(frame)
      placed.push(window)
    }
  }
  private dock(window: AmpWindow) {
    if (window.frame.inset(slack).intersects(this.main.frame)) window.moveTo(this.main.x, this.main.frame.maxY)
  }
  private get group() {
    return [this.main, ...this.attached]
  }
  private get reach() {
    return this.group.map(window => window.frame).reduce((sum, frame) => sum.union(frame))
  }
  private fitInto(area: R) {
    const { w, h } = this.reach
    const fit = Math.min(1, area.w / w, area.h / h)
    if (fit < 1) {
      const { joints } = this
      this.prefs.fit *= fit
      for (const window of this.windows) window.applyZoom()
      this.rejoin(joints)
    }
    this.slideInto(area)
  }
  private slideInto(area: R) {
    const { group, reach: all } = this
    const dx = clamp(all.x, area.x, Math.max(area.x, area.maxX - all.w)) - all.x
    const dy = clamp(all.y, area.y, Math.max(area.y, area.maxY - all.h)) - all.y
    for (const window of group) window.moveTo(window.x + dx, window.y + dy)
  }
  get layout() {
    return this.places + this.windows.map(({ logicalSize: { w, h } }) => ` ${w},${h}`).join('')
  }
  private get places() {
    return this.windows.map(({ x, y, visible }) => `${x},${y},${visible}`).join(' ')
  }
  relayout() {
    const { main, lib, list, video, viewport, page, prefs } = this
    const { joints, place, isInside } = this.arrangement?.result === this.places
      ? this.arrangement
      : { joints: this.joints, place: pt(main.x, main.y), isInside: this.area === viewport }
    const area = isInside ? viewport : page
    prefs.fit = 1
    this.unshrink()
    for (const window of [lib, list, video]) {
      const { w, h } = window.frame
      window.adoptSkin(size => window.resize(size))
      const isChanged = window.frame.w !== w || window.frame.h !== h
      if (isChanged && !joints.some(joint => joint.window === window)) window.keepOnScreen()
    }
    this.resizeMain(undefined, undefined, joints)
    if (!this.isPlaced) return
    main.moveTo(place.x, place.y)
    main.keepOnScreen(area)
    this.rejoin(joints)
    for (const window of [list, lib]) {
      if (!window.visible) continue
      this.dock(window)
      this.fitUnder(window, area)
    }
    if (isInside) this.fitInto(area)
    else this.slideInto(area)
    const isWhole = this.windows.every(window => !window.visible || this.group.includes(window))
    if (isInside && isWhole && prefs.fit < 0.9) {
      this.isPlaced = false
      this.position()
      return
    }
    this.arrangement = { joints, place, isInside, result: this.places }
  }

  focus(view: Surface | null) {
    const next = view?.window ?? null
    if (next && this.windows.includes(next)) next.raise()
    if (next === this.keyWindow) return
    this.keyWindow?.surface.invalidate()
    this.keyWindow = next
    next?.surface.invalidate()
  }

  isDockedBelow(child: AmpWindow, parent: R) {
    return near(child.y, parent.maxY, slack) && near(child.x, parent.x)
  }
  resizeLayout(view: Surface, size: Size) {
    if (view === this.player) {
      this.resizeMain(size.w, size.h)
      return
    }
    view.window.resize(size)
    if (view instanceof LibraryView) view.rebuild()
  }
  // Sizes here are the player's own, before scaling.
  resizeMain(width?: number, height?: number, skinJoints?: Joint[]) {
    const joints = skinJoints ?? this.joints
    const { main, lib, list, video, player, playlist, library } = this
    const old = main.frame
    const docked = this.isDockedBelow(list, old)
    main.adoptSkin(size => {
      const wanted = { w: width ?? size.w, h: height ?? size.h }
      main.resize(player.skinPlan ? wanted : { w: Math.max(startWidth, wanted.w), h: player.bodyHeight })
    })
    for (const window of [lib, video, list]) {
      if (window.surface.zoom === window.zoom) continue
      const size = window.preferredSize ?? window.logicalSize
      if (window === list) window.resize(size)
      else {
        window.resizeToFit(size)
        window.keepOnScreen()
      }
    }
    const isJoined = !this.isPlaced || joints.some(({ window }) => window === list)
    if (this.isListMatched && isJoined && !playlist.skinPlan && playlist.expandedHeight === null) {
      list.resize({ w: Math.max(startWidth, main.logicalSize.w), h: list.logicalSize.h })
    }
    playlist.rebuild()
    library.rebuild()
    this.rejoin(joints)
    if (!this.isPlaced && main.visible) this.position()
    else if (docked && list.visible && !skinJoints) this.fitUnder(list, this.area)
    player.invalidate()
  }
  private toggle(window: AmpWindow) {
    if (window.visible) {
      window.hide()
    } else {
      if (this.isPlaced) this.dock(window)
      window.show()
      this.focus(window.surface)
    }
    this.settle()
  }
  private settle() {
    if (this.isPlaced) this.relayout()
    else this.position()
  }
  toggleLibrary() {
    this.prefs.showLibrary = !this.lib.visible
    this.toggle(this.lib)
  }
  showLibrary() {
    if (!this.lib.visible) this.toggleLibrary()
    this.lib.show()
    this.focus(this.library)
  }
  togglePlaylist() {
    this.prefs.showPlaylist = !this.list.visible
    this.toggle(this.list)
  }

  private get attached() {
    const cluster = [this.main]
    for (;;) {
      const next = this.windows.find(window =>
        window.visible && !cluster.includes(window) &&
        cluster.some(other => window.frame.intersects(other.frame.inset(-6))))
      if (!next) return cluster.slice(1)
      cluster.push(next)
    }
  }
  beginDrag(window: AmpWindow, { screen }: Press) {
    const others = window === this.main ? [...this.attached, ...this.windows.filter(other => !other.visible)] : []
    this.grouped = others.map(other => [other, other.frame])
    this.grip = { screen, frame: window.frame, size: window.logicalSize }
  }
  drag(window: AmpWindow, { screen, shift }: Press) {
    const { grip, page } = this
    if (!grip) return
    const [dx, dy] = [screen.x - grip.screen.x, screen.y - grip.screen.y]
    if (dx || dy) this.release()
    const r = grip.frame.offset(dx, dy)
    let { x, y } = r
    if (!shift) {
      const others = this.windows.filter(other =>
        other !== window && other.visible && !this.grouped.some(([member]) => member === other))
      for (const { frame: o } of others) {
        if (near(x, o.x, 9)) x = o.x
        if (near(x, o.maxX, 9)) x = o.maxX
        if (near(x + r.w, o.x, 9)) x = o.x - r.w
        if (near(y, o.y, 9)) y = o.y
        if (near(y, o.maxY, 9)) y = o.maxY
        if (near(y + r.h, o.y, 9)) y = o.y - r.h
      }
    }
    // The title bar has to stay where a hand can reach it.
    x = clamp(x, 60 - r.w, Math.max(0, page.w - 60))
    y = clamp(y, 0, Math.max(0, page.h - 20))
    window.moveTo(x, y)
    for (const [other, old] of this.grouped) other.moveTo(old.x + x - grip.frame.x, old.y + y - grip.frame.y)
  }
  resized(window: AmpWindow, { screen, shift }: Press): [number, number] {
    const { grip, prefs, viewport } = this
    if (!grip) return [window.logicalSize.w, window.logicalSize.h]
    this.release()
    const { zoom } = window
    let [dx, dy] = [screen.x - grip.screen.x, screen.y - grip.screen.y]
    if (window === this.video && !shift) {
      const { maxX, maxY } = grip.frame
      for (const { frame: o } of this.windows.filter(other => other !== window && other.visible)) {
        for (const x of [o.x, o.maxX]) if (near(maxX + dx, x, 9)) dx = x - maxX
        for (const y of [o.y, o.maxY]) if (near(maxY + dy, y, 9)) dy = y - maxY
      }
    }
    const width = Math.min(viewport.w / prefs.scale, grip.size.w + dx / zoom)
    if (window === this.list) this.isListMatched = near(width, this.main.logicalSize.w, 2)
    return [width, grip.size.h + dy / zoom]
  }

  // Videos and visualizations share a window, and each keeps its own size.
  private fillVideo(view: ScopeView | VideoView) {
    const { video } = this
    const isVideo = view instanceof VideoView
    const isSwitch = isVideo !== video.surface instanceof VideoView
    if (isSwitch && !video.surface.skinPlan) {
      const size = video.preferredSize ?? video.logicalSize
      if (isVideo) this.visualSize = size
      else this.videoSize = size
    }
    if (video.surface !== view) video.setSurface(view)
    video.adoptSkin(size => video.resize(size))
    if (!isSwitch || view.skinPlan) return
    const { w, h } = (isVideo ? this.videoSize : this.visualSize) ?? video.logicalSize
    video.resizeToFit(isVideo ? { w: Math.max(leastVideo.w, w), h: Math.max(leastVideo.h, h) } : { w, h })
  }

  isVideoSize(id: string) {
    const size = this.video.preferredSize
    const wanted = id === 'normalVideo' ? normalSize : { w: 1162, h: 692 }
    return size?.w === wanted.w && size.h === wanted.h
  }
  hideVideo() {
    const { video } = this
    video.hide()
    if (this.fullscreen && this.fullscreen !== this.scope.stage) this.leaveFullscreen()
    if (video.surface instanceof VideoView) {
      video.surface.stage.element.remove()
      this.fillVideo(this.scope)
    }
    this.settle()
  }
  endVideo() {
    if (this.video.surface instanceof VideoView) this.hideVideo()
    this.loadedVideo?.stage.element.remove()
    this.loadedVideo = null
  }
  // A YouTube frame plays only while it is on the page, and starts over when it moves to another place on it.
  loadVideo(pictures: HTMLElement) {
    const view = new VideoView(pictures)
    view.stage.element.hidden = true
    this.video.element.append(view.stage.element)
    this.loadedVideo = view
  }
  resumeVisuals() {
    if (this.visualsBehindVideo && !this.video.visible) this.showVideo()
  }
  forgetVisuals() {
    this.visualsBehindVideo = false
  }
  showVideo(pictures: Deck['pictures'] = null) {
    const { video, main, area } = this
    if (pictures) {
      if (!(video.surface instanceof VideoView && video.surface.pictures === pictures)) {
        if (!(video.surface instanceof VideoView) && video.visible) this.visualsBehindVideo = true
        if (video.surface instanceof VideoView) video.surface.stage.element.remove()
        const view = this.loadedVideo?.pictures === pictures ? this.loadedVideo : new VideoView(pictures)
        this.fillVideo(view)
        view.place()
      } else {
        this.fillVideo(video.surface)
      }
    } else {
      this.visualsBehindVideo = false
      if (video.surface instanceof VideoView) video.surface.stage.element.hidden = true
      this.fillVideo(this.scope)
    }
    const isNew = !video.visible
    if (this.isPlaced && (isNew || video.frame.intersects(main.frame))) {
      if (!isNew) video.hide()
      const { reach } = this
      const { w, h } = video.frame
      const beside = Math.min(area.w / (reach.w + w), area.h / Math.max(reach.h, h))
      const below = Math.min(area.w / Math.max(reach.w, w), area.h / (reach.h + h))
      if (Math.min(1, beside) >= Math.min(1, below)) video.moveTo(reach.maxX, reach.y)
      else video.moveTo(reach.x, reach.maxY)
    }
    video.show()
    this.settle()
  }

  // Playback goes on. YouTube asks for its picture to stay in sight while it plays.
  minimize() {
    app.popup.close()
    this.hidden = this.windows.filter(window => {
      const isPicture = window === this.video && window.surface instanceof VideoView
      return window.visible && !isPicture
    })
    for (const window of this.hidden) window.hide()
    this.badge.hidden = false
    this.placeBadge()
  }
  private placeBadge() {
    const { x, y } = this.center({ w: this.badge.offsetWidth, h: this.badge.offsetHeight })
    this.badge.style.transform = `translate(${x}px, ${y}px)`
  }
  reopen() {
    this.badge.hidden = true
    for (const window of this.hidden) window.show()
    this.hidden = []
    this.main.show()
    this.focus(this.player)
  }

  toggleFullscreen() {
    if (this.fullscreen) {
      this.leaveFullscreen()
      return
    }
    const { surface } = this.video
    const stage = surface instanceof VideoView ? surface.stage : this.scope.stage
    if (!stage.element.isConnected) document.body.append(stage.element)
    stage.element.hidden = false
    this.fullscreen = stage
    const fill = () => {
      if (this.fullscreen !== stage) return
      const { viewport: v, page } = this
      const screen = `${v.y}px ${page.w - v.maxX}px ${page.h - v.maxY}px ${v.x}px`
      document.documentElement.style.setProperty('--screen', screen)
      stage.element.classList.add('filling')
    }
    if (stage.element.requestFullscreen) stage.element.requestFullscreen().catch(fill)
    else fill()
    stage.say()
  }
  leaveFullscreen() {
    const stage = this.fullscreen
    if (!stage) return
    this.fullscreen = null
    stage.element.classList.remove('filling')
    stage.element.classList.add('idle')
    if (document.fullscreenElement) void document.exitFullscreen()
    if (stage.element.parentElement === document.body) stage.element.remove()
    const { video, main } = this
    this.focus((video.visible ? video : main).surface)
    for (const view of this.surfaces) view.invalidate()
  }
}
