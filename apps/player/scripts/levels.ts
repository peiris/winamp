// Build src/levels/*.bin, how loud each default song is in 40 bands over time, from a folder of the songs
// named by their YouTube id, such as BLZWkjBXfN8.m4a:
// node scripts/levels.ts folder
// Needs ffmpeg.
import { execFileSync } from 'node:child_process'
import { mkdirSync, readdirSync, writeFileSync } from 'node:fs'
import { availableParallelism } from 'node:os'
import { join, parse } from 'node:path'
import { Worker, isMainThread, workerData } from 'node:worker_threads'
import { gzipSync } from 'node:zlib'
import { runnerImport } from 'vite'

const target = join(import.meta.dirname, '../src/levels')
const rate = 44100

async function measure(folder: string, names: string[]) {
  const { module } = await runnerImport<typeof import('../src/spectrum')>(join(import.meta.dirname, '../src/spectrum.ts'))
  const { Transform, songBands, songEdges, songFrames, songRange, songSteps, split, windowLength } = module
  const short = new Transform(windowLength)
  const long = new Transform(windowLength * 2)
  for (const name of names) {
    const sound = execFileSync(
      'ffmpeg',
      ['-v', 'error', '-i', join(folder, name), '-f', 'f32le', '-ac', '2', '-ar', String(rate), '-'],
      { maxBuffer: 2 ** 30 },
    )
    const samples = new Float32Array(sound.buffer, sound.byteOffset, sound.length / 4)
    const length = samples.length / 2
    const count = Math.floor((length / rate) * songFrames)
    const levels = new Uint8Array(count * songBands)
    const heard = new Float32Array(windowLength * 2)
    for (let frame = 0; frame < count; frame++) {
      const end = Math.round((frame * rate) / songFrames)
      const powers = new Float64Array(songBands)
      for (const side of [0, 1]) {
        for (let i = 0; i < heard.length; i++) heard[i] = samples[(end - heard.length + i) * 2 + side] ?? 0
        long.run(heard)
        short.run(heard.subarray(windowLength))
        for (let band = 0; band < songBands; band++) {
          const transform = band < split * 2 ? long : short
          powers[band] = Math.max(powers[band], transform.power(songEdges[band], songEdges[band + 1], rate))
        }
      }
      powers.forEach((power, band) => {
        const level = 1 + (10 * Math.log10(Math.max(1e-12, power))) / songRange
        levels[band * count + frame] = Math.round(Math.min(1, Math.max(0, level)) * songSteps)
      })
    }
    writeFileSync(join(target, parse(name).name + '.bin'), gzipSync(levels, { level: 9 }))
  }
}

if (isMainThread) {
  const folder = process.argv[2]
  const names = readdirSync(folder)
  const count = Math.min(names.length, Math.max(1, Math.floor(availableParallelism() / 2)))
  mkdirSync(target, { recursive: true })
  for (let i = 0; i < count; i++) {
    new Worker(import.meta.filename, { workerData: { folder, names: names.filter((_, at) => at % count === i) } })
  }
} else {
  await measure(workerData.folder, workerData.names)
}
