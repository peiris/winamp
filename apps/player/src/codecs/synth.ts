import type { Codecs } from './codecs.js'

export const RATE = 48000

const BLOCK = 64
const MOST_VOICES = 160
const VOLUME = 0.66
const DRUMS = 9

// Generator numbers of the SoundFont 2 format, which the instrument bank keeps.
const MOD_LFO_TO_PITCH = 5
const VIBRATO_TO_PITCH = 6
const MOD_ENVELOPE_TO_PITCH = 7
const FILTER_CUTOFF = 8
const FILTER_RESONANCE = 9
const MOD_LFO_TO_FILTER = 10
const MOD_ENVELOPE_TO_FILTER = 11
const MOD_LFO_TO_VOLUME = 13
const REVERB = 16
const PAN = 17
const MOD_LFO_DELAY = 21
const MOD_LFO_RATE = 22
const VIBRATO_DELAY = 23
const VIBRATO_RATE = 24
const MOD_ENVELOPE = 25
const VOLUME_ENVELOPE = 33
const FIXED_KEY = 46
const FIXED_VELOCITY = 47
const ATTENUATION = 48
const COARSE_TUNE = 51
const FINE_TUNE = 52
const CENTS_PER_KEY = 56
const EXCLUSIVE = 57
const ROOT = 58

const DEFAULTS = new Map([
  [FILTER_CUTOFF, 13500], [MOD_LFO_DELAY, -12000], [VIBRATO_DELAY, -12000], [CENTS_PER_KEY, 100], [ROOT, 60],
  ...[0, 1, 2, 3, 5].flatMap(stage => [MOD_ENVELOPE, VOLUME_ENVELOPE].map(first => [first + stage, -12000] as const)),
])

type Settings = Record<number, number>
type Zone = [
  low: number, high: number, quiet: number, loud: number, sample: number, settings: Settings,
  ...changes: [quiet: number, settings: Settings][],
]
interface Header {
  samples: [size: number, skip: number, count: number, loopStart: number, loopEnd: number, rate: number][]
  programs: Record<string, Zone[]>
}
interface Sample {
  audio: Float32Array
  loopStart: number
  loopEnd: number
  rate: number
}

const seconds = (cents: number) => 2 ** (cents / 1200)
const hertz = (cents: number) => 8.176 * 2 ** (cents / 1200)
// The hardware these instruments were made on applies 40% of a zone's own attenuation, and synthesisers copy that.
const OWN_ATTENUATION = 0.4
const loudness = (value: number) => value > 0 ? -400 * Math.log10(value / 127) : 1440

class Bank {
  #header: Header
  #offsets: number[] = []
  #samples: Sample[] = []
  #reader = new FileReaderSync()

  constructor(private codecs: Codecs, private file: Blob) {
    const size = new DataView(this.#reader.readAsArrayBuffer(file.slice(0, 4))).getUint32(0, true)
    this.#header = JSON.parse(this.#reader.readAsText(file.slice(4, 4 + size)))
    let at = 4 + size
    for (const [size] of this.#header.samples) {
      this.#offsets.push(at)
      at += size
    }
  }
  zones(program: number, drums: boolean) {
    const { programs } = this.#header
    return drums ? programs[`drums ${program}`] ?? programs[`drums ${program & ~7}`] ?? programs['drums 0'] : programs[program]
  }
  sample(index: number): Sample {
    if (this.#samples[index]) return this.#samples[index]
    const [size, skip, count, loopStart, loopEnd, rate] = this.#header.samples[index]
    const start = this.#offsets[index]
    const data = this.codecs._malloc(size)
    this.codecs.HEAPU8.set(new Uint8Array(this.#reader.readAsArrayBuffer(this.file.slice(start, start + size))), data)
    const output = this.codecs._web_opus(data, size, skip + count)
    const audio = this.codecs.HEAPF32.slice(output / 4 + skip, output / 4 + skip + count)
    this.codecs._free(data)
    this.codecs._free(output)
    return this.#samples[index] = { audio, loopStart, loopEnd, rate }
  }
}

class Channel {
  program = 0
  drums = false
  volume = 100
  expression = 127
  pan = 64
  modulation = 0
  pressure = 0
  reverb = 40
  bend = 0
  bendRange = 2
  tuning = 0
  pedal = false
  parameter = 0x3fff
  parameterValue = 0

  resetControllers() {
    this.expression = 127
    this.modulation = this.pressure = this.bend = 0
    this.pedal = false
    this.parameter = 0x3fff
  }
}

class Envelope {
  stage = 0
  value = 0
  #left: number
  #times: number[]
  #sustain: number

  constructor(get: (id: number) => number, first: number, key: number, sustain: number) {
    const scale = (stage: number, id: number) => seconds(get(first + stage) + (60 - key) * get(id))
    this.#times = [
      seconds(get(first)), seconds(get(first + 1)), scale(2, first + 6), scale(3, first + 7), Infinity, seconds(get(first + 5)),
    ]
    this.#sustain = sustain
    this.#left = this.#times[0]
  }
  release() {
    if (this.stage === 1) this.value = this.value > 0 ? Math.max(0, 1 + Math.log10(this.value) / 5) : 0
    this.stage = 5
  }
  advance(time: number) {
    while (time > 0 && this.stage < 3 && this.#left <= time) {
      time -= this.#left
      this.stage++
      this.value = this.stage === 1 ? 0 : 1
      this.#left = this.#times[this.stage]
    }
    if (this.stage < 3) {
      this.#left -= time
      if (this.stage === 1) this.value = 1 - this.#left / this.#times[1]
    } else if (this.stage === 3) {
      this.value -= time / this.#times[3]
      if (this.value <= this.#sustain) [this.stage, this.value] = [4, this.#sustain]
    } else if (this.stage === 5) {
      this.value = Math.max(0, this.value - time / Math.max(0.008, this.#times[5]))
    }
  }
}

function wave(time: number, rate: number) {
  const phase = time > 0 ? time * rate % 1 : 0
  return phase < 0.25 ? phase * 4 : phase < 0.75 ? 2 - phase * 4 : phase * 4 - 4
}

class Voice {
  held = false
  released = false
  done = false
  age = 0
  power = 1
  readonly exclusive: number
  #sample: Sample
  #looped: boolean
  #volume: Envelope
  #shape: Envelope
  #position = 0
  #cents: number
  #attenuation: number
  #pan: number
  #modLfoRate: number
  #modLfoDelay: number
  #vibratoRate: number
  #vibratoDelay: number
  #left = 0
  #right = 0
  #first = 0
  #second = 0
  #started = false

  constructor(readonly channel: Channel, readonly key: number, velocity: number, sample: Sample, private settings: Settings) {
    const get = this.#get
    this.#sample = sample
    this.#looped = sample.loopEnd > sample.loopStart
    const played = get(FIXED_KEY) || key
    this.#cents = (played - get(ROOT)) * get(CENTS_PER_KEY) + get(COARSE_TUNE) * 100 + get(FINE_TUNE)
    this.#attenuation = OWN_ATTENUATION * get(ATTENUATION) + loudness(get(FIXED_VELOCITY) || velocity)
    this.#volume = new Envelope(get, VOLUME_ENVELOPE, played, 1 - Math.min(1000, Math.max(0, get(VOLUME_ENVELOPE + 4))) / 1000)
    this.#shape = new Envelope(get, MOD_ENVELOPE, played, 1 - Math.min(1000, Math.max(0, get(MOD_ENVELOPE + 4))) / 1000)
    this.#pan = get(PAN)
    this.#modLfoRate = hertz(get(MOD_LFO_RATE))
    this.#modLfoDelay = seconds(get(MOD_LFO_DELAY))
    this.#vibratoRate = hertz(get(VIBRATO_RATE))
    this.#vibratoDelay = seconds(get(VIBRATO_DELAY))
    this.exclusive = get(EXCLUSIVE)
  }
  #get = (id: number) => this.settings[id] ?? DEFAULTS.get(id) ?? 0

  release() {
    this.released = true
    this.held = false
    this.#volume.release()
    this.#shape.release()
  }
  choke() {
    this.release()
    this.settings = { ...this.settings, [VOLUME_ENVELOPE + 5]: -8000 }
    this.#volume = Object.assign(new Envelope(this.#get, VOLUME_ENVELOPE, this.key, 0), { value: this.#volume.value, stage: 5 })
  }
  #speed(vibrato: number, tremor: number) {
    const { channel } = this
    const cents = this.#cents + channel.tuning + channel.bend * channel.bendRange * 100
      + vibrato * (this.#get(VIBRATO_TO_PITCH) + (channel.modulation + channel.pressure) / 127 * 50)
      + tremor * this.#get(MOD_LFO_TO_PITCH) + this.#shape.value * this.#get(MOD_ENVELOPE_TO_PITCH)
    return this.#sample.rate / RATE * 2 ** (cents / 1200)
  }
  #wrap() {
    const { loopStart, loopEnd } = this.#sample
    if (this.#looped && this.#position >= loopEnd)
      this.#position = loopStart + (this.#position - loopStart) % (loopEnd - loopStart)
  }
  skip(time: number) {
    this.#position += time * RATE * this.#speed(0, 0)
    this.#wrap()
    this.age += time
    this.#volume.advance(time)
    this.#shape.advance(time)
  }

  render(left: Float32Array, right: Float32Array, room: Float32Array, count: number) {
    const get = this.#get
    const { channel } = this
    const time = count / RATE
    this.age += time
    this.#volume.advance(time)
    this.#shape.advance(time)
    const vibrato = wave(this.age - this.#vibratoDelay, this.#vibratoRate)
    const tremor = wave(this.age - this.#modLfoDelay, this.#modLfoRate)
    const envelope = this.#volume
    // The attack rises evenly in amplitude, and everything after it falls evenly in decibels.
    const level = envelope.stage < 2 ? envelope.value : envelope.value ? 10 ** ((envelope.value - 1) * 5) : 0
    const loss = this.#attenuation + loudness(channel.volume) + loudness(channel.expression) + tremor * get(MOD_LFO_TO_VOLUME)
    this.power = level * 10 ** (-loss / 200)
    if (envelope.stage > 2 && this.power < 1e-5) this.done = true
    const angle = Math.min(1, Math.max(0, (this.#pan + (channel.pan - 64) / 63 * 500) / 1000 + 0.5)) * Math.PI / 2
    const [toLeft, toRight] = [Math.cos(angle) * this.power, Math.sin(angle) * this.power]
    if (!this.#started) {
      this.#started = true
      if (envelope.stage > 1 || envelope.value > 0.5) [this.#left, this.#right] = [toLeft, toRight]
    }
    const [leftStep, rightStep] = [(toLeft - this.#left) / count, (toRight - this.#right) / count]
    const reverb = Math.min(1, get(REVERB) / 1000 + channel.reverb / 127 * 0.2)
    const speed = this.#speed(vibrato, tremor)

    const cutoff = get(FILTER_CUTOFF) + tremor * get(MOD_LFO_TO_FILTER) + this.#shape.value * get(MOD_ENVELOPE_TO_FILTER)
    const filtered = cutoff < 13500
    // A state variable filter stays steady while its envelope sweeps it.
    const turn = Math.tan(Math.PI * Math.min(0.45, hertz(Math.max(1500, cutoff)) / RATE))
    const resonance = 10 ** ((get(FILTER_RESONANCE) / 10 - 3.01) / 20)
    const [a1, volume] = [1 / (1 + turn * (turn + 1 / resonance)), 1 / Math.sqrt(Math.max(1, resonance))]
    const [a2, a3] = [turn * a1, turn * turn * a1]

    const { audio, loopEnd } = this.#sample
    const end = this.#looped ? loopEnd : audio.length - 3
    let [position, first, second, gainLeft, gainRight] = [this.#position, this.#first, this.#second, this.#left, this.#right]
    for (let i = 0; i < count; i++) {
      if (position >= end) {
        if (!this.#looped) {
          this.done = true
          break
        }
        this.#position = position
        this.#wrap()
        position = this.#position
      }
      const at = position | 0
      const x = position - at
      const a = at ? audio[at - 1] : 0
      const b = audio[at]
      const c = audio[at + 1]
      const d = audio[at + 2]
      let value = b + 0.5 * x * (c - a + x * (2 * a - 5 * b + 4 * c - d + x * (3 * (b - c) + d - a)))
      if (filtered) {
        const high = value - second
        const band = a1 * first + a2 * high
        const low = second + a2 * first + a3 * high
        first = 2 * band - first
        second = 2 * low - second
        value = low * volume
      }
      gainLeft += leftStep
      gainRight += rightStep
      left[i] += value * gainLeft
      right[i] += value * gainRight
      room[i] += value * (gainLeft + gainRight) * reverb
      position += speed
    }
    this.#position = position
    this.#first = first
    this.#second = second
    this.#left = toLeft
    this.#right = toRight
  }
}

class Line {
  #data: Float32Array
  #at = 0
  #low = 0
  constructor(size: number) {
    this.#data = new Float32Array(size)
  }
  comb(input: number, feedback: number, damping: number) {
    const output = this.#data[this.#at]
    this.#low = output * (1 - damping) + this.#low * damping
    this.#data[this.#at] = input + this.#low * feedback
    if (++this.#at === this.#data.length) this.#at = 0
    return output
  }
  pass(input: number) {
    const stored = this.#data[this.#at]
    this.#data[this.#at] = input + stored * 0.5
    if (++this.#at === this.#data.length) this.#at = 0
    return stored - input
  }
}

// The delays of Freeverb, a public domain design by Jezar at Dreampoint, in samples at 44100 Hz.
const COMBS = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617]
const PASSES = [556, 441, 341, 225]
const SPREAD = 23

class Room {
  #sides = [0, SPREAD].map(spread => {
    const line = (size: number) => new Line(Math.round((size + spread) * RATE / 44100))
    return { combs: COMBS.map(line), passes: PASSES.map(line) }
  })
  render(input: Float32Array, outputs: Float32Array[], count: number) {
    for (const [side, { combs, passes }] of this.#sides.entries())
      for (let i = 0; i < count; i++) {
        // A tiny offset keeps the fading tail out of the very slow range of near-zero numbers.
        const sound = input[i] * 0.03 + 1e-18
        let sum = 0
        for (const comb of combs) sum += comb.comb(sound, 0.82, 0.25)
        for (const pass of passes) sum = pass.pass(sum)
        outputs[side][i] += sum
      }
  }
}

function limit(channel: Float32Array, volume: number, count: number) {
  for (let i = 0; i < count; i++) {
    const value = channel[i] * volume
    const over = Math.abs(value) - 0.7
    channel[i] = over > 0 ? Math.sign(value) * (0.7 + 0.29 * Math.tanh(over / 0.29)) : value
  }
}

export class Synth {
  #bank: Bank
  #channels: Channel[] = []
  #voices: Voice[] = []
  #room = new Room()
  #input = new Float32Array(BLOCK)
  #volume = VOLUME

  constructor(codecs: Codecs, instruments: Blob) {
    this.#bank = new Bank(codecs, instruments)
    this.reset()
  }
  reset() {
    this.#voices = []
    this.#volume = VOLUME
    this.#room = new Room()
    this.#channels = Array.from({ length: 16 }, () => new Channel())
    this.#channels[DRUMS].drums = true
  }

  render(left: Float32Array, right: Float32Array) {
    for (let at = 0; at < left.length; at += BLOCK) {
      const count = Math.min(BLOCK, left.length - at)
      const outputs = [left.subarray(at, at + count), right.subarray(at, at + count)]
      this.#input.fill(0)
      for (const voice of this.#voices) voice.render(outputs[0], outputs[1], this.#input, count)
      this.#voices = this.#voices.filter(voice => !voice.done)
      this.#room.render(this.#input, outputs, count)
      for (const output of outputs) limit(output, this.#volume, count)
    }
  }

  system(data: ArrayLike<number>) {
    const bytes = Array.from(data)
    if (bytes[0] === 0x7e && bytes[2] === 9 || bytes[0] === 0x41 && bytes[2] === 0x42 && bytes[5] === 0 && bytes[6] === 0x7f)
      this.reset()
    else if (bytes[0] === 0x7f && bytes[2] === 4 && bytes[3] === 1) this.#volume = VOLUME * (bytes[5] / 127) ** 2
    else if (bytes[0] === 0x41 && bytes[2] === 0x42 && (bytes[5] & 0xf0) === 0x10 && bytes[6] === 0x15) {
      // Roland numbers the parts with channel 10 first.
      const part = bytes[5] & 15
      this.#channels[part ? part > 9 ? part : part - 1 : DRUMS].drums = bytes[7] > 0
    }
  }

  message(status: number, a: number, b: number, age = 0) {
    const channel = this.#channels[status & 15]
    switch (status >> 4) {
      case 8: return this.#stop(channel, a)
      case 9: return b ? this.#start(channel, a, b, age) : this.#stop(channel, a)
      case 11: return this.#control(channel, a, b)
      case 12: channel.program = a; break
      case 13: channel.pressure = a; break
      case 14: channel.bend = ((b << 7 | a) - 8192) / 8192
    }
  }
  #start(channel: Channel, key: number, velocity: number, age: number) {
    this.#stop(channel, key)
    for (const [low, high, quiet, loud, sample, settings, ...changes] of this.#bank.zones(channel.program, channel.drums)) {
      if (key < low || key > high || velocity < quiet || velocity > loud) continue
      const change = changes.findLast(([quiet]) => quiet <= velocity)?.[1]
      const voice = new Voice(channel, key, velocity, this.#bank.sample(sample), { ...settings, ...change })
      if (voice.exclusive)
        for (const other of this.#voices)
          if (other.channel === channel && other.exclusive === voice.exclusive && other.age > 0) other.choke()
      if (age > 0) voice.skip(age)
      this.#voices.push(voice)
    }
    if (this.#voices.length <= MOST_VOICES) return
    const rank = (voice: Voice) => voice.power * (voice.released ? 0.1 : 1) * (voice.age ? 1 : 10)
    this.#voices = this.#voices.sort((a, b) => rank(b) - rank(a)).slice(0, MOST_VOICES)
  }
  #stop(channel: Channel, key: number) {
    for (const voice of this.#voices) {
      if (voice.channel !== channel || voice.key !== key || voice.released) continue
      if (channel.pedal) voice.held = true
      else voice.release()
    }
  }
  #control(channel: Channel, id: number, value: number) {
    switch (id) {
      case 0:
        // Yamaha marks a drum channel with these banks.
        if (value >= 126) channel.drums = true
        break
      case 1: channel.modulation = value; break
      case 6: this.#parameter(channel, value << 7); break
      case 38: this.#parameter(channel, channel.parameterValue & 0x3f80 | value); break
      case 7: channel.volume = value; break
      case 10: channel.pan = value; break
      case 11: channel.expression = value; break
      case 64:
        channel.pedal = value >= 64
        if (!channel.pedal) for (const voice of this.#voices) if (voice.channel === channel && voice.held) voice.release()
        break
      case 91: channel.reverb = value; break
      case 98: case 99: channel.parameter = 0x3fff; break
      case 100: channel.parameter = channel.parameter & 0x3f80 | value; break
      case 101: channel.parameter = channel.parameter & 127 | value << 7; break
      case 120:
        for (const voice of this.#voices) if (voice.channel === channel) voice.choke()
        break
      case 121: channel.resetControllers(); break
      case 123: case 124: case 125: case 126: case 127:
        for (const voice of this.#voices) if (voice.channel === channel && !voice.released) voice.release()
    }
  }
  #parameter(channel: Channel, value: number) {
    channel.parameterValue = value
    const [coarse, fine] = [value >> 7, value & 127]
    if (channel.parameter === 0) channel.bendRange = coarse + fine / 100
    else if (channel.parameter === 1) channel.tuning = channel.tuning - channel.tuning % 100 + (value - 8192) / 81.92
    else if (channel.parameter === 2) channel.tuning = (coarse - 64) * 100
  }
}
