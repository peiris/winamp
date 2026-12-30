import type { Codecs } from './codecs.js'
import type { Details } from './index'
import { Problem, type Source } from './media'
import { RATE, Synth } from './synth'

interface Event {
  time: number
  status: number
  data: number[] | Uint8Array
}

const LARGEST = 20_000_000
const LONGEST = 24 * 3600
const RINGING = 1.5
const RUN_UP = 1.5
const damaged = () => new Problem('This file is damaged or isn’t music.')

class Reader {
  #at = 0
  constructor(readonly bytes: Uint8Array<ArrayBuffer>) {}
  get left() {
    return this.bytes.length - this.#at
  }
  byte() {
    return this.bytes[this.#at++] ?? 0
  }
  back() {
    this.#at--
  }
  number(size: number) {
    let value = 0
    for (let i = 0; i < size; i++) value = value * 256 + this.byte()
    return value
  }
  variable() {
    let value = 0
    for (let i = 0; i < 4; i++) {
      const byte = this.byte()
      value = value << 7 | byte & 127
      if (byte < 128) break
    }
    return value
  }
  take(size: number) {
    const part = this.bytes.subarray(this.#at, this.#at + size)
    this.#at += size
    return part
  }
}

function readTrack(track: Reader, start: number) {
  const events: Event[] = []
  let time = start
  let status = 0
  while (track.left > 0) {
    time += track.variable()
    const first = track.byte()
    if (first === 0xff) {
      const kind = track.byte()
      const data = track.take(track.variable())
      if (kind === 0x2f) break
      if (kind === 0x51 && data.length === 3) events.push({ time, status: 0x51, data })
    } else if (first === 0xf0 || first === 0xf7) {
      events.push({ time, status: 0xf0, data: track.take(track.variable()) })
    } else {
      if (first >= 0x80) status = first
      else track.back()
      if (status < 0x80 || status >= 0xf0) break
      const kind = status >> 4
      events.push({ time, status, data: kind === 12 || kind === 13 ? [track.byte()] : [track.byte(), track.byte()] })
    }
  }
  return { events, end: time }
}

function parse(bytes: Uint8Array<ArrayBuffer>): { events: Event[]; duration: number } {
  // An .rmi file is a MIDI file inside a RIFF wrapper, and some files carry other bytes in front.
  let start = 0
  while (start < bytes.length && String.fromCharCode(...bytes.subarray(start, start + 4)) !== 'MThd') start++
  const file = new Reader(bytes.subarray(start))
  file.take(4)
  const header = new Reader(file.take(file.number(4)))
  const format = header.number(2)
  header.number(2)
  const division = header.number(2)
  if (file.left <= 0 || !division) throw damaged()
  const all: Event[] = []
  let end = 0
  while (file.left >= 8) {
    const name = file.number(4)
    const track = file.take(file.number(4))
    if (name !== 0x4d54726b) continue
    const read = readTrack(new Reader(track), format === 2 ? end : 0)
    for (const event of read.events) all.push(event)
    end = Math.max(end, read.end)
  }
  all.sort((a, b) => a.time - b.time)
  const frames = 256 - (division >> 8)
  const steady = division & 0x8000 ? 1 / ((frames === 29 ? 29.97 : frames) * (division & 255)) : 0
  let tick = steady || 0.5 / division
  let [time, last] = [0, 0]
  const events: Event[] = []
  for (const event of all) {
    time += (event.time - last) * tick
    last = event.time
    if (event.status !== 0x51) events.push({ ...event, time })
    else if (!steady) tick = (event.data[0] << 16 | event.data[1] << 8 | event.data[2]) / 1e6 / division
  }
  return { events, duration: time + (end - last) * tick + RINGING }
}

export class MidiSource implements Source {
  readonly details: Details
  readonly songs = []
  #events: Event[]
  #length: number
  #synth: Synth
  #frame = 0
  #next = 0

  constructor(codecs: Codecs, instruments: Blob, file: Blob) {
    if (file.size > LARGEST) throw damaged()
    const { events, duration } = parse(new Uint8Array(new FileReaderSync().readAsArrayBuffer(file)))
    if (!(duration > RINGING) || duration > LONGEST) throw damaged()
    this.#events = events
    this.#length = Math.floor(duration * RATE)
    this.#synth = new Synth(codecs, instruments)
    this.details = {
      duration, channels: 2, sampleRate: RATE, kbps: null, format: 'MIDI', tags: {}, hasVideo: false, cover: null,
    }
  }

  read(frames: number) {
    const count = Math.min(frames, this.#length - this.#frame)
    if (count <= 0) return null
    const left = new Float32Array(count)
    const right = new Float32Array(count)
    const time = this.#frame / RATE
    for (let at = 0; at < count;) {
      while (this.#next < this.#events.length && this.#events[this.#next].time * RATE <= this.#frame)
        this.#play(this.#events[this.#next++])
      const event = this.#events[this.#next]
      const gap = event ? Math.max(16, Math.ceil(event.time * RATE) - this.#frame) : Infinity
      const part = Math.min(count - at, gap)
      this.#synth.render(left.subarray(at, at + part), right.subarray(at, at + part))
      at += part
      this.#frame += part
    }
    return { left, right, time }
  }
  #play({ status, data }: Event) {
    if (status === 0xf0) this.#synth.system(data)
    else this.#synth.message(status, data[0], data[1] ?? 0)
  }

  // Earlier events set instruments and volumes, so go through all of them, and hold the notes that are still down.
  seek(seconds: number) {
    const target = Math.min(Math.round(Math.max(0, seconds) * RATE), this.#length)
    const begin = Math.max(0, target / RATE - RUN_UP)
    const held = new Map<number, Event>()
    const pedals = new Array<boolean>(16).fill(false)
    const lifted = new Set<number>()
    this.#synth.reset()
    this.#next = 0
    for (; this.#next < this.#events.length && this.#events[this.#next].time < begin; this.#next++) {
      const event = this.#events[this.#next]
      const { status, data } = event
      const channel = status & 15
      const kind = status >> 4
      const note = channel << 7 | data[0]
      if (status !== 0xf0 && kind === 9 && data[1]) {
        held.set(note, event)
        lifted.delete(note)
      } else if (status !== 0xf0 && (kind === 8 || kind === 9)) {
        if (pedals[channel]) lifted.add(note)
        else held.delete(note)
      } else {
        this.#play(event)
        if (kind !== 11 || data[0] !== 64 && data[0] < 120) continue
        pedals[channel] = data[0] === 64 && data[1] >= 64
        for (const other of [...held.keys()])
          if (other >> 7 === channel && (data[0] === 64 ? !pedals[channel] && lifted.has(other) : data[0] !== 121))
            held.delete(other)
      }
    }
    for (const [note, { time, status, data }] of held) {
      this.#synth.message(status, data[0], data[1], begin - time)
      if (lifted.has(note)) this.#synth.message(0x80 | status & 15, data[0], 0)
    }
    this.#frame = Math.round(begin * RATE)
    if (target > this.#frame) this.read(target - this.#frame)
  }
  async pictures() {
    return []
  }
}
