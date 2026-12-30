import type { QuickJSContext, QuickJSHandle, QuickJSRuntime } from 'quickjs-emscripten-core'
import {
  arial, arialBold, cg, Color, drawing, drawLabel, isVisible, line, lineHeight, makeCanvas, oval, rounded,
  snapped, stopped, textWidth, white,
} from '../gfx'
import { clamp, pt, rect, type P, type R } from '../geometry'
import type { Track } from '../model'
import { painting } from '../painting'
import { app } from '../state'
import { partNames, parts, skin, theme, type ArtMatch, type SkinTheme, type State } from '../theme'
import type { View } from '../view'
import { recognizes } from './art'
import { fontFor, sized } from './font'
import { actions, color as hex, skinWindows, type SkinChange, type SkinWindow } from './layout'
import { prelude } from './prelude'

let engine: ReturnType<typeof startEngine> | null = null
async function startEngine() {
  const [{ newQuickJSWASMModuleFromVariant }, { default: variant }] = await Promise.all([
    import('quickjs-emscripten-core'), import('@jitl/quickjs-wasmfile-release-sync'),
  ])
  return newQuickJSWASMModuleFromVariant(variant)
}
export function scriptEngine() {
  engine ??= startEngine().catch(error => {
    engine = null
    throw error
  })
  return engine
}

const allowed = [
  'previous', 'play', 'pause', 'stop', 'playPause', 'next', 'back', 'forward', 'shuffle', 'repeat', 'mute', 'playlist', 'library',
  'video', 'drawer', 'shade', 'eq', 'autoEQ', 'time', 'visualization', 'nextScene',
]

export function skinColor(text: unknown): Color | null {
  const rgb = hex(text)
  if (rgb !== null) return Color.hex(rgb)
  const part = partNames.find(part => parts[part].name === text)
  return part ? skin(parts[part].reference ?? 0xffffff, part) : null
}

type Step = [string, ...unknown[]]

interface Drawing {
  text: string
  steps: Step[]
  isLive: boolean
  keepsContent: boolean
  epoch: number
  isCostly: boolean
  uses: number
}

const longest = 500
const shapes = new Map<string, Path2D>()

function shape(text: string) {
  let path = shapes.get(text)
  if (!path) {
    path = new Path2D(text.length <= 60_000 ? text : '')
    if (shapes.size > 500) shapes.clear()
    shapes.set(text, path)
  }
  return path
}

// A skin's script runs in a bare JavaScript engine. It has no files, network, windows or
// timers of its own. It sees what is playing, moves the skin's parts and draws canvases.
export class SkinScript {
  readonly changes: Partial<Record<SkinWindow, Record<string, SkinChange>>> = {}
  readonly painters = new Set<string>()
  version = 0
  problem: string | null = null
  private readonly calls: Record<'state' | 'fire' | 'tick' | 'draw', QuickJSHandle>
  private stills = new Map<string, HTMLCanvasElement>()
  private drawings = new Map<string, Drawing>()
  private deadline = 0
  private epoch = 0
  private updated = false
  private failures = 0
  private slowDrawings = 0
  private last = 0
  private readonly began = performance.now()
  private running = true
  private responding = false

  static async load(theme: SkinTheme) {
    const text = theme.content.script
    if (!text) return null
    const runtime = (await scriptEngine()).newRuntime()
    runtime.setMemoryLimit(128 << 20)
    runtime.setMaxStackSize(1 << 20)
    return new SkinScript(theme, runtime, runtime.newContext(), text)
  }

  private constructor(
    readonly theme: SkinTheme,
    private readonly runtime: QuickJSRuntime,
    private readonly vm: QuickJSContext,
    text: string,
  ) {
    runtime.setInterruptHandler(() => performance.now() > this.deadline)
    const define = (name: string, body: (...args: QuickJSHandle[]) => QuickJSHandle | void) => {
      const handle = vm.newFunction(name, body)
      vm.setProp(vm.global, name, handle)
      handle.dispose()
    }
    define('__act', (name, value) => {
      this.act(vm.getString(name), JSON.parse(vm.getString(value)))
    })
    define('__tracks', () => vm.newString(JSON.stringify(app.prefs.queue.tracks.slice(0, 2000).map(t => t.title))))
    define('__measure', (text, size, name) => {
      const points = vm.getNumber(size)
      if (!Number.isFinite(points)) return vm.newNumber(0)
      const font = this.font(vm.getString(name), clamp(points, 1, 400))
      return vm.newNumber(Math.ceil(textWidth(vm.getString(text).slice(0, 500), font)))
    })
    this.evaluate(prelude, 'prelude.js')
    const find = (name: string) => vm.getProp(vm.global, name)
    this.calls = { state: find('__state'), fire: find('__fire'), tick: find('__tick'), draw: find('__draw') }
    this.update()
    this.evaluate(text, 'skin.js')
    for (const name of [...this.painters].sort()) {
      if (name === '*' || name === 'text' || name.startsWith('text.')) continue
      if (name.includes(':') || !recognizes(name)) this.report(`draw("${name}") is not a known part`)
    }
    this.fire('start')
  }
  dispose() {
    this.running = false
    this.painters.clear()
    for (const call of Object.values(this.calls)) call.dispose()
    this.vm.dispose()
    this.runtime.dispose()
  }

  private evaluate(code: string, file: string) {
    this.deadline = performance.now() + 1000
    const result = this.vm.evalCode(code, file)
    if (result.error) this.failed(result.error)
    else result.value.dispose()
  }
  private call(name: keyof SkinScript['calls'], args: (string | number)[]): unknown {
    if (!this.running) return undefined
    const { vm } = this
    this.deadline = performance.now() + 250
    const handles = args.map(arg => (typeof arg === 'string' ? vm.newString(arg) : vm.newNumber(arg)))
    const result = vm.callFunction(this.calls[name], vm.undefined, ...handles)
    for (const handle of handles) handle.dispose()
    if (result.error) {
      this.failed(result.error)
      return undefined
    }
    const value = vm.dump(result.value)
    result.value.dispose()
    return value
  }
  private failed(handle: QuickJSHandle) {
    const error = this.vm.dump(handle) as { message?: string; name?: string; stack?: string } | string
    handle.dispose()
    if (typeof error === 'string') return this.report(error)
    const where = /skin\.js:(\d+)/.exec(error?.stack ?? '')
    this.report(`${error?.name ?? 'Error'}: ${error?.message ?? 'stopped'}`, where ? Number(where[1]) : 0)
  }
  private report(text: string, line = 0) {
    if (!this.problem) {
      this.problem = `Script${line ? ` line ${line}` : ''}: ${text}`
      app.flash('Skin ' + this.problem, 8)
    }
    this.failures++
    if (text.includes('interrupted') || this.failures > 20) {
      this.running = false
      this.painters.clear()
    }
  }

  private update() {
    const meter = app.spectrum
    const { prefs } = app
    this.call('state', [
      JSON.stringify({
        status: app.status, title: app.artistAndTitle[1], artist: app.artistAndTitle[0], song: app.nowPlaying ?? '',
        position: app.elapsed, duration: app.duration, volume: prefs.volume, balance: prefs.balance, muted: prefs.muted,
        shuffle: prefs.queue.shuffle, repeat: prefs.queue.loop, eq: prefs.eq, gains: prefs.gains,
        index: prefs.queue.index, count: prefs.queue.tracks.length, levels: [...meter.levels], peaks: [...meter.peaks],
        wave: [...meter.wave], bass: app.skinValue('bass'), mid: app.skinValue('mid'),
        treble: app.skinValue('treble'), level: app.skinValue('level'),
      }),
    ])
    this.updated = true
  }

  // Only a click or key press lets a script do what the matching button does.
  fire(event: string, name = '') {
    this.responding = event === 'click'
    if (this.call('fire', [event, name])) this.epoch++
    this.responding = false
  }
  tick(views: View[]) {
    if (!this.running || performance.now() - this.last <= 30) return
    this.last = performance.now()
    this.update()
    if (this.call('tick', [this.time])) this.epoch++
    if (!this.running) {
      for (const view of views) if (view.drawings.length) view.invalidate()
      return
    }
    for (const view of views) {
      for (const entry of view.drawings) {
        const key = SkinScript.key(entry.name, entry.width, entry.height, entry.state)
        const old = this.drawings.get(key)
        if (!old || !(old.isLive || old.epoch !== this.epoch)) continue
        if (this.render(entry.name, entry.width, entry.height, entry.state, key)?.text !== old.text) {
          view.invalidate(entry.rect.inset(-5))
        }
      }
    }
  }
  private get time() {
    return (performance.now() - this.began) / 1000
  }
  private static key(name: string, width: number, height: number, state: string) {
    return `${name}|${width}|${height}|${state}`
  }
  private render(name: string, width: number, height: number, state: string, key: string): Drawing | null {
    if (!this.updated) this.update()
    const text = this.call('draw', [name, width, height, this.time, state])
    if (typeof text !== 'string') return null
    const old = this.drawings.get(key)
    if (old && old.text === text) {
      old.epoch = this.epoch
      return old
    }
    const [isLive, keepsContent, steps] = JSON.parse(text) as [boolean, boolean, Step[]]
    if (this.drawings.size > 3000) this.drawings.clear()
    const kinds = new Set(steps.map(step => step[0]))
    const drawing = {
      text, steps, isLive, keepsContent, epoch: this.epoch, isCostly: kinds.has('shadow') && !kinds.has('image'), uses: 0,
    }
    this.drawings.set(key, drawing)
    return drawing
  }

  private act(name: string, value: any) {
    switch (name) {
      case 'do': {
        const action = String(value)
        if (!allowed.includes(action) && !(this.responding && actions[action])) {
          this.report(`"${action}" only works while answering a click`)
          return
        }
        setTimeout(() => app.skinAction(action, app.player))
        return
      }
      case 'seek':
        if (app.duration > 0) app.seek(clamp(Number(value), 0, app.duration))
        return
      case 'volume':
        app.changeVolume(Math.floor(clamp(Number(value) || 0, 0, 100)))
        return
      case 'balance':
        app.player.setBalance(Number(value) || 0)
        return
      case 'gain':
        if (Array.isArray(value) && value[0] >= 0 && value[0] <= 10 && Number.isFinite(value[1])) {
          app.player.setGain(Math.floor(value[0]), value[1])
        }
        return
      case 'track':
        if (app.prefs.queue.tracks[Number(value)]) setTimeout(() => app.playAt(Number(value)))
        return
      case 'draw': {
        const part = String(value)
        if (part.startsWith('canvas.')) return
        this.painters.add(part)
        this.theme.artist = this
        return
      }
      case 'message':
        app.flash(String(value).slice(0, 200))
        return
      case 'sound':
        app.playSound(String(value))
        return
      case 'log':
        console.log('Script: ' + value)
        return
      case 'part':
        this.change(value)
    }
  }
  private change(value: any) {
    if (!Array.isArray(value)) return
    const [name, part, options] = value
    const window = name as SkinWindow
    if (!skinWindows.includes(window) || typeof part !== 'string' || typeof options !== 'object' || !options) return
    const all = (this.changes[window] ??= Object.create(null) as Record<string, SkinChange>)
    const old = all[part] ?? {}
    const next: SkinChange = { ...old }
    const number = (key: string, low = -100_000, high = 100_000) => {
      const item = options[key]
      return typeof item === 'number' && Number.isFinite(item) ? clamp(item, low, high) : undefined
    }
    if (typeof options.visible === 'boolean') next.visible = options.visible
    if (options.text !== undefined) next.text = String(options.text).slice(0, 1000)
    next.x = number('x') ?? next.x
    next.y = number('y') ?? next.y
    next.width = number('width', 1, 6000) ?? next.width
    next.height = number('height', 1, 6000) ?? next.height
    next.opacity = number('opacity', 0, 1) ?? next.opacity
    next.turn = number('turn') ?? next.turn
    const frame = number('frame')
    if (frame !== undefined) next.frame = Math.floor(frame)
    if ((Object.keys(next) as (keyof SkinChange)[]).every(key => next[key] === old[key])) return
    all[part] = next
    this.version++
    for (const view of app.surfaces) if (view.skinWindow === window) view.invalidate()
  }

  paint(name: string, r: R, state: State = {}, track: Track | null = null): ArtMatch {
    const text = JSON.stringify(state, Object.keys(state).sort())
    const key = SkinScript.key(name, r.w, r.h, text)
    const known = this.drawings.get(key)
    const drawing =
      known && (known.isLive || known.epoch === this.epoch) ? known : this.render(name, r.w, r.h, text, key)
    if (!drawing) return 'none'
    painting.host?.addDrawing(name, r, text)
    const match = drawing.keepsContent ? 'family' : 'own'
    if (!isVisible(r.inset(-4))) return match
    const subject = track ?? app.current
    const clip = name.startsWith('canvas.') ? r : r.inset(-4)
    drawing.uses++
    if (drawing.isCostly && (!drawing.isLive || drawing.uses > 1) && this.show(drawing, name, r, clip, subject)) {
      return match
    }
    this.draw(drawing.steps, r, clip, subject)
    return match
  }

  // Canvas computes a shadow again each time it is drawn, which is far slower than showing a picture of it.
  private show(drawing_: Drawing, name: string, r: R, clip: R, track: Track | null) {
    const m = cg.getTransform()
    if (m.b !== 0 || m.c !== 0 || m.a <= 0 || m.d <= 0) return false
    const area = snapped(clip)
    const width = Math.round(area.w * m.a)
    const height = Math.round(area.h * m.d)
    if (width <= 0 || height <= 0 || width * height > 4_000_000) return false
    const cover = track ? app.catalog.artId(track) : ''
    const key = `${name}|${width}|${height}|${cover}|${drawing_.text}`
    let image = this.stills.get(key)
    if (!image) {
      image = makeCanvas(width, height)
      const context = image.getContext('2d')!
      context.setTransform(m.a, 0, 0, m.d, -area.x * m.a, -area.y * m.d)
      drawing(context, null, () => this.draw(drawing_.steps, r, clip, track))
      this.stills.set(key, image)
      if (this.stills.size > 300) this.stills.delete(this.stills.keys().next().value!)
    }
    cg.drawImage(image, area.x, area.y, area.w, area.h)
    return true
  }

  private font(name: unknown, size: number) {
    const own = typeof name === 'string' ? theme.content.fonts.get(name) : null
    return sized(own, size) ?? fontFor('text', size) ?? (name === 'bold' ? arialBold(size) : arial(size))
  }

  private draw(steps: Step[], r: R, clip: R, track: Track | null) {
    const start = performance.now()
    let depth = 0
    cg.save()
    cg.beginPath()
    cg.rect(clip.x, clip.y, clip.w, clip.h)
    cg.clip()
    cg.translate(r.x, r.y)
    let ink = white
    let ramp: { colors: Color[]; a: P; b: P; reach: number | null } | null = null
    let width = 1
    const filling = () => {
      if (!ramp) return ink.css
      const { a, b, reach, colors } = ramp
      return stopped(
        reach === null
          ? cg.createLinearGradient(a.x, a.y, b.x, b.y)
          : cg.createRadialGradient(a.x, a.y, 0, a.x, a.y, reach),
        colors,
      )
    }
    const fill = (path: Path2D) => {
      cg.fillStyle = filling()
      cg.fill(path)
    }
    const edge = (path: Path2D) => {
      cg.lineWidth = width
      cg.lineJoin = 'round'
      cg.lineCap = 'round'
      cg.strokeStyle = ink.css
      cg.stroke(path)
    }
    try {
      for (const step of steps) {
        if (performance.now() - start > longest) break
        const n = step.slice(1).map(item => (typeof item === 'number' ? item : 0))
        const colors = () => (Array.isArray(step[1]) ? step[1].flatMap(item => skinColor(item) ?? []) : [])
        switch (step[0]) {
          case 'color':
            ink = (skinColor(step[1]) ?? white).alpha(clamp(n[1], 0, 1))
            ramp = null
            break
          case 'gradient': {
            const list = colors()
            if (list.length > 1) ramp = { colors: list, a: pt(n[1], n[2]), b: pt(n[3], n[4]), reach: null }
            break
          }
          case 'radial': {
            const list = colors()
            if (list.length > 1) ramp = { colors: list, a: pt(n[1], n[2]), b: pt(0, 0), reach: Math.max(0.1, n[3]) }
            break
          }
          case 'width':
            width = Math.max(0.1, n[0])
            break
          case 'rect':
            cg.fillStyle = filling()
            cg.fillRect(n[0], n[1], n[2], n[3])
            break
          case 'box': {
            const path = new Path2D()
            path.rect(n[0], n[1], n[2], n[3])
            edge(path)
            break
          }
          case 'circle':
          case 'ring': {
            const path = oval(rect(n[0] - n[2], n[1] - n[2], 2 * Math.abs(n[2]), 2 * Math.abs(n[2]))).shape
            if (step[0] === 'circle') fill(path)
            else edge(path)
            break
          }
          case 'line':
            line(n[0], n[1], n[2], n[3], ink, width)
            break
          case 'path': {
            const points = Array.isArray(step[1]) ? step[1].map(Number) : []
            if (points.length < 4 || points.length > 40_000) break
            const path = new Path2D()
            path.moveTo(points[0], points[1])
            for (let i = 2; i + 1 < points.length; i += 2) path.lineTo(points[i], points[i + 1])
            if (n[1]) path.closePath()
            if (n[2]) fill(path)
            else edge(path)
            break
          }
          case 'round':
            fill(rounded(rect(n[0], n[1], Math.max(0, n[2]), Math.max(0, n[3])), Math.max(0, n[4])).shape)
            break
          case 'arc': {
            const path = new Path2D()
            const turn = Math.PI / 180
            const from = (n[3] - 90) * turn
            let to = (n[4] - 90) * turn
            while (to < from) to += 2 * Math.PI
            path.arc(n[0], n[1], Math.max(0, n[2]), from, to)
            edge(path)
            break
          }
          case 'shape': {
            const path = new Path2D()
            path.addPath(shape(String(step[1])), new DOMMatrix([n[3], 0, 0, n[3], n[1], n[2]]))
            if (n[4]) fill(path)
            else edge(path)
            break
          }
          case 'clip':
            cg.clip(rounded(rect(n[0], n[1], Math.max(0, n[2]), Math.max(0, n[3])), Math.max(0, n[4])).shape)
            break
          case 'shadow': {
            const shade = skinColor(step[1])
            const m = cg.getTransform()
            const zoom = Math.hypot(m.a, m.b)
            cg.shadowColor = shade ? shade.alpha(clamp(n[4], 0, 1)).css : 'transparent'
            cg.shadowBlur = shade ? clamp(n[1], 0, 200) * zoom : 0
            cg.shadowOffsetX = shade ? n[2] * zoom : 0
            cg.shadowOffsetY = shade ? n[3] * zoom : 0
            break
          }
          case 'text': {
            const text = String(step[1]).slice(0, 500)
            const font = this.font(step[6], clamp(n[3], 1, 400))
            const size = Math.ceil(textWidth(text, font)) + 1
            const room = n[6] > 0 ? Math.min(n[6], size) : size
            const x = n[1] + (n[6] > 0 ? (n[6] - room) * n[4] : -room * n[4])
            drawLabel(text, rect(x, n[2], room, lineHeight(font).height), font, ink, false)
            break
          }
          case 'cover': {
            const image = track && app.catalog.art(track)
            if (!image) break
            const area = rect(n[0], n[1], Math.max(1, n[2]), Math.max(1, n[3]))
            rounded(area, Math.max(0, n[4])).clipped(() => {
              const side = Math.min(image.width / area.w, image.height / area.h)
              const w = area.w * side
              const h = area.h * side
              cg.imageSmoothingQuality = 'high'
              cg.drawImage(image, (image.width - w) / 2, (image.height - h) / 2, w, h, area.x, area.y, area.w, area.h)
            })
            break
          }
          case 'image':
            theme.content.art.get(String(step[1]))?.draw(
              rect(n[1], n[2], Math.max(1, n[3]), Math.max(1, n[4])), undefined, ink)
            break
          case 'blend':
            cg.globalCompositeOperation = n[0] === 1 ? 'lighter' : 'source-over'
            break
          case 'alpha':
            cg.globalAlpha = clamp(n[0], 0, 1)
            break
          case 'push':
            if (depth < 100) {
              cg.save()
              depth++
            }
            break
          case 'pop':
            if (depth > 0) {
              cg.restore()
              depth--
            }
            break
          case 'move':
            cg.translate(n[0], n[1])
            break
          case 'turn':
            cg.rotate((n[0] * Math.PI) / 180)
            break
          case 'zoom':
            cg.scale(n[0], n[1])
        }
      }
    } finally {
      while (depth-- > 0) cg.restore()
      cg.restore()
    }
    this.noteTime(performance.now() - start)
  }

  private noteTime(time: number) {
    if (time > 100) this.slowDrawings++
    if (time <= longest && this.slowDrawings <= 60) return
    this.report('its drawings take too long')
    this.running = false
    this.painters.clear()
  }
}

