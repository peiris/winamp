import { rect, type R } from '../geometry'
import { Shape, solve, styles, type Box, type Fit, type Patch, type Search, type Task } from './letters'
import type { Pixels } from './picture'

export interface Label {
  words: string[]
  files: string[]
  area: R
  row?: string
  isTitle?: boolean
  isIcon?: boolean
}

const decoys = ['MIX', 'WXM', 'BAND', 'HALT', 'FILE', 'SEEK', 'TREBLE', 'VOLUMES', 'EXHIBITS', 'MANHATTAN']
const limit = 0.75
const fewest = 6

class Solver {
  private workers: Worker[] = []
  private jobs = new Map<number, { done: (fits: Fit[]) => void; run: () => Fit[] }>()
  private count = 0

  constructor() {
    if (typeof document !== 'undefined' || typeof Worker === 'undefined') return
    for (let i = 0; i < Math.min(8, navigator.hardwareConcurrency - 1); i++) {
      try {
        const worker = new Worker(new URL('./letters.worker.ts', import.meta.url), { type: 'module' })
        worker.onmessage = ({ data }: MessageEvent<{ id: number; fits: Fit[] }>) => {
          this.jobs.get(data.id)?.done(data.fits)
          this.jobs.delete(data.id)
        }
        worker.onerror = () => this.close()
        this.workers.push(worker)
      } catch {
        break
      }
    }
  }
  close() {
    for (const worker of this.workers) worker.terminate()
    this.workers = []
    for (const { done, run } of this.jobs.values()) done(run())
    this.jobs.clear()
  }
  async fit(search: Search, tasks: Task[]) {
    const found: Promise<Fit[]>[] = []
    for (const task of tasks) {
      const run = () => solve(search, [task])
      if (this.workers.length === 0) {
        await new Promise(done => setTimeout(done))
        found.push(Promise.resolve(run()))
        continue
      }
      const id = this.count++
      found.push(new Promise(done => this.jobs.set(id, { done, run })))
      this.workers[id % this.workers.length].postMessage({ id, search, tasks: [task] })
    }
    return (await Promise.all(found)).flat().sort((a, b) => a.miss - b.miss)
  }
}

export class Mark {
  constructor(
    private readonly shape: Shape,
    private readonly box: Box,
    private readonly ink: [number, number, number],
    private readonly area: R,
  ) {}

  erase({ width, height, values }: Pixels) {
    const { x, y, w, h } = this.area
    const cover = this.shape.cover(this.box, w, h)
    const hidden = new Set<number>()
    for (let row = 0; row < h; row++) {
      for (let column = 0; column < w; column++) {
        if (cover[row * w + column] <= 0.04) continue
        for (let near = Math.max(0, column - 1); near <= Math.min(w - 1, column + 1); near++) {
          hidden.add((y + row) * width + x + near)
        }
      }
    }
    const order = [...hidden].sort((a, b) => a - b)
    const known = new Set<number>()
    for (let round = 0; round < 200; round++) {
      for (const i of order) {
        const px = i % width
        const py = Math.floor(i / width)
        const near: number[] = []
        if (px > 0) near.push(i - 1)
        if (px < width - 1) near.push(i + 1)
        if (py > 0) near.push(i - width)
        if (py < height - 1) near.push(i + width)
        const open = near.filter(n => !hidden.has(n) || known.has(n))
        if (open.length === 0) continue
        for (let c = 0; c < 3; c++) {
          values[i * 4 + c] = open.reduce((sum, n) => sum + values[n * 4 + c], 0) / open.length
        }
        known.add(i)
      }
    }
  }
  draw({ width, values }: Pixels, factor: number) {
    const { x, y, w, h } = this.area
    const cover = this.shape.cover(this.box, w, h, factor)
    for (let row = 0; row < h * factor; row++) {
      for (let column = 0; column < w * factor; column++) {
        const share = cover[row * w * factor + column]
        const i = ((y * factor + row) * width + x * factor + column) * 4
        for (let c = 0; c < 3; c++) values[i + c] += (this.ink[c] - values[i + c]) * share
      }
    }
  }
}

function findBox([first, ...others]: Patch[]): Box | null {
  const { w, h } = first
  if (w <= 5 || h <= 4) return null
  const change = new Float32Array(w * h)
  for (const { colors } of [first, ...others]) {
    for (let y = 0; y < h; y++) {
      for (let x = 1; x < w - 1; x++) {
        const i = y * w + x
        change[i] += Math.hypot(
          ...[0, 1, 2].map(c => colors[i * 3 - 3 + c] + colors[i * 3 + 3 + c] - colors[i * 3 + c] * 2),
        )
      }
    }
  }
  const rows = Array.from({ length: h }, (_, y) => change.subarray(y * w, (y + 1) * w).reduce((a, b) => a + b, 0))
  const most = Math.max(...rows)
  if (!(most > 0.05)) return null
  let y0 = rows.indexOf(most)
  let y1 = y0
  while (y0 > 0 && rows[y0 - 1] > most * 0.4) y0--
  while (y1 < h - 1 && rows[y1 + 1] > most * 0.4) y1++
  const columns = Array.from({ length: w }, (_, x) => {
    let sum = 0
    for (let y = y0; y <= y1; y++) sum += change[y * w + x]
    return sum
  })
  const least = Math.max(...columns) * 0.3
  const x0 = columns.findIndex(value => value > least)
  const x1 = columns.findLastIndex(value => value > least)
  return x1 - x0 > 2 ? { x0, y0, x1: x1 + 1, y1: y1 + 1 } : null
}

function isSmoothed(patches: Patch[], { box, plates, inks }: Fit) {
  let [between, solid] = [0, 0]
  patches.forEach(({ w, h, colors }, n) => {
    for (let y = Math.floor(box.y0); y < Math.min(h, Math.ceil(box.y1)); y++) {
      for (let x = Math.floor(box.x0); x < Math.min(w, Math.ceil(box.x1)); x++) {
        let [length, along] = [0, 0]
        for (let c = 0; c < 3; c++) {
          const plate = plates[n][c][(y + 1) * (w + 2) + x + 1]
          const span = inks[n][c] - plate
          length += span * span
          along += (colors[(y * w + x) * 3 + c] - plate) * span
        }
        if (length <= 0.01) continue
        if (along / length > 0.75) solid++
        else if (along / length > 0.25) between++
      }
    }
  })
  return between > solid
}

interface Found {
  label: Label
  patches: Patch[]
  fits: Fit[]
}

export async function readLabels(labels: Label[], pictures: Map<string, Pixels>) {
  const solver = new Solver()
  try {
    return await read(solver, labels, pictures)
  } finally {
    solver.close()
  }
}

async function read(solver: Solver, labels: Label[], pictures: Map<string, Pixels>) {
  const fit = (
    patches: Patch[], words: string[], start: Box | null, chosen = styles().map((_, i) => i), isGiven = true,
    slack = 1.5,
  ) =>
    start
      ? solver.fit({ patches, start, isGiven, slack }, words.flatMap(word => chosen.map(style => ({ word, style }))))
      : Promise.resolve([])
  const look = async (label: Label): Promise<Found | null> => {
    const cut = ({ x, y, w, h }: R) =>
      label.files.flatMap((file): Patch[] => {
        const picture = pictures.get(file)
        if (!picture) return []
        const { values } = picture.cropped(x, y, w, h)
        const colors = new Float32Array(w * h * 3)
        for (let i = 0; i < w * h; i++) for (let c = 0; c < 3; c++) colors[i * 3 + c] = values[i * 4 + c]
        return [{ w, h, colors }]
      })
    let { area } = label
    let patches = cut(area)
    if (patches.length !== label.files.length || patches.length === 0) return null
    const { words, isIcon, isTitle } = label
    let start: Box | null = null
    if (isIcon) {
      start = { x0: 3, y0: 1.75, x1: 6.5, y1: 4 }
    } else {
      start = findBox(patches)
      if (!start) return null
      if (isTitle) {
        const left = Math.max(0, Math.floor(start.x0 - 2.5))
        const top = Math.max(0, Math.floor(start.y0 - 0.5))
        const right = Math.min(area.w, Math.ceil(start.x1 + 2.5))
        const bottom = Math.min(area.h, Math.ceil(start.y1 + 0.5))
        area = rect(area.x + left, area.y + top, right - left, bottom - top)
        patches = cut(area)
        start = { x0: start.x0 - left, y0: start.y0 - top, x1: start.x1 - left, y1: start.y1 - top }
      }
    }
    const lengths = words.map(word => word.length)
    const others = isIcon ? [] : decoys.filter(word =>
      word.length >= Math.min(...lengths) - 1 && word.length <= Math.max(...lengths) + 1 && !words.includes(word))
    let fits = await fit(patches, [...words, ...others], start, isIcon ? [0] : undefined, isIcon)
    if (isIcon) {
      const wider = await fit(patches, words, { x0: 2.5, y0: 0.5, x1: 6.5, y1: 3.5 }, [0])
      fits = [...fits, ...wider].sort((a, b) => a.miss - b.miss)
    }
    const best = fits[0]
    if (!best || best.miss >= limit || !words.includes(best.word) || !(isIcon || isSmoothed(patches, best))) return null
    return { label: { ...label, area }, patches, fits: fits.filter(({ word }) => words.includes(word)) }
  }
  let found = (await Promise.all(labels.map(look))).filter(item => item !== null)

  for (const isTitle of [false, true]) {
    const group = found.filter(({ label }) => Boolean(label.isTitle) === isTitle && !label.isIcon)
    for (const row of new Set(group.flatMap(({ label }) => label.row ?? []))) {
      const members = group.filter(({ label }) => label.row === row)
      const costs = Array.from({ length: Math.min(...members.map(({ label }) => label.words.length)) }, (_, n) =>
        members.reduce(
          (sum, { label, fits }) => sum + (fits.find(({ word }) => word === label.words[n])?.miss ?? 2), 0,
        ),
      )
      const form = costs.indexOf(Math.min(...costs))
      if (form < 0) continue
      for (const item of members) item.fits = item.fits.filter(({ word }) => word === item.label.words[form])
    }
    const words = group.map(({ fits }) => fits[0]?.word)
    const costs = styles().map((_, style) =>
      group.reduce(
        (sum, { fits }, i) => sum + (fits.find(fit => fit.style === style && fit.word === words[i])?.miss ?? 2), 0,
      ),
    )
    if (group.length === 0) continue
    const style = costs.indexOf(Math.min(...costs))
    await Promise.all(group.map(async item => {
      const best = item.fits[0]
      if (!best) return
      const alike = await fit(item.patches, [best.word], best.box, [style], true, 0)
      item.fits = [...alike.filter(({ miss }) => miss < best.miss * 1.5), best]
    }))
  }
  const plain = found.filter(({ label }) => !label.isTitle && !label.isIcon).length
  if (plain < fewest || found.filter(({ label }) => label.isIcon).length < 6) {
    found = found.filter(({ label }) => !label.isIcon)
  }
  if (plain < fewest) {
    found = found.filter(({ label, fits }) => label.isTitle || (fits[0] && fits[0].miss <= limit / 2))
  }
  found = found.filter(({ fits }) => fits.length > 0)
  const lines = Map.groupBy(found, ({ label: { isTitle, area } }) => `${Boolean(isTitle)} ${area.y} ${area.h}`)
  for (const line of lines.values()) {
    if (line.length <= 2) continue
    const middle = (values: number[]) => values.sort((a, b) => a - b)[values.length >> 1]
    const y0 = middle(line.map(({ fits }) => fits[0].box.y0))
    const y1 = middle(line.map(({ fits }) => fits[0].box.y1))
    for (const { fits } of line) fits[0] = { ...fits[0], box: { ...fits[0].box, y0, y1 } }
  }
  const marks = new Map<string, Mark[]>()
  for (const { label, fits: [{ word, style, box, inks }] } of found) {
    const shape = Shape.of(word, styles()[style])
    if (!shape) continue
    label.files.forEach((file, i) => {
      const list = marks.get(file) ?? []
      list.push(new Mark(shape, box, inks[i], label.area))
      marks.set(file, list)
    })
  }
  return { marks, isRendered: plain >= fewest }
}
