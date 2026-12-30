// Build the site, put its assets in the R2 bucket behind assets.winampformac.com and its pages on Vercel.
// Needs the Cloudflare CLI, cf, signed in to the account that has the bucket.
import { execFile, execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync } from 'node:fs'
import { extname, join, relative } from 'node:path'
import { setTimeout } from 'node:timers/promises'
import { promisify } from 'node:util'

const run = promisify(execFile)
const site = join(import.meta.dirname, '..')
const root = join(site, '../..')
const pages = join(site, '.vercel/output/static')
const link = join(root, '.vercel')
const bucket = 'winamp'
const zone = 'winampformac.com'
const env = { ...process.env, CLOUDFLARE_ACCOUNT_ID: '67a4a78ff37ea5d2dad3aef5383a1a72' }

const types: Record<string, string> = {
  '.dmg': 'application/x-apple-diskimage', '.jpg': 'image/jpeg', '.png': 'image/png', '.svg': 'image/svg+xml',
  '.ttf': 'font/ttf', '.txt': 'text/plain; charset=utf-8', '.wasm': 'application/wasm', '.webp': 'image/webp',
  '.woff2': 'font/woff2', '.xml': 'application/xml',
}

const cf = async (...args: string[]) => (await run('cf', args, { env, maxBuffer: 64 << 20 })).stdout
const vercel = (cwd: string, ...args: string[]) =>
  execFileSync('npx', ['--yes', 'vercel', ...args, '--scope', 'peiris'], { cwd, stdio: 'inherit' })

async function stored() {
  const etags = new Map<string, string>()
  for (let last = ''; ; ) {
    const after = last ? ['--start-after', last] : []
    const page = JSON.parse(await cf(
      'r2', 'buckets', 'objects', 'list', '--bucket-name', bucket, '--per-page', '1000', ...after,
    )) as { key: string; etag: string }[]
    for (const { key, etag } of page) etags.set(key, etag)
    if (page.length < 1000) return etags
    last = page.at(-1)!.key
  }
}

async function put(key: string) {
  const type = types[extname(key).toLowerCase()] ?? 'application/octet-stream'
  const args = [
    'r2', 'buckets', 'objects', 'upload', key, '--bucket-name', bucket, '--content-type', type, '--file', join(pages, key),
  ]
  for (let left = 4; ; left--) {
    try {
      return await cf(...args)
    } catch (error) {
      if (!left) throw error
      await setTimeout(1000)
    }
  }
}

async function upload(keys: string[]) {
  const known = await stored()
  const changed = keys.filter(key =>
    createHash('md5').update(readFileSync(join(pages, key))).digest('hex') !== known.get(key))
  const waiting = [...changed]
  const replaced: string[] = []
  const work = async () => {
    for (let key = waiting.pop(); key !== undefined; key = waiting.pop()) {
      await put(key)
      if (known.has(key)) replaced.push(`https://assets.${zone}/${key.split('/').map(encodeURIComponent).join('/')}`)
    }
  }
  const results = await Promise.allSettled(Array.from({ length: 12 }, work))
  for (let i = 0; i < replaced.length; i += 30) {
    await cf('cache', 'purge', '-z', zone, '--force', '--body', JSON.stringify({ files: replaced.slice(i, i + 30) }))
  }
  for (const result of results) if (result.status === 'rejected') throw result.reason
  console.log(`Uploaded ${changed.length} of ${keys.length} assets`)
}

vercel(site, 'pull', '--yes', '--environment', 'production')
vercel(site, 'build', '--prod')

const isAsset = (file: string) =>
  existsSync(join(site, 'public', file)) && !/\.(html|js|css)$/.test(file)
const assets = readdirSync(pages, { recursive: true, withFileTypes: true })
  .filter(entry => entry.isFile())
  .map(entry => relative(pages, join(entry.parentPath, entry.name)))
  .filter(isAsset)
await upload(assets)
for (const file of assets) rmSync(join(pages, file))

// The build names its files from the root of the repository.
if (existsSync(link)) throw new Error(`${link} is in the way`)
try {
  mkdirSync(link)
  cpSync(join(site, '.vercel/project.json'), join(link, 'project.json'))
  cpSync(join(site, '.vercel/output'), join(link, 'output'), { recursive: true, verbatimSymlinks: true })
  vercel(root, 'deploy', '--prebuilt', '--prod')
} finally {
  rmSync(link, { recursive: true, force: true })
}
