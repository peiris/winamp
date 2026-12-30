import { files } from './files'
import { extension, formats, songOf } from './model'
import { audio } from './deck'

const types: Record<string, string> = {
  mp3: 'audio/mpeg', m4a: 'audio/mp4', aac: 'audio/aac', flac: 'audio/flac', wav: 'audio/wav', ogg: 'audio/ogg',
  oga: 'audio/ogg', opus: 'audio/ogg; codecs=opus', mp4: 'video/mp4', m4v: 'video/mp4', mov: 'video/mp4',
  webm: 'video/webm', ogv: 'video/ogg',
}
export function playsNatively(name: string) {
  const type = types[extension(name)]
  return !!type && document.createElement('video').canPlayType(type) !== ''
}

export type Tags = Record<string, string>
export interface Details {
  duration: number | null
  tags: Tags
  gain: number | null
  rating: number | null
  picture: Blob | null
  kbps: number | null
  rate: number | null
  channels: number
}

const text = (value: unknown) => (value === undefined || value === null ? '' : String(value).trim().slice(0, 5000))
const numbered = (no?: number, of?: number) => (no ? no + (of ? '/' + of : '') : '')

const timed = (lines: { text: string; timestamp?: number }[] = []) =>
  lines.map(({ text, timestamp = 0 }) =>
    `[${Math.floor(timestamp / 60_000)}:${((timestamp % 60_000) / 1000).toFixed(2).padStart(5, '0')}]${text}`).join('\n')

export async function readDetails(url: string): Promise<Details | null> {
  const name = files.name(url)
  const blob = await files.quiet(url)
  if (!blob) return null
  if (playsNatively(name) || (formats.sound.includes(extension(name)) && songOf(url) === undefined)) {
    try {
      const { parseBlob } = await import('music-metadata')
      const { common, format } = await parseBlob(blob, { duration: true })
      const picture = common.picture?.[0]
      const stars = common.rating?.[0]?.rating
      const tags: Tags = {
        title: text(common.title), artist: text(common.artist), album: text(common.album),
        albumArtist: text(common.albumArtist), year: text(common.date?.slice(0, 4) ?? common.year),
        track: numbered(common.trackNumber, common.trackTotal), disc: numbered(common.discNumber, common.discTotal), genre: text(common.genres?.join(', ')),
        comment: text(common.comments?.[0]?.text), lyrics: text(common.lyrics?.[0]?.text) || timed(common.lyrics?.[0]?.syncText),
      }
      return {
        duration: format.duration ?? null,
        tags: Object.fromEntries(Object.entries(tags).filter(([, value]) => value)),
        gain: common.replayGainTrackGain?.dB ?? null,
        rating: stars ? Math.round(stars * 5) : null,
        picture: picture ? new Blob([new Uint8Array(picture.data)], { type: picture.format }) : null,
        kbps: format.bitrate ? Math.round(format.bitrate / 1000) : null,
        rate: format.sampleRate ?? null,
        channels: format.numberOfChannels ?? 2,
      }
    } catch {
      if (playsNatively(name)) return null
    }
  }
  try {
    const { openDecoder, handles } = await import('./codecs/index')
    if (!handles(name)) return null
    const decoder = await openDecoder(blob, name, songOf(url))
    const { duration, tags, cover, kbps, sampleRate, channels } = decoder.details
    decoder.close()
    return { duration, tags, gain: null, rating: null, picture: cover, kbps, rate: sampleRate, channels }
  } catch {
    return null
  }
}

const rest = () => new Promise(resolve => setTimeout(resolve))

function weighting(rate: number) {
  const shape = (frequency: number, q: number) => {
    const k = Math.tan((Math.PI * frequency) / rate)
    const a0 = 1 + k / q + k * k
    return { k, a0, a1: (2 * (k * k - 1)) / a0, a2: (1 - k / q + k * k) / a0 }
  }
  const q = 0.7071752369554196
  const shelf = shape(1681.974450955533, q)
  const { k } = shelf
  const high = 10 ** (3.999843853973347 / 20)
  const band = high ** 0.4996667741545416
  const pass = shape(38.13547087602444, 0.5003270373238773)
  return [
    [(high + (band * k) / q + k * k) / shelf.a0, (2 * (k * k - high)) / shelf.a0, (high - (band * k) / q + k * k) / shelf.a0,
      shelf.a1, shelf.a2],
    [1, -2, 1, pass.a1, pass.a2],
  ]
}

// Integrated loudness from ITU-R BS.1770-4, the measurement behind Replay Gain 2.
export async function measureLoudness(blob: Blob): Promise<{ loudness: number; peak: number } | null> {
  if (blob.size > 80 << 20) return null
  const sound = await audio().decodeAudioData(await blob.arrayBuffer()).catch(() => null)
  if (!sound) return null
  const step = Math.floor(sound.sampleRate / 10)
  const powers = new Float64Array(Math.floor(sound.length / step))
  let peak = 0
  for (let channel = 0; channel < Math.min(2, sound.numberOfChannels); channel++) {
    const data = sound.getChannelData(channel)
    const [first, second] = weighting(sound.sampleRate)
    let [a1, a2, b1, b2, c1, c2] = [0, 0, 0, 0, 0, 0]
    for (let i = 0; i < powers.length; i++) {
      let sum = 0
      for (let at = i * step; at < (i + 1) * step; at++) {
        const x = data[at]
        const y = first[0] * x + first[1] * a1 + first[2] * a2 - first[3] * b1 - first[4] * b2
        const z = second[0] * y + second[1] * b1 + second[2] * b2 - second[3] * c1 - second[4] * c2
        ;[a2, a1, b2, b1, c2, c1] = [a1, x, b1, y, c1, z]
        peak = Math.max(peak, Math.abs(x))
        sum += z * z
      }
      powers[i] += sum / step
      if (i % 200 === 199) await rest()
    }
  }
  if (powers.length < 4) return null
  const blocks = Array.from({ length: powers.length - 3 }, (_, i) => (powers[i] + powers[i + 1] + powers[i + 2] + powers[i + 3]) / 4)
  const level = (power: number) => -0.691 + 10 * Math.log10(Math.max(power, 1e-12))
  const average = (list: number[]) => list.reduce((sum, v) => sum + v, 0) / Math.max(1, list.length)
  const heard = blocks.filter(block => level(block) > -70)
  if (!heard.length) return null
  const gate = level(average(heard)) - 10
  const loudness = level(average(heard.filter(block => level(block) > gate)))
  return Number.isFinite(loudness) ? { loudness, peak } : null
}
