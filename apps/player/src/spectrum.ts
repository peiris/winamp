export const bands = 20
export const detail = 256
const floor = -60
const edges = [
  20, 65, 108, 151, 215, 301, 409, 560, 754, 1012, 1357, 1809, 2412, 3187, 4199, 5469, 7106, 9195, 11844, 15202, 19466,
]
const fineEdges = Array.from({ length: detail + 1 }, (_, i) => 25 * (18000 / 25) ** (i / detail))
// Low bands are narrower than a short window can resolve, high bands need its speed.
export const split = 8
export const windowLength = 2048

// Songs whose sound the browser keeps from the page are measured ahead of time, in halves of the wide bands.
export const songEdges = [...edges.slice(1).flatMap((high, i) => [edges[i], Math.sqrt(edges[i] * high)]), edges[bands]]
export const songBands = bands * 2
export const songFrames = 25
export const songRange = 72
export const songSteps = 63

export interface Samples {
  rate: number
  stereo: boolean
  // The newest samples of both channels, twice the short window long.
  read(left: Float32Array<ArrayBuffer>, right: Float32Array<ArrayBuffer>): boolean
}

export class Transform {
  private readonly window: Float32Array
  private readonly scale: number
  private readonly re: Float32Array
  private readonly im: Float32Array
  private readonly cos: Float32Array
  private readonly sin: Float32Array
  private readonly order: Uint32Array
  constructor(readonly count: number) {
    this.window = Float32Array.from({ length: count }, (_, i) => 0.5 - 0.5 * Math.cos((2 * Math.PI * i) / count))
    this.scale = 4 / (count * this.window.reduce((sum, v) => sum + v * v, 0))
    this.re = new Float32Array(count)
    this.im = new Float32Array(count)
    this.cos = Float32Array.from({ length: count / 2 }, (_, i) => Math.cos((2 * Math.PI * i) / count))
    this.sin = Float32Array.from({ length: count / 2 }, (_, i) => -Math.sin((2 * Math.PI * i) / count))
    const bits = Math.log2(count)
    this.order = Uint32Array.from({ length: count }, (_, i) => {
      let flipped = 0
      for (let b = 0; b < bits; b++) if (i & (1 << b)) flipped |= 1 << (bits - 1 - b)
      return flipped
    })
  }
  run(samples: Float32Array) {
    const { count, re, im, cos, sin, order, window } = this
    for (let i = 0; i < count; i++) {
      const from = order[i]
      re[i] = samples[from] * window[from]
      im[i] = 0
    }
    for (let size = 2; size <= count; size *= 2) {
      const half = size / 2
      const step = count / size
      for (let start = 0; start < count; start += size) {
        for (let k = 0; k < half; k++) {
          const a = start + k
          const b = a + half
          const c = cos[k * step]
          const s = sin[k * step]
          const x = re[b] * c - im[b] * s
          const y = re[b] * s + im[b] * c
          re[b] = re[a] - x
          im[b] = im[a] - y
          re[a] += x
          im[a] += y
        }
      }
    }
  }
  private bin(k: number) {
    return this.re[k] * this.re[k] + this.im[k] * this.im[k]
  }
  power(low: number, high: number, rate: number) {
    const perHz = this.count / rate
    const start = low * perHz + 0.5
    const end = Math.min(high * perHz + 0.5, this.count / 2)
    let sum = 0
    for (let k = Math.floor(start); k <= Math.min(this.count / 2 - 1, Math.floor(end)); k++) {
      const share = Math.min(end, k + 1) - Math.max(start, k)
      if (share > 0) sum += share * this.bin(k)
    }
    return sum * this.scale
  }
  density(frequency: number, rate: number) {
    const place = Math.max(1, Math.min(this.count / 2 - 2, (frequency * this.count) / rate))
    const k = Math.floor(place)
    return (this.bin(k) + (this.bin(k + 1) - this.bin(k)) * (place - k)) * this.scale
  }
}

const fresh = () => new Float32Array(windowLength * 2)
const pair = (): [Float32Array, Float32Array] => [new Float32Array(detail), new Float32Array(detail)]
const slack = 768

// A calibrated band meter. Each level is the total power inside its band, so a tone
// reads its own loudness wherever it lands, and 1 is a full-scale sine.
export class Spectrum {
  readonly levels = new Float32Array(bands)
  readonly peaks = new Float32Array(bands)
  readonly wave = new Float32Array(512)
  readonly fine = pair()
  readonly sides = pair()
  readonly finePeaks = new Float32Array(detail)
  measured = false
  fall = 1
  peakFall = 1
  isDetailed = false
  private readonly short = new Transform(windowLength)
  private readonly long = new Transform(windowLength * 2)
  private readonly strongest = new Float32Array(bands)
  private readonly powers = new Float32Array(bands)
  private readonly hold = new Float32Array(bands)
  private readonly fineHold = new Float32Array(detail)
  private readonly finePowers = pair()
  private readonly shown = new Float32Array(512)
  private readonly left = fresh()
  private readonly right = fresh()
  readonly recent: [Float32Array, Float32Array] = [this.left.subarray(windowLength), this.right.subarray(windowLength)]
  private wavePower = 0

  private trace(samples: Float32Array, gain: number) {
    const { wave, shown } = this
    let power = 0
    for (const v of samples) power += v * v
    power *= gain * gain
    if (!Number.isFinite(power) || power <= this.wavePower) return
    this.wavePower = power
    const first = Math.floor((samples.length - (wave.length + slack)) / 2)
    // Line each sweep up with the last one, or a steady note would jump around.
    let best = slack / 2
    if (shown.some(v => v !== 0)) {
      let energy = 0
      for (let i = 0; i < wave.length; i++) energy += samples[first + i] ** 2
      let least = Infinity
      for (let i = 0; i < slack; i++) {
        let match = 0
        for (let j = 0; j < shown.length; j += 2) match += samples[first + i + j] * shown[j]
        const error = energy - (4 * match) / gain
        if (error < least) {
          least = error
          best = i
        }
        energy += samples[first + i + wave.length] ** 2 - samples[first + i] ** 2
      }
    }
    const clip = (v: number) => Math.min(1, Math.max(-1, v * gain))
    for (let i = 0; i < wave.length; i++) wave[i] = clip(samples[first + best + i])
    if (!this.isDetailed) return
    ;[this.left, this.right].forEach((data, side) => {
      const recent = data.subarray(windowLength)
      for (let i = 0; i < detail; i++) this.sides[side][i] = clip(recent[first + best + i * 2])
    })
  }
  private analyze(transform: Transform, samples: Float32Array, from: number, to: number, rate: number, sides: number[], gain: number) {
    transform.run(samples)
    for (let i = from; i < to; i++) {
      const power = transform.power(edges[i], edges[i + 1], rate)
      // Mixing left and right would hide phase-inverted stereo, so show the stronger one.
      if (Number.isFinite(power)) this.strongest[i] = Math.max(this.strongest[i], power)
    }
    if (!this.isDetailed) return
    // Each fine band holds the power of about a third of a wide one, so both read alike on music.
    for (let i = 0; i < detail; i++) {
      const low = fineEdges[i]
      const high = fineEdges[i + 1]
      if (high < edges[split] !== (from === 0)) continue
      const bins = ((high - low) * transform.count) / rate
      const power = bins < 1.5 ? transform.density((low + high) / 2, rate) * bins : transform.power(low, high, rate)
      if (Number.isFinite(power)) for (const side of sides) this.finePowers[side][i] += power * 5 * gain * gain
    }
  }
  private measure(input: Samples | null, gain: number) {
    const { left, right } = this
    if (gain <= 0 || !input || !input.read(left, right)) return
    this.measured = true
    const { rate, stereo } = input
    if (!stereo) right.set(left)
    this.strongest.fill(0)
    const channels = stereo ? [left, right] : [left]
    channels.forEach((data, side) => {
      const sides = stereo ? [side] : [0, 1]
      const recent = data.subarray(windowLength)
      this.trace(recent, gain)
      this.analyze(this.short, recent, split, bands, rate, sides, gain)
      this.analyze(this.long, data, 0, split, rate, sides, gain)
    })
    for (let i = 0; i < bands; i++) this.powers[i] += this.strongest[i] * gain * gain
  }

  reset() {
    this.measured = false
    for (const list of [
      this.levels, this.peaks, this.hold, this.wave, this.shown, this.finePeaks, this.fineHold, ...this.fine, ...this.sides,
    ]) {
      list.fill(0)
    }
  }
  update(input: Samples | null, outgoing: Samples | null, mix: number, step: number) {
    this.measured = false
    this.wavePower = 0
    this.powers.fill(0)
    for (const list of this.finePowers) list.fill(0)
    this.measure(input, mix)
    this.measure(outgoing, 1 - mix)
    if (!this.measured) {
      this.reset()
      return
    }
    if (this.wavePower === 0) this.wave.fill(0)
    this.shown.set(this.wave)
    this.levels.forEach((old, i) => (this.levels[i] = this.fallen(old, this.powers[i], step)))
    this.lift(this.peaks, this.hold, i => this.levels[i], step)
    if (!this.isDetailed) return
    const { fine } = this
    fine.forEach((list, side) => list.forEach((old, i) => (list[i] = this.fallen(old, this.finePowers[side][i], step))))
    this.lift(this.finePeaks, this.fineHold, i => Math.max(fine[0][i], fine[1][i]), step)
  }
  private fallen(old: number, power: number, step: number) {
    const level = 1 - (10 * Math.log10(Math.max(1e-12, power))) / floor
    return Math.max(Math.min(1, Math.max(0, level)), old - step * 2.6 * this.fall)
  }
  private lift(peaks: Float32Array, hold: Float32Array, level: (i: number) => number, step: number) {
    for (let i = 0; i < peaks.length; i++) {
      const value = level(i)
      if (value >= peaks[i]) {
        peaks[i] = value
        hold[i] = 0.25
      } else if (hold[i] > 0) {
        hold[i] -= step
      } else {
        peaks[i] = Math.max(value, peaks[i] - step * 1.2 * this.peakFall)
      }
    }
  }
}
