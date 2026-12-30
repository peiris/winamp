import type { Loop } from './picture'
import { cover, type Pixels } from './picture'

const reach = 3
const corner = 4

export function smooth(path: Loop[]): Loop[] {
  let [left, top, right, bottom] = [Infinity, Infinity, -Infinity, -Infinity]
  for (const loop of path) {
    for (let i = 0; i < loop.length; i += 2) {
      left = Math.min(left, loop[i])
      right = Math.max(right, loop[i])
      top = Math.min(top, loop[i + 1])
      bottom = Math.max(bottom, loop[i + 1])
    }
  }
  left = Math.floor(left)
  top = Math.floor(top)
  const width = Math.ceil(right) - left
  const height = Math.ceil(bottom) - top
  if (!(width >= 1 && width <= 2048 && height >= 1 && height <= 2048)) return path
  const moved = path.map(loop => loop.map((value, i) => value - (i & 1 ? top : left)))
  const cells = cover(moved, width, height, 1, false)
  return loops(width, height, (x, y) => x >= 0 && y >= 0 && x < width && y < height && cells[y * width + x] > 127)
    .map(loop => soften(loop).map((value, i) => value + (i & 1 ? top : left)))
}

export function handleOutline({ width, height, values }: Pixels): Loop[] | null {
  const count = width * height
  if (width <= 5 || height <= 5 || count >= 4096) return null
  const isDrawn = (i: number) => values[i * 4 + 3] > 0.5
  const isLine = (i: number) =>
    isDrawn(i) && values[i * 4] * 0.3 + values[i * 4 + 1] * 0.55 + values[i * 4 + 2] * 0.15 < 0.42
  const isOutside = new Uint8Array(count)
  const open: number[] = []
  const visit = (x: number, y: number) => {
    const i = y * width + x
    if (x < 0 || y < 0 || x >= width || y >= height || isOutside[i] || isLine(i)) return
    isOutside[i] = 1
    open.push(i)
  }
  for (let x = 0; x < width; x++) for (const y of [0, height - 1]) visit(x, y)
  for (let y = 0; y < height; y++) for (const x of [0, width - 1]) visit(x, y)
  while (open.length > 0) {
    const i = open.pop()!
    const x = i % width
    const y = Math.floor(i / width)
    visit(x - 1, y)
    visit(x + 1, y)
    visit(x, y - 1)
    visit(x, y + 1)
  }
  let [drawn, outside, inside] = [0, 0, 0]
  for (let i = 0; i < count; i++) {
    if (!isDrawn(i)) continue
    drawn++
    if (isOutside[i]) outside++
    else if (!isLine(i)) inside++
  }
  if (outside === 0 || outside * 20 >= drawn * 7 || inside * 5 <= drawn * 2) return null
  return loops(width, height, (x, y) => x >= 0 && y >= 0 && x < width && y < height && !isOutside[y * width + x])
    .map(soften)
}

function loops(width: number, height: number, isInside: (x: number, y: number) => boolean): Loop[] {
  const ways = [[1, 0], [0, 1], [-1, 0], [0, -1]]
  const key = (x: number, y: number, way: number) => (y * (width + 1) + x) * 4 + way
  const steps = new Set<number>()
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      if (!isInside(x, y)) continue
      if (!isInside(x, y - 1)) steps.add(key(x, y, 0))
      if (!isInside(x + 1, y)) steps.add(key(x + 1, y, 1))
      if (!isInside(x, y + 1)) steps.add(key(x + 1, y + 1, 2))
      if (!isInside(x - 1, y)) steps.add(key(x, y + 1, 3))
    }
  }
  const result: Loop[] = []
  for (const first of steps) {
    const corners: Loop = []
    let step = first
    do {
      steps.delete(step)
      const way = step & 3
      const x = ((step >> 2) % (width + 1)) + ways[way][0]
      const y = Math.floor((step >> 2) / (width + 1)) + ways[way][1]
      const turn = [way + 1, way, way + 3].map(way => way & 3)
        .find(way => key(x, y, way) === first || steps.has(key(x, y, way)))
      if (turn === undefined) break
      if (turn !== way) corners.push(x, y)
      step = key(x, y, turn)
    } while (step !== first)
    if (corners.length > 6) result.push(corners)
  }
  return result
}

function soften(corners: Loop): Loop {
  const count = corners.length
  const result: Loop = []
  for (let i = 0; i < count; i += 2) {
    const [x, y] = [corners[i], corners[i + 1]]
    const ends = [(i + count - 2) % count, (i + 2) % count].map(at => [corners[at], corners[at + 1]])
    const lengths = ends.map(end => Math.abs(end[0] - x) + Math.abs(end[1] - y))
    if (Math.min(...lengths) >= corner) {
      result.push(x, y)
      continue
    }
    ends.forEach((end, n) => {
      const share = Math.min(lengths[n] / 2, reach) / lengths[n]
      result.push(x + (end[0] - x) * share, y + (end[1] - y) * share)
    })
  }
  return result
}
