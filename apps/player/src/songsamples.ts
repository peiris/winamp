import { songBands, songEdges, songFrames, songRange, songSteps, split, windowLength, type Samples } from './spectrum'

type Levels = (time: number, band: number) => number

const measured = import.meta.glob<string>('./levels/*.bin', { query: '?url', import: 'default', eager: true })

const rate = 44100
const loop = 2 ** 15
const partials = 24

const weights = [windowLength * 2, windowLength].map(count => {
  const window = Float32Array.from({ length: count }, (_, i) => (0.5 - 0.5 * Math.cos((2 * Math.PI * i) / count)) ** 2)
  return { window, sum: window.reduce((sum, v) => sum + v, 0) }
})

function random(seed: number) {
  return () => {
    seed = (seed + 0x6d2b79f5) | 0
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 2 ** 32
  }
}

let shared: Float32Array[] | null = null
function noises() {
  if (shared) return shared
  const next = random(1)
  const cosine = Float32Array.from({ length: loop }, (_, i) => Math.cos((2 * Math.PI * i) / loop))
  shared = Array.from({ length: songBands }, (_, band) => {
    const first = Math.ceil((songEdges[band] * loop) / rate)
    const last = Math.max(first, Math.floor((songEdges[band + 1] * loop) / rate))
    const noise = new Float32Array(loop)
    const count = Math.min(partials, last - first + 1)
    for (let i = 0; i < count; i++) {
      const pitch = Math.round(first + ((i + next()) * (last - first)) / count)
      const phase = Math.floor(next() * loop)
      for (let at = 0; at < loop; at++) noise[at] += cosine[(pitch * at + phase) & (loop - 1)]
    }
    return noise
  })
  return shared
}

async function readLevels(address: string): Promise<Levels> {
  const reply = await fetch(address)
  if (!reply.ok || !reply.body) throw new Error('No levels')
  const plain = reply.body.pipeThrough(new DecompressionStream('gzip'))
  const levels = new Uint8Array(await new Response(plain).arrayBuffer())
  const count = levels.length / songBands
  return (time, band) => {
    const place = Math.min(count - 1, Math.max(0, time * songFrames))
    const frame = Math.floor(place)
    const from = levels[band * count + frame]
    const to = levels[band * count + Math.min(count - 1, frame + 1)]
    return (from + (to - from) * (place - frame)) / songSteps
  }
}

// A steady beat that is always the same for the same song, for songs nobody has measured.
function inventLevels(video: string): Levels {
  const next = random([...video].reduce((hash, letter) => Math.imul(hash, 31) + letter.charCodeAt(0), 7))
  const step = 60 / (92 + next() * 40) / 4
  const kicks = [[0, 4, 8, 12], [0, 7, 10], [0, 3, 8, 11], [0, 6, 8, 14]][Math.floor(next() * 4)]
  const notes = Array.from({ length: 32 }, () => 9 + Math.floor(next() * 18))
  const strengths = Array.from({ length: 16 }, () => 0.86 + next() * 0.14)
  const since = (place: number, steps: number[]) =>
    Math.min(...steps.map(start => (((place - start) % 16) + 16) % 16)) * step
  const near = (band: number, middle: number, width: number) => Math.exp(-(((band - middle) / width) ** 2))
  return (time, band) => {
    const place = time / step
    const note = Math.floor(place / 2)
    const sway = Math.sin(time * 0.9 + band * 0.7) * 0.03 + Math.sin(time * 2.3 + band * 1.9) * 0.03
    const kick = 0.3 * near(band, 4, 5) * Math.exp(-since(place, kicks) * 8)
    const snare = 0.24 * near(band, 25, 9) * Math.exp(-since(place, [4, 12]) * 11)
    const hat = 0.22 * near(band, 36, 5) * Math.exp(-(place % 2) * step * 16)
    const tune = 0.2 * near(band, notes[note % 32], 1.6) * Math.exp(-(place - note * 2) * step * 4)
    const strength = strengths[Math.floor(place / 128) % 16]
    return Math.min(1, strength * (0.7 - band * 0.0105 + sway + kick + snare + hat + tune))
  }
}

// Stands in for a sound that the browser plays but does not let the page read.
export class SongSamples implements Samples {
  readonly rate = rate
  readonly stereo = true
  private levels: Levels | null = null

  constructor(video: string, private readonly clock: () => number) {
    const address = measured[`./levels/${video}.bin`]
    if (address) void readLevels(address).catch(() => inventLevels(video)).then(levels => (this.levels = levels))
    else this.levels = inventLevels(video)
  }

  read(left: Float32Array<ArrayBuffer>, right: Float32Array<ArrayBuffer>) {
    const { levels } = this
    if (!levels) return false
    const time = this.clock()
    left.fill(0)
    right.fill(0)
    noises().forEach((noise, band) => {
      const level = levels(time, band)
      if (level <= 0) return
      const power = 10 ** (((level - 1) * songRange) / 10)
      const { window, sum } = weights[band < split * 2 ? 0 : 1]
      for (const [side, output] of [left, right].entries()) {
        const start = Math.floor(time * rate) + (side && band >= songBands / 2 ? loop / 3 | 0 : 0)
        const skip = output.length - window.length
        let heard = 0
        for (let i = 0; i < window.length; i++) heard += window[i] * noise[(start + skip + i) & (loop - 1)] ** 2
        const gain = Math.sqrt((power * sum) / (2 * heard))
        for (let i = 0; i < output.length; i++) output[i] += gain * noise[(start + i) & (loop - 1)]
      }
    })
    return true
  }
}
