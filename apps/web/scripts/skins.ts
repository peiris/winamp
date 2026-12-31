// Copy the skins into public/skins, and write a version for screens in public/skins/light. Skins are drawn
// at four pixels per point. The player shows two on a Retina screen until someone makes it larger.
import { createHash } from 'node:crypto'
import { constants, copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs'
import { availableParallelism } from 'node:os'
import { join } from 'node:path'
import { crc32, deflateRawSync } from 'node:zlib'
import sharp from 'sharp'

type Json = Record<string, unknown>

const source = join(import.meta.dirname, '../../../packages/skins')
const remastered = join(import.meta.dirname, '../../../packages/remastered-skins')
const target = join(import.meta.dirname, '../public/skins')
const cache = join(import.meta.dirname, '../node_modules/.cache/skins')
const quality = 90

const isObject = (value: unknown): value is Json => typeof value === 'object' && value !== null && !Array.isArray(value)

function halved(input: Buffer, width: number, height: number) {
  const [w, h] = [Math.ceil(width / 2), Math.ceil(height / 2)]
  const output = Buffer.alloc(w * h * 4)
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      let [red, green, blue, alpha, count] = [0, 0, 0, 0, 0]
      for (let row = y * 2; row < Math.min(height, y * 2 + 2); row++) {
        for (let column = x * 2; column < Math.min(width, x * 2 + 2); column++) {
          const i = (row * width + column) * 4
          const a = input[i + 3]
          red += input[i] * a
          green += input[i + 1] * a
          blue += input[i + 2] * a
          alpha += a
          count++
        }
      }
      if (!alpha) continue
      const o = (y * w + x) * 4
      output[o] = Math.round(red / alpha)
      output[o + 1] = Math.round(green / alpha)
      output[o + 2] = Math.round(blue / alpha)
      output[o + 3] = Math.round(alpha / count)
    }
  }
  return { output, w, h }
}

async function lighten(files: Map<string, Buffer>) {
  const json = JSON.parse(files.get('skin.json')!.toString()) as Json
  const art = isObject(json.art) ? json.art : {}
  const uses = new Map<string, Json[]>()
  for (const [name, value] of Object.entries(art)) {
    if (value === 'none') continue
    const options: Json = isObject(value) ? value : { image: value }
    if (isObject(value)) art[name] = options
    const image = String(options.image)
    uses.set(image, [...(uses.get(image) ?? []), options])
  }
  const isDense = [...uses.values()].flat().some(({ scale }) => Number(scale) >= 4)
  if (!isDense) return
  await Promise.all([...uses].map(async ([name, options]) => {
    const file = files.get(name)
    if (!file || !/\.(webp|png)$/i.test(name) || options.some(({ smooth }) => smooth === false)) return
    const picture = sharp(file)
    const { pages = 1 } = await picture.metadata()
    if (pages > 1) return
    const { data, info } = await picture.ensureAlpha().raw().toBuffer({ resolveWithObject: true })
    const { width, height } = info
    const isExact = options.some(({ slice, tile }) => slice || tile)
    if (isExact && (width % 2 || height % 2)) return
    const isUneven = ({ frames = 1, direction }: Json) =>
      Number(frames) > 1 && (direction === 'across' ? width : height) / Number(frames) % 2 !== 0
    if (options.some(isUneven)) return
    const { output, w, h } = halved(data, width, height)
    const raw = () => sharp(output, { raw: { width: w, height: h, channels: 4 } })
    const small = await raw().webp({ quality, alphaQuality: 100, smartSubsample: true, effort: 5 }).toBuffer()
    const exact = await raw().webp({ lossless: true, effort: 5 }).toBuffer()
    files.set(name, small.length < exact.length ? small : exact)
    for (const option of options) {
      if (option.scale !== undefined || option.slice || option.tile) option.scale = Number(option.scale ?? 1) / 2
      if (Array.isArray(option.slice)) option.slice = option.slice.map(edge => Number(edge) / 2)
    }
  }))
  files.set('skin.json', Buffer.from(JSON.stringify(json)))
}

function zipped(files: Map<string, Buffer>) {
  const parts: Buffer[] = []
  const index: Buffer[] = []
  let at = 0
  for (const [name, data] of files) {
    const packed = deflateRawSync(data, { level: 9 })
    const isPacked = packed.length < data.length * 0.95
    const body = isPacked ? packed : data
    const path = Buffer.from(name)
    const head = Buffer.alloc(30)
    head.writeUInt32LE(0x04034b50, 0)
    head.writeUInt16LE(20, 4)
    head.writeUInt16LE(0x800, 6)
    head.writeUInt16LE(isPacked ? 8 : 0, 8)
    head.writeUInt32LE(crc32(data), 14)
    head.writeUInt32LE(body.length, 18)
    head.writeUInt32LE(data.length, 22)
    head.writeUInt16LE(path.length, 26)
    const entry = Buffer.alloc(46)
    entry.writeUInt32LE(0x02014b50, 0)
    entry.writeUInt16LE(20, 4)
    head.copy(entry, 6, 4, 30)
    entry.writeUInt32LE(at, 42)
    parts.push(head, path, body)
    index.push(entry, path)
    at += head.length + path.length + body.length
  }
  const list = Buffer.concat(index)
  const end = Buffer.alloc(22)
  end.writeUInt32LE(0x06054b50, 0)
  end.writeUInt16LE(files.size, 8)
  end.writeUInt16LE(files.size, 10)
  end.writeUInt32LE(list.length, 12)
  end.writeUInt32LE(at, 16)
  return Buffer.concat([...parts, list, end])
}

const recipe = readFileSync(import.meta.filename)

async function build(name: string) {
  copyFileSync(join(source, name + '.wampskin'), join(target, name + '.wampskin'))
  const folder = join(source, name)
  const files = new Map(readdirSync(folder, { recursive: true, withFileTypes: true })
    .filter(entry => entry.isFile() && !entry.name.startsWith('.') && !entry.name.endsWith('.md'))
    .map(entry => join(entry.parentPath, entry.name))
    .sort()
    .map(path => [path.slice(folder.length + 1), readFileSync(path)]))
  const hash = createHash('sha256').update(recipe)
  for (const [path, data] of files) hash.update(`${path} ${data.length} `).update(data)
  const kept = join(cache, hash.digest('hex'))
  if (!existsSync(kept)) {
    await lighten(files)
    writeFileSync(kept, zipped(files))
  }
  copyFileSync(kept, join(target, 'light', name + '.wampskin'))
}

rmSync(target, { recursive: true, force: true })
mkdirSync(join(target, 'light'), { recursive: true })
mkdirSync(cache, { recursive: true })
mkdirSync(join(target, 'remastered'))
// Cloudflare's API refuses to store a file whose name has two dots in a row.
for (const file of readdirSync(remastered).filter(file => file.endsWith('.msz'))) {
  copyFileSync(join(remastered, file), join(target, 'remastered', file.replace(/\.\.msz$/, '.msz')), constants.COPYFILE_FICLONE)
}
const names = readdirSync(source).filter(file => file.endsWith('.wampskin')).map(file => file.slice(0, -'.wampskin'.length))
await Promise.all(Array.from({ length: Math.min(4, availableParallelism()) }, async () => {
  for (let name = names.pop(); name !== undefined; name = names.pop()) await build(name)
}))
