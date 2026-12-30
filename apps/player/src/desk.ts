import type { Deck } from './deck'
import { clamp, pt, rect, type P, type R, type Size } from './geometry'
import { home, pageNow, sightNow, viewportNow } from './host'
import { LibraryView } from './library'
import { PlayerView } from './player'
import { defaults } from './settings'
import { app, startWidth } from './state'
import type { Surface } from './surface'
import { ScopeView, VideoView, normalSize, type Stage } from './video'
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
// The library's smallest size is a few points too tall for the site's desktop, so it overlaps the player a little.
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
  private displacedLibrary: [P, P] | null = null
  // The arrangement to return to while someone tries skins without moving a window.
  private arrangement: { joints: Joint[]; place: P; isInside: boolean; result: string } | null = null
  private visualsBehindVideo = false
  private hidden: AmpWindow[] = []
  // The windows stay in the middle of the page until someone moves them.
  private isPlaced = false
  private readonly badge = document.createElement('button')

  get windows() {
    return [this.main, this.lib, this.list, this.video]
  }
  get surfaces(): Surface[] {
    return this.windows.map(window => window.surface)
  }

  get area() {
    return !this.isPlaced || this.viewport.holds(this.main.frame) ? this.viewport : this.page
  }
  center({ w, h }: Size) {
    const room = this.area === this.viewport ? this.viewport : sightNow()
    return pt(room.midX - w / 2, Math.max(room.y, room.midY - h / 2))
  }

  get isRoomy() {
    return this.viewport.h >= (197 + 300) * Math.min(this.prefs.scale, this.viewport.w / startWidth)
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
    for (const window of this.windows) {
      const frame = prefs.frames[window.title]
      window.moveTo(this.viewport.x + (frame?.x ?? 0), this.viewport.y + (frame?.y ?? 0))
      if (!frame) continue
      window.resize({ w: frame.w, h: frame.h })
      this.isPlaced = true
    }
    if (prefs.showLibrary && (this.isRoomy || saved)) this.lib.show(false)
    if (prefs.showPlaylist && (this.isRoomy || saved)) this.list.show(false)
    this.main.show()
    for (const window of [this.lib, this.list, this.video]) window.adoptSkin(size => window.resize(size))
    this.resizeMain()
    if (!this.isPlaced) this.position()
    else for (const window of this.windows) window.keepOnScreen()
    if (this.list.visible) this.fitPlaylist()
    const fit = () => this.fitPage()
    window.addEventListener('resize', fit)
    document.addEventListener('fullscreenchange', fit)
    home?.ownerDocument.defaultView?.addEventListener('resize', fit)
  }
  private fitPage() {
    if (document.fullscreenElement) return
    const { viewport: old, page } = this
    const next = viewportNow()
    const nextPage = pageNow()
    const isSame = (a: R, b: R) => a.x === b.x && a.y === b.y && a.w === b.w && a.h === b.h
    if (isSame(next, old) && isSame(nextPage, page)) return
    this.viewport = next
    this.page = nextPage
    if (!next.w || !next.h) return
    const [dx, dy] = [next.x - old.x, next.y - old.y]
    const { joints } = this
    const isInside = old.holds(this.main.frame)
    for (const window of this.windows) {
      window.applyZoom()
      window.moveTo(window.x + dx, window.y + dy)
    }
    if (this.displacedLibrary) {
      const [from, to] = this.displacedLibrary
      this.displacedLibrary = [pt(from.x + dx, from.y + dy), pt(to.x + dx, to.y + dy)]
    }
    this.rejoin(joints)
    if (!this.badge.hidden) this.placeBadge()
    if (this.isPlaced) {
      this.slideInto(isInside ? next : nextPage)
      for (const window of this.windows) window.keepOnScreen()
    } else {
      this.position()
    }
    for (const view of this.surfaces) view.invalidate()
  }
  saveFrames() {
    const { prefs, lib, viewport } = this
    if (!this.isPlaced) return
    for (const window of this.windows) {
      const { w, h } = window.standardSize ?? window.logicalSize
      prefs.frames[window.title] = { x: window.x - viewport.x, y: window.y - viewport.y, w, h }
    }
    if (this.playlist.expandedHeight) prefs.frames[this.list.title].h = this.playlist.expandedHeight
    const moved = this.displacedLibrary?.[1]
    if (moved && moved.x === lib.x && moved.y === lib.y) prefs.frames[lib.title].y = this.main.frame.maxY - viewport.y
  }

  arrange() {
    this.isPlaced = false
    this.prefs.frames = {}
    this.position()
  }
  // The player heads one column. Windows without room under it stand beside it, or behind it on a narrow page.
  position() {
    const { main, lib, list, video, viewport } = this
    const height = (column: AmpWindow[]) => column.reduce((sum, window) => sum + window.frame.h, 0)
    const width = (column: AmpWindow[]) => Math.max(0, ...column.map(window => window.frame.w))
    const place = (column: AmpWindow[], x: number, top: number) => {
      let y = top
      for (const window of column) {
        window.moveTo(x, y)
        y = window.frame.maxY
      }
    }
    let left = [main, ...(list.visible ? [list] : lib.visible ? [lib] : [])]
    let right = [...(video.visible ? [video] : []), ...(list.visible && lib.visible ? [lib] : [])]
    const beside = [...right.filter(window => window === video), ...left.slice(1), ...right.filter(window => window === lib)]
    const isCrowded = left.length > 1 && main.frame.h + this.leastHeight(left[1]) > viewport.h + slack
    if (isCrowded && height(beside) <= viewport.h && main.frame.w + width(beside) <= viewport.w) {
      left = [main]
      right = beside
    }
    const total = width(left) + width(right)
    if (total <= viewport.w) {
      const top = viewport.y + Math.max(0, Math.round((viewport.h - Math.max(height(left), height(right))) / 2))
      const x = viewport.x + Math.round((viewport.w - total) / 2)
      place(left, x, top)
      place(right, x + width(left), top)
    } else {
      const under = left.slice(1)
      const stacked = video.visible ? [main, video] : left
      const fits = video.visible && under.length > 0 && height([...stacked, ...under]) <= viewport.h
      if (fits) stacked.push(...under)
      const top = viewport.y + Math.max(0, Math.round((viewport.h - Math.max(height(left), height(stacked))) / 2))
      const x = viewport.x + Math.max(0, Math.round((viewport.w - width(stacked)) / 2))
      if (!fits) place(left, x, top)
      place(stacked, x, top)
      if (right.includes(lib)) lib.moveTo(viewport.maxX - lib.frame.w, main.frame.maxY)
    }
    if (list.visible) this.fitPlaylist()
    else if (lib.visible) this.fitUnder(lib, viewport)
    lib.keepOnScreen(viewport)
    video.keepOnScreen(viewport)
  }
  private leastHeight(window: AmpWindow) {
    const { surface, logicalSize, zoom, frame } = window
    const least = surface.skinPlan?.clamp({ w: logicalSize.w, h: 0 }, surface.drawerOpen).h ?? (window === this.list ? 197 : 342)
    return Math.min(frame.h, least * zoom)
  }
  // A window under the player lifts it, gets lower or moves beside it when the page is too short for both.
  private fitUnder(window: AmpWindow, area: R) {
    const { main, playlist, library } = this
    if (!this.isDockedBelow(window, main.frame) || window.frame.maxY <= area.maxY) return
    const room = area.maxY - Math.min(main.y, area.y) - main.frame.h
    if (this.leastHeight(window) > room + slack && this.moveBeside(window, area)) return
    const lift = Math.min(window.frame.maxY - area.maxY, Math.max(0, main.y - area.y))
    if (lift > 0) for (const one of new Set([main, window, ...this.attached])) one.moveTo(one.x, one.y - lift)
    const view = window === this.list ? playlist : library
    if (window.frame.maxY <= area.maxY || view.expandedHeight !== null) return
    const height = Math.max(this.leastHeight(window), area.maxY - main.frame.maxY)
    window.resize({ w: window.logicalSize.w, h: height / window.zoom })
    view.rebuild()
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
    const joints: Joint[] = []
    const parents = [this.main]
    for (const parent of parents) {
      for (const window of this.windows) {
        if (window === this.main || joints.some(joint => joint.window === window)) continue
        const side = sideOf(window.frame, parent.frame)
        if (!side) continue
        const shift = side === 'below' || side === 'above' ? window.x - parent.x : window.y - parent.y
        joints.push({ window, parent, side, shift: near(shift, 0) ? 0 : shift })
        if (window.visible) parents.push(window)
      }
    }
    return joints
  }
  private rejoin(joints: Joint[]) {
    const { lib } = this
    const moved = this.displacedLibrary?.[1]
    const isDisplaced = moved && moved.x === lib.x && moved.y === lib.y
    const placed = [this.main]
    for (const { window, parent, side, shift } of joints) {
      const { frame: p } = parent
      const { w, h } = window.frame
      const x = p.x + clamp(shift, Math.min(0, 60 - w), Math.max(0, p.w - 60))
      const y = p.y + clamp(shift, Math.min(0, 60 - h), Math.max(0, p.h - 60))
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
    if (isDisplaced && this.displacedLibrary) this.displacedLibrary[1] = pt(lib.x, lib.y)
  }
  private dock(window: AmpWindow) {
    if (window.frame.inset(slack).intersects(this.main.frame)) window.moveTo(this.main.x, this.main.frame.maxY)
  }
  private slideInto(area: R) {
    const group = [this.main, ...this.attached]
    const all = group.map(window => window.frame).reduce((sum, frame) => sum.union(frame))
    const dx = clamp(all.x, area.x, Math.max(area.x, area.maxX - all.w)) - all.x
    const dy = clamp(all.y, area.y, Math.max(area.y, area.maxY - all.h)) - all.y
    for (const window of group) window.moveTo(window.x + dx, window.y + dy)
  }
  private get places() {
    return this.windows.map(({ x, y, visible }) => `${x},${y},${visible}`).join(' ')
  }
  adoptSkin() {
    const { main, lib, list, video, viewport, page } = this
    const { joints, place, isInside } = this.arrangement?.result === this.places
      ? this.arrangement
      : { joints: this.joints, place: pt(main.x, main.y), isInside: this.area === viewport }
    const area = isInside ? viewport : page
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
    this.slideInto(area)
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
    const sameWidth = near(list.frame.w, old.w, 2)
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
    if (docked && sameWidth && !playlist.skinPlan) {
      list.resize({ w: Math.max(startWidth, main.logicalSize.w), h: list.logicalSize.h })
    }
    playlist.rebuild()
    library.rebuild()
    this.rejoin(joints)
    if (!this.isPlaced && main.visible) this.position()
    else if (docked && list.visible && !skinJoints) this.fitPlaylist()
    player.invalidate()
  }
  fitPlaylist() {
    const { main, lib, list, area } = this
    if (this.isDockedBelow(list, main.frame)) this.fitUnder(list, area)
    else list.keepOnScreen()
    if (this.isPlaced && lib.visible && lib.frame.intersects(list.frame) && !lib.frame.intersects(main.frame)) {
      lib.moveTo(main.frame.maxX, main.y)
      lib.keepOnScreen(area)
    }
  }
  toggleLibrary() {
    const { prefs, lib, list } = this
    prefs.showLibrary = !lib.visible
    if (!lib.visible) {
      if (this.isPlaced) this.dock(lib)
      this.fitUnder(lib, this.area)
      lib.keepOnScreen(this.isDockedBelow(lib, this.main.frame) ? this.area : this.page)
      lib.show()
      this.focus(this.library)
      if (list.visible) this.fitPlaylist()
    } else {
      lib.hide()
    }
    if (!this.isPlaced) this.position()
  }
  showLibrary() {
    if (!this.lib.visible) this.toggleLibrary()
    this.lib.show()
    this.focus(this.library)
  }
  togglePlaylist() {
    const { prefs, list } = this
    prefs.showPlaylist = !list.visible
    if (!list.visible) {
      if (this.isPlaced) this.dock(list)
      list.show()
      this.fitPlaylist()
      this.focus(this.playlist)
    } else {
      list.hide()
    }
    if (!this.isPlaced) this.position()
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
    if (dx || dy) this.isPlaced = true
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
  resized(window: AmpWindow, { screen }: Press): [number, number] {
    const { grip, prefs, viewport } = this
    if (!grip) return [window.logicalSize.w, window.logicalSize.h]
    this.isPlaced = true
    const { zoom } = window
    return [
      Math.min(viewport.w / prefs.scale, grip.size.w + (screen.x - grip.screen.x) / zoom),
      grip.size.h + (screen.y - grip.screen.y) / zoom,
    ]
  }

  isVideoSize(id: string) {
    const size = this.video.preferredSize
    const wanted = id === 'normalVideo' ? normalSize : { w: 1162, h: 692 }
    return size?.w === wanted.w && size.h === wanted.h
  }
  hideVideo() {
    const { video, lib, main } = this
    video.hide()
    if (this.fullscreen && this.fullscreen !== this.scope.stage) this.leaveFullscreen()
    if (video.surface instanceof VideoView) {
      video.surface.stage.element.remove()
      video.setSurface(this.scope)
      video.adoptSkin(size => video.resize(size))
    }
    if (this.displacedLibrary) {
      const [old, moved] = this.displacedLibrary
      if (moved.x === lib.x && moved.y === lib.y) lib.moveTo(old.x, main.frame.maxY)
    }
    this.displacedLibrary = null
    if (!this.isPlaced) this.position()
  }
  endVideo() {
    if (this.video.surface instanceof VideoView) this.hideVideo()
  }
  resumeVisuals() {
    if (this.visualsBehindVideo && !this.video.visible) this.showVideo()
  }
  forgetVisuals() {
    this.visualsBehindVideo = false
  }
  showVideo(pictures: Deck['pictures'] = null) {
    const { video, main, lib, list } = this
    if (pictures) {
      if (!(video.surface instanceof VideoView && video.surface.pictures === pictures)) {
        if (!(video.surface instanceof VideoView) && video.visible) this.visualsBehindVideo = true
        if (video.surface instanceof VideoView) video.surface.stage.element.remove()
        const view = new VideoView(pictures)
        video.setSurface(view)
        view.place()
      }
    } else {
      this.visualsBehindVideo = false
      if (video.surface !== this.scope) video.setSurface(this.scope)
    }
    video.adoptSkin(size => video.resize(size))
    if (!this.isPlaced) {
      video.show()
      this.position()
      return
    }
    if (video.frame.intersects(main.frame) || !video.visible) {
      const { area } = this
      const wide = list.visible ? list.frame.maxX : main.frame.maxX
      let x = Math.min(area.maxX - video.frame.w, wide)
      let y = Math.max(area.y, Math.min(area.maxY - video.frame.h, main.y))
      if (x < main.frame.maxX) {
        y = Math.max(area.y, Math.min(area.maxY - video.frame.h, main.frame.maxY))
        if (y === main.frame.maxY) x = main.x
      }
      video.moveTo(Math.max(area.x, x), y)
      if (lib.visible && lib.frame.intersects(video.frame) && near(lib.y, main.frame.maxY)) {
        const old = pt(lib.x, lib.y)
        if (area.h >= video.frame.h + lib.frame.h) {
          const lift = Math.max(0, video.frame.maxY + lib.frame.h - area.maxY)
          if (lift > 0) for (const window of [main, list, video]) window.moveTo(window.x, Math.max(area.y, window.y - lift))
          lib.moveTo(old.x, video.frame.maxY)
          this.displacedLibrary = [old, pt(lib.x, lib.y)]
        }
      }
    }
    video.show()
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
