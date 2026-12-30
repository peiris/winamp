import { clipped, fill, outline, Path, textWidth } from './gfx'
import { clamp, pt, rect, type P, type R } from './geometry'
import { sightNow } from './host'
import { checkMark, label, metal, triangle } from './metalwork'
import { alias } from './skin/art'
import { app } from './state'
import { skinFont, type Surface } from './surface'
import { inks, shine, skin, theme } from './theme'
import { View } from './view'

export interface MenuItem {
  title: string
  id?: string
  on?: boolean
  enabled?: boolean
  menu?: string
}
// null is a dividing line.
export type Menu = (MenuItem | null)[]

const keys: Record<string, string> = {
  open: 'L', url: 'Ctrl+L', jump: 'J', jumpTime: 'Ctrl+J', shuffle: 'S', mute: 'M', time: 'Ctrl+T', ml: 'Alt+L',
  pl: 'Alt+E', config: 'Alt+G', shade: 'Ctrl+W', info: 'Alt+3', bookmarkCurrent: 'Ctrl+Alt+B', previous: 'Z', play: 'X',
  pause: 'C', stop: 'V', next: 'B', save: 'Ctrl+S', search: 'Ctrl+F', help: 'F1', about: 'Ctrl+F1', video: 'Alt+V',
  folder: 'Shift+L', after: 'Ctrl+V', back: 'Left', forward: 'Right', addFolder: 'Shift+L', addURL: 'Ctrl+L',
  delete: 'Del', crop: 'Ctrl+Del', selectAll: 'Ctrl+A', invert: 'Ctrl+I', sortTitle: 'Ctrl+Shift+1',
  sortFile: 'Ctrl+Shift+2', sortPath: 'Ctrl+Shift+3', fullscreen: 'Alt+Enter', saveWeb: 'Ctrl+Alt+G', reverse: 'Ctrl+R',
  random: 'Ctrl+Shift+R', load: 'Ctrl+O',
}
const face = () => skinFont('menu', 13, 'Tahoma')
const width = (text: string) => Math.ceil(textWidth(text, face()))
const isOpen = (item: MenuItem | null): item is MenuItem => !!item && item.enabled !== false

class MenuList extends View {
  readonly element = document.createElement('div')
  offset = 0
  selected: number | null = null
  readonly contentHeight: number
  private readonly rows: R[]
  private readonly columns: [string, string][]
  private readonly titleWidth: number

  constructor(readonly name: string, readonly items: Menu, limit: { w: number; h: number }, zoom: number) {
    super()
    this.columns = items.map(item => (item ? [item.title, keys[item.id ?? ''] ?? ''] : ['', '']))
    const style = theme.content.menu
    const longest = Math.max(0, ...this.columns.map(([title]) => width(title)))
    const keyWidth = Math.max(0, ...this.columns.map(([, key]) => width(key)))
    const extra = 2 * (style.edge - 3.5) + style.text - 23
    const w = Math.min(limit.w, Math.max(style.width, Math.min(408, longest) + 66 + keyWidth + extra))
    this.titleWidth = w - 56.5 - keyWidth - extra
    let y = style.edge
    this.rows = items.map(item => {
      const height = item ? style.row : style.separator
      const row = rect(style.edge, y, w - 2 * style.edge, height)
      y += height
      return row
    })
    this.contentHeight = y + style.edge
    this.fit(w, Math.min(limit.h, this.contentHeight), zoom)
    this.element.className = 'menu'
    this.element.append(this.canvas)
    document.body.append(this.element)
  }
  private visibleRow(i: number) {
    return this.rows[i].offset(0, -this.offset)
  }
  get frame() {
    const box = this.element.getBoundingClientRect()
    return rect(box.left, box.top, box.width, box.height)
  }
  rowOnPage(i: number) {
    const row = this.visibleRow(i)
    const { x, y } = this.frame
    return rect(x + row.x * this.zoom, y + row.y * this.zoom, row.w * this.zoom, row.h * this.zoom)
  }
  index(p: P) {
    const i = this.rows.findIndex((_, i) => isOpen(this.items[i]) && this.visibleRow(i).contains(p))
    return i < 0 ? null : i
  }
  select(index: number | null) {
    this.selected = index
    this.invalidate()
    if (index === null) return
    const row = this.visibleRow(index)
    const { edge } = theme.content.menu
    if (row.y < edge) this.offset = this.rows[index].y - edge
    if (row.maxY > this.h - edge) this.offset = this.rows[index].maxY - this.h + edge
  }
  scroll(dy: number) {
    this.offset = clamp(Math.round(this.offset + dy), 0, Math.max(0, this.contentHeight - this.h))
    this.select(null)
  }
  step(delta: number) {
    const count = this.items.length
    let i = this.selected ?? (delta > 0 ? -1 : 0)
    for (let n = 0; n < count; n++) {
      i = (i + count + delta) % count
      if (isOpen(this.items[i])) {
        this.select(i)
        return
      }
    }
  }
  protected render() {
    const { style, bounds } = { style: theme.content.menu, bounds: this.bounds }
    if (theme.paint('menu', null, bounds, { state: () => ({ title: this.name }) }) === 'none') {
      metal(new Path().rect(bounds), [0xf4f6fa, 0xe1e4ec, 0xcbd2df], 'menu')
      outline(bounds, skin(0x1f2430))
      const inner = bounds.inset(1)
      outline(inner, skin(0x828999))
      fill(rect(1, 1, inner.w, 1), shine('menu'))
      fill(rect(1, 1, 1, inner.h), shine('menu'))
    }
    clipped(bounds.inset(style.edge), () => this.items.forEach((item, i) => this.paintRow(item, i)))
  }
  private paintRow(item: MenuItem | null, i: number) {
    const r = this.visibleRow(i)
    if (!r.intersects(this.bounds)) return
    if (!item) {
      const y = r.midY - 1.75
      if (theme.paint('menuLine', null, rect(r.x + 2.5, y, r.w - 5, 3.5)) !== 'none') return
      fill(rect(r.x + 2.5, y + 1, r.w - 5, 1), skin(0x9095a1))
      fill(rect(r.x + 2.5, y + 2.5, r.w - 5, 1), shine('menu'))
      return
    }
    const hot = this.selected === i
    const off = item.enabled === false
    const on = !!item.on
    const ink = off ? inks.menu.alpha(0.48) : hot ? inks.row(true) : inks.menu
    const [title, shortcut] = this.columns[i]
    const command = alias(item.id?.split(':')[0] ?? '') || item.title.toLowerCase().replace(/[^a-z]/g, '')
    const row = theme.paint('menuRow', null, r, {
      on, hot, off, ink,
      state: () => ({ text: title, shortcut, command, submenu: !!item.menu, index: i }),
    })
    if (row === 'own') return
    if (hot && theme.paint('menuItem', null, r, { hot }) === 'none' && row === 'none') fill(r, inks.selectedFace)
    const mark = rect(r.x + 3.5, r.midY - 6, 12, 12)
    if (!on) theme.paint('menuIcon', command, mark, { hot, off, ink })
    const { text } = theme.content.menu
    const font = face()
    label(title, rect(r.x + text, r.y, shortcut ? this.titleWidth : r.w - text - 19, r.h), 13, ink, { font })
    if (shortcut) {
      const length = width(shortcut)
      label(shortcut, rect(r.maxX - length - 17, r.y, length + 2.5, r.h), 13, ink, { font })
    }
    if (item.menu && theme.paint('menuArrow', null, rect(r.maxX - 15.5, r.midY - 6, 12, 12), { hot, ink }) === 'none') {
      triangle(pt(r.maxX - 9.5, r.midY), 5, 8.5, pt(1, 0), ink)
    }
    if (on && theme.paint('menuCheck', null, mark, { hot, ink }) === 'none') checkMark(mark, ink)
  }
}

export class PlayerMenu {
  owner: Surface | null = null
  lists: MenuList[] = []
  private pending = 0
  private trackingPress = false
  private heading: string | null = null
  private zoom = 1
  get isOpen() {
    return this.lists.length > 0
  }
  get title() {
    return this.lists[0]?.name ?? ''
  }

  constructor() {
    const watch = (name: 'pointerdown' | 'pointermove' | 'pointerup') =>
      document.addEventListener(name, event => {
        if (this.isOpen && this.mouse(name, event)) {
          event.preventDefault()
          event.stopPropagation()
        }
      }, true)
    watch('pointerdown')
    watch('pointermove')
    watch('pointerup')
    document.addEventListener('wheel', event => {
      const list = this.isOpen && this.under(pt(event.clientX, event.clientY))
      if (!list) return
      event.preventDefault()
      event.stopPropagation()
      this.remove(this.lists.indexOf(list) + 1)
      list.scroll((event.deltaY * (event.deltaMode ? 20 : 1)) / this.zoom)
    }, { capture: true, passive: false })
    document.addEventListener('contextmenu', event => {
      if (this.isOpen && this.under(pt(event.clientX, event.clientY))) event.preventDefault()
    })
    window.addEventListener('blur', () => this.close())
  }
  close() {
    this.remove(0)
    if (this.owner) {
      this.owner.hover = ''
      this.owner.openHeading = null
      this.owner.invalidate()
    }
    this.owner = null
    this.heading = null
    this.trackingPress = false
  }
  private remove(level: number) {
    clearTimeout(this.pending)
    while (this.lists.length > level) this.lists.pop()!.element.remove()
  }
  private under(p: P) {
    return this.lists.findLast(list => list.frame.contains(p))
  }
  private append(name: string, anchor: P, parent?: R) {
    const sight = sightNow()
    const limit = { w: Math.floor((sight.w - 4) / this.zoom), h: Math.floor((sight.h - 4) / this.zoom) }
    const list = new MenuList(name, app.menu(name), limit, this.zoom)
    const { w, h } = list.outer
    let { x, y } = anchor
    if (x + w > sight.maxX - 2 && parent) x = parent.x - w + 2
    x = clamp(x, sight.x + 2, Math.max(sight.x + 2, sight.maxX - 2 - w))
    y = clamp(y, sight.y + 2, Math.max(sight.y + 2, sight.maxY - 2 - h))
    list.element.style.transform = `translate(${Math.round(x)}px, ${Math.round(y)}px)`
    list.element.style.zIndex = '1000000'
    this.lists.push(list)
    app.playSound('menu')
    list.draw()
  }
  open(name: string, view: Surface, p: P, isBar = false) {
    this.close()
    this.owner = view
    this.zoom = view.zoom
    this.heading = isBar ? 'menu:' + name : null
    view.openHeading = this.heading
    view.pressed = ''
    view.invalidate()
    const { x, y } = view.window
    this.append(name, pt(x + (p.x + view.margins.left) * view.zoom, y + (p.y + view.margins.top) * view.zoom))
  }
  step(delta: number) {
    this.lists.at(-1)?.step(delta)
  }
  private showChild(depth: number, i: number) {
    const list = this.lists[depth]
    const name = list?.items[i]?.menu
    if (!name) return
    this.remove(depth + 1)
    list.select(i)
    const row = list.rowOnPage(i)
    this.append(name, pt(row.maxX + 1, row.y - 3 * this.zoom), list.frame)
  }
  private activate(depth: number, i: number) {
    const item = this.lists[depth].items[i]
    if (!isOpen(item)) return
    if (item.menu) {
      this.showChild(depth, i)
      this.step(1)
    } else if (item.id) {
      const { owner } = this
      this.close()
      app.action(item.id, owner)
    }
  }
  private switchHeading(delta: number) {
    const { owner, heading } = this
    if (!owner || !heading) return
    const bars = owner.hits.map(([id]) => id).filter(id => id.startsWith('menu:'))
    const current = bars.indexOf(heading)
    if (current < 0) return
    owner.showHeading(bars[(current + bars.length + delta) % bars.length])
    this.step(1)
  }
  key(event: KeyboardEvent) {
    const list = this.lists.at(-1)
    if (!list) return false
    const depth = this.lists.length - 1
    clearTimeout(this.pending)
    if (['Control', 'Alt', 'Meta', 'Shift'].includes(event.key)) return false
    if (event.ctrlKey || event.altKey || event.metaKey) {
      this.close()
      return false
    }
    switch (event.key) {
      case 'Escape':
      case 'ArrowLeft':
        if (depth > 0) this.remove(depth)
        else if (event.key === 'ArrowLeft' && this.heading) this.switchHeading(-1)
        else this.close()
        break
      case 'ArrowRight':
        if (list.selected !== null && list.items[list.selected]?.menu) this.activate(depth, list.selected)
        else this.switchHeading(1)
        break
      case 'ArrowDown':
      case 'ArrowUp':
        list.step(event.key === 'ArrowDown' ? 1 : -1)
        break
      case 'Enter':
      case ' ':
        if (list.selected !== null) this.activate(depth, list.selected)
        break
      default: {
        const letter = event.key.toLowerCase()
        const matches = list.items.flatMap((item, i) =>
          isOpen(item) && item.title.toLowerCase().startsWith(letter) ? [i] : [])
        if (!matches.length) break
        const i = matches.find(i => i > (list.selected ?? -1)) ?? matches[0]
        list.select(i)
        if (matches.length === 1) this.activate(depth, i)
      }
    }
    return true
  }
  private mouse(kind: 'pointerdown' | 'pointermove' | 'pointerup', event: PointerEvent) {
    const { owner } = this
    if (!owner) return false
    const p = pt(event.clientX, event.clientY)
    const isDown = kind === 'pointerdown'
    const isUp = kind === 'pointerup'
    if (isDown || (kind === 'pointermove' && event.buttons & 1)) this.trackingPress = true
    const tracked = this.trackingPress
    if (isUp) this.trackingPress = false
    const list = this.under(p)
    if (list) {
      const depth = this.lists.indexOf(list)
      const index = list.index(list.point(p.x, p.y))
      if (isUp && tracked && index !== null) {
        this.activate(depth, index)
        return true
      }
      if (index !== list.selected) {
        if (index === null && this.lists.length > depth + 1) return true
        this.remove(depth + 1)
        list.select(index)
        if (index !== null && list.items[index]?.menu) {
          this.pending = window.setTimeout(() => this.showChild(depth, index), 160)
        }
      }
      return true
    }
    if (this.heading) {
      const id = owner.window.frame.contains(p) ? owner.target(owner.point(p.x, p.y)) : ''
      if (id.startsWith('menu:')) {
        if (id !== this.heading) owner.showHeading(id)
        else if (isDown) this.close()
        // The canvas still holds the pointer that opened this menu and has to let go of it.
        return !isUp
      }
    }
    if (isDown || (isUp && tracked)) this.close()
    return !isUp
  }
}
