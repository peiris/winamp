// Build src/codecs/instruments.bin, the MIDI instruments, from FluidR3_GM.sf2:
// node scripts/instruments.ts FluidR3_GM.sf2
// The file is in https://deb.debian.org/debian/pool/main/f/fluid-soundfont/fluid-soundfont_3.1.orig.tar.gz
// (SHA-256 2621acaa1c78e4abdb24bdd163230cc577e61276936d6aa6e3180582142f0343). Needs ffmpeg with libopus.
import { spawn } from 'node:child_process'
import { readFileSync, writeFileSync } from 'node:fs'
import { availableParallelism } from 'node:os'

const RATE = 48000
const KITS = [0, 8, 16, 24, 25, 32, 40, 48]
const SPACING = 6
const LONGEST = 3
const LONGEST_LOOPED = 4
const BITS = '32k'
const PAN = 17
const ATTENUATION = 48
const INSTRUMENT = 41
const KEYS = 43
const VELOCITIES = 44
const SAMPLE = 53
const LOOPS = 54
const ROOT = 58
const DEFAULTS: Record<number, number> = {
  8: 13500, 21: -12000, 23: -12000, 25: -12000, 26: -12000, 27: -12000, 28: -12000,
  33: -12000, 34: -12000, 35: -12000, 36: -12000, 38: -12000, 56: 100,
}

type Settings = Record<number, number>
interface Region {
  settings: Settings
  low: number
  high: number
  quiet: number
  loud: number
  sample: number
}
interface Zone {
  low: number
  high: number
  layers: Region[]
}
interface Recording {
  audio: Float32Array
  loopStart: number
  loopEnd: number
  rate: number
}

const bytes = readFileSync(process.argv[2])
const chunks = new Map<string, { at: number; size: number }>()
function walk(at: number, end: number) {
  while (at + 8 <= end) {
    const name = bytes.toString('latin1', at, at + 4)
    const size = bytes.readUInt32LE(at + 4)
    if (name === 'RIFF' || name === 'LIST') walk(at + 12, at + 8 + size)
    else chunks.set(name, { at: at + 8, size })
    at += 8 + size + (size & 1)
  }
}
walk(0, bytes.length)

function rows<T>(name: string, size: number, read: (at: number) => T): T[] {
  const chunk = chunks.get(name)!
  return Array.from({ length: chunk.size / size }, (_, i) => read(chunk.at + i * size))
}
const presets = rows('phdr', 38, at => ({
  program: bytes.readUInt16LE(at + 20), bank: bytes.readUInt16LE(at + 22), bag: bytes.readUInt16LE(at + 24),
}))
const instruments = rows('inst', 22, at => bytes.readUInt16LE(at + 20))
const presetBags = rows('pbag', 4, at => bytes.readUInt16LE(at))
const instrumentBags = rows('ibag', 4, at => bytes.readUInt16LE(at))
const presetSettings = rows('pgen', 4, at => [bytes.readUInt16LE(at), bytes.readInt16LE(at + 2)])
const instrumentSettings = rows('igen', 4, at => [bytes.readUInt16LE(at), bytes.readInt16LE(at + 2)])
const samples = rows('shdr', 46, at => ({
  name: bytes.toString('latin1', at, at + 20).replace(/\0.*/s, ''),
  start: bytes.readUInt32LE(at + 20), end: bytes.readUInt32LE(at + 24),
  loopStart: bytes.readUInt32LE(at + 28), loopEnd: bytes.readUInt32LE(at + 32),
  rate: bytes.readUInt32LE(at + 36), root: bytes[at + 40], correction: bytes.readInt8(at + 41),
}))

function zones(first: number, last: number, bags: number[], settings: number[][], target: number): Settings[] {
  let shared: Settings = {}
  const result: Settings[] = []
  for (let bag = first; bag < last; bag++) {
    const own: Settings = Object.fromEntries(settings.slice(bags[bag], bags[bag + 1]))
    if (target in own) result.push({ ...shared, ...own })
    else if (bag === first) shared = own
  }
  return result
}
const range = (settings: Settings, id: number) => {
  const packed = settings[id] ?? 127 << 8
  return [packed & 127, packed >> 8 & 127]
}

function regions(program: number, bank: number): Region[] {
  const index = presets.findIndex(preset => preset.program === program && preset.bank === bank)
  const result: Region[] = []
  for (const outer of zones(presets[index].bag, presets[index + 1].bag, presetBags, presetSettings, INSTRUMENT)) {
    const instrument = outer[INSTRUMENT]
    const inner = zones(
      instruments[instrument], instruments[instrument + 1], instrumentBags, instrumentSettings, SAMPLE)
    for (const settings of inner) {
      const [keys, velocities] = [KEYS, VELOCITIES].map(id => {
        const [a, b] = [range(outer, id), range(settings, id)]
        return [Math.max(a[0], b[0]), Math.min(a[1], b[1])]
      })
      if (keys[0] > keys[1] || velocities[0] > velocities[1]) continue
      const merged = { ...settings }
      for (const [id, value] of Object.entries(outer)) merged[+id] = (merged[+id] ?? DEFAULTS[+id] ?? 0) + value
      const { root, correction } = samples[settings[SAMPLE]]
      merged[ROOT] = settings[ROOT] >= 0 ? settings[ROOT] : root
      merged[52] = (merged[52] ?? 0) + correction
      for (const id of [INSTRUMENT, KEYS, VELOCITIES, SAMPLE]) delete merged[id]
      for (const id of Object.keys(merged)) if (merged[+id] === (DEFAULTS[+id] ?? 0)) delete merged[+id]
      result.push({
        settings: merged, low: keys[0], high: keys[1], quiet: velocities[0], loud: velocities[1],
        sample: settings[SAMPLE],
      })
    }
  }
  return result
}

// Stereo recordings keep their left side, 3 dB louder, in the middle.
function mono(all: Region[]): Region[] {
  const side = (region: Region) => samples[region.sample].name.replace(/[-_ ]*\(?[LR]\)?$/, '')
  const partner = (a: Region, b: Region) => a.sample !== b.sample && side(a) === side(b) && a.low === b.low
    && a.high === b.high && a.quiet === b.quiet && (a.settings[PAN] ?? 0) * (b.settings[PAN] ?? 0) < 0
  return all.flatMap(region => {
    if (!all.some(other => partner(region, other))) return [region]
    if (region.settings[PAN] > 0) return []
    const settings = { ...region.settings, [ATTENUATION]: (region.settings[ATTENUATION] ?? 0) - 75 }
    delete settings[PAN]
    return [{ ...region, settings }]
  })
}

function thin(all: Region[], melodic: boolean): Zone[] {
  const groups = new Map<string, Zone[]>()
  for (const region of all) {
    const key = [region.low, region.high, region.sample].join()
    const same = groups.get(key) ?? groups.set(key, []).get(key)!
    const zone = same.find(({ layers }) => layers.every(l => l.loud < region.quiet || l.quiet > region.loud))
    if (zone) zone.layers.push(region)
    else same.push({ low: region.low, high: region.high, layers: [region] })
  }
  const sorted = [...groups.values()].flat().sort((a, b) => a.low - b.low)
  if (!melodic) return sorted
  const chains: Zone[][] = []
  for (const zone of sorted) {
    const chain = chains.find(chain => chain.at(-1)!.high < zone.low)
    if (chain) chain.push(zone)
    else chains.push([zone])
  }
  const root = (zone: Zone) => zone.layers[0].settings[ROOT]
  // Some instruments stop at their real range, and notes outside it would be silent.
  const lowest = Math.min(...sorted.map(zone => zone.low))
  const highest = Math.max(...sorted.map(zone => zone.high))
  return chains.flatMap(chain => {
    const kept: Zone[] = []
    for (const zone of chain) if (!kept.length || root(zone) - root(kept.at(-1)!) >= SPACING) kept.push(zone)
    const low = chain[0].low === lowest ? 0 : chain[0].low
    const high = chain.at(-1)!.high === highest ? 127 : chain.at(-1)!.high
    return kept.map((zone, i) => ({
      low: i ? Math.ceil((root(kept[i - 1]) + root(zone) + 1) / 2) : low,
      high: i + 1 < kept.length ? Math.ceil((root(zone) + root(kept[i + 1]) + 1) / 2) - 1 : high,
      layers: zone.layers,
    })).filter(zone => zone.low <= zone.high)
  })
}

const pcm = (() => {
  const { at, size } = chunks.get('smpl')!
  return new Int16Array(bytes.buffer.slice(bytes.byteOffset + at, bytes.byteOffset + at + size))
})()

function record(id: number, looped: boolean): Recording {
  const { start, end, loopStart, loopEnd, rate } = samples[id]
  const period = loopEnd - loopStart
  // A whole number of samples per loop keeps short loops in tune, and a longer loop makes that rounding tiny.
  const repeats = looped ? Math.ceil(rate / 10 / period) : 1
  const ratio = looped ? Math.round(period * repeats * RATE / rate) / (period * repeats) : RATE / rate
  const tail = rate / 20
  const length = looped ? loopStart - start + period * repeats + tail : Math.min(end - start, LONGEST * rate)
  const source = (at: number) => {
    if (at < 0) return 0
    if (looped) return pcm[at + start < loopEnd ? at + start : loopStart + (at + start - loopStart) % period]
    return at + start < end ? pcm[at + start] : 0
  }
  const audio = new Float32Array(Math.floor(length * ratio))
  const fade = !looped && end - start > length ? RATE / 2 : 0
  for (let i = 0; i < audio.length; i++) {
    const at = i / ratio
    const middle = Math.floor(at)
    let sum = 0
    for (let j = middle - 15; j <= middle + 16; j++) {
      const x = Math.PI * (at - j)
      const window = 0.5 + 0.5 * Math.cos(x / 17)
      const cut = Math.min(1, ratio)
      sum += source(j) * (x ? Math.sin(x * cut) / x : cut) * window
    }
    audio[i] = sum / 32768 * (fade ? Math.min(1, (audio.length - i) / fade) : 1)
  }
  const first = Math.ceil((loopStart - start) * ratio)
  return {
    audio, rate: rate * ratio, loopStart: looped ? first : 0,
    loopEnd: looped ? first + Math.round(period * repeats * ratio) : 0,
  }
}

function shorten(recording: Recording): Recording {
  const end = LONGEST_LOOPED * RATE
  if (recording.loopEnd <= end * 1.1) return recording
  const { audio } = recording
  const width = RATE / 20
  let best = -Infinity
  let period = 0
  for (let lag = RATE / 4; lag < RATE * 0.75; lag++) {
    let [product, power] = [0, 1e-9]
    for (let i = end - width; i < end; i += 3) {
      product += audio[i] * audio[i - lag]
      power += audio[i - lag] ** 2
    }
    const score = product / Math.sqrt(power)
    if (score > best) [best, period] = [score, lag]
  }
  const short = audio.slice(0, end + width)
  for (let i = 0; i < width; i++) {
    const at = end - width + i
    short[at] += (audio[at - period] - short[at]) * i / width
    short[end + i] = short[end + i - period]
  }
  return { audio: short, rate: recording.rate, loopStart: end - period, loopEnd: end }
}

function encode(audio: Float32Array): Promise<Buffer> {
  const args = [
    '-v', 'error', '-f', 'f32le', '-ar', `${RATE}`, '-ac', '1', '-i', '-', '-c:a', 'libopus', '-b:a', BITS,
    '-application', 'lowdelay', '-f', 'ogg', '-',
  ]
  return new Promise((resolve, reject) => {
    const process = spawn('ffmpeg', args, { stdio: ['pipe', 'pipe', 'inherit'] })
    const parts: Buffer[] = []
    process.stdout.on('data', part => parts.push(part))
    process.on('close', code => (code ? reject(new Error(`ffmpeg stopped with ${code}`)) : resolve(Buffer.concat(parts))))
    process.stdin.end(Buffer.from(audio.buffer))
  })
}

function unpack(ogg: Buffer): Buffer[] {
  const packets: Buffer[] = []
  let part: Buffer[] = []
  for (let at = 0; at < ogg.length;) {
    const count = ogg[at + 26]
    let data = at + 27 + count
    for (let i = 0; i < count; i++) {
      const size = ogg[at + 27 + i]
      part.push(ogg.subarray(data, data + size))
      data += size
      if (size === 255) continue
      packets.push(Buffer.concat(part))
      part = []
    }
    at = data
  }
  return packets
}

const wanted = [
  ...Array.from({ length: 128 }, (_, program) => ({ program, bank: 0 })),
  ...KITS.map(program => ({ program, bank: 128 })),
]
const programs: Record<string, unknown> = {}
const recorded = new Map<string, number>()
const queue: { sample: number; looped: boolean }[] = []
for (const { program, bank } of wanted)
  programs[bank ? `drums ${program}` : program] = thin(mono(regions(program, bank)), !bank).map(zone => {
    const layers = zone.layers.sort((a, b) => a.quiet - b.quiet)
    const [{ settings, sample }] = layers
    const looped = (settings[LOOPS] & 1) === 1
    const key = `${sample} ${looped}`
    if (!recorded.has(key)) {
      recorded.set(key, queue.length)
      queue.push({ sample, looped })
    }
    const changes = layers.slice(1).map(layer => [layer.quiet, Object.fromEntries(
      [...new Set([...Object.keys(settings), ...Object.keys(layer.settings)])]
        .filter(id => settings[+id] !== layer.settings[+id])
        .map(id => [id, layer.settings[+id] ?? DEFAULTS[+id] ?? 0]))])
    return [zone.low, zone.high, layers[0].quiet, layers.at(-1)!.loud, recorded.get(key), settings, ...changes]
  })

const encoded: { data: Buffer; about: number[] }[] = []
let next = 0
let seconds = 0
await Promise.all(Array.from({ length: availableParallelism() }, async () => {
  while (next < queue.length) {
    const index = next++
    const { audio, rate, loopStart, loopEnd } = shorten(record(queue[index].sample, queue[index].looped))
    seconds += audio.length / RATE
    const [head, , ...packets] = unpack(await encode(audio))
    const data = Buffer.concat(packets.flatMap(packet => [Buffer.from([packet.length & 255, packet.length >> 8]), packet]))
    encoded[index] = { data, about: [data.length, head.readUInt16LE(10), audio.length, loopStart, loopEnd, +rate.toFixed(3)] }
  }
}))

const header = Buffer.from(JSON.stringify({ samples: encoded.map(({ about }) => about), programs }))
const size = Buffer.alloc(4)
size.writeUInt32LE(header.length)
const bank = Buffer.concat([size, header, ...encoded.map(({ data }) => data)])
writeFileSync(new URL('../src/codecs/instruments.bin', import.meta.url), bank)
console.log(`${encoded.length} samples, ${Math.round(seconds)} seconds, header ${header.length}, ${bank.length} bytes`)
