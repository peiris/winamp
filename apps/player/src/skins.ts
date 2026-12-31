import remastered from '../../../packages/remastered-skins/skins.json'
import { confirm, Progress, tell } from './dialog'
import { files } from './files'
import { extension, nameOf, stem } from './model'
import { Archive } from './skin/archive'
import { SkinError } from './skin/art'
import { SkinFile, type Reader } from './skin/file'
import { scriptEngine } from './skin/script'
import { app } from './state'
import { builtIn, installed, setInstalled, themes, type SkinTheme } from './theme'

export const packages = ['wampskin', 'wsz', 'msz', 'wal']

interface Saved {
  json: string
  files: Map<string, Blob>
  // The version on the site. Null for a skin from someone's own file.
  stamp?: string | null
  isLight?: boolean
}
interface Source {
  json: string
  read: Reader
  isLight?: boolean
}
interface Decoded {
  source: Source
  theme: Promise<SkinTheme>
}

const root = '../../mac/Skins/'
const texts = import.meta.glob<string>('../../mac/Skins/*/skin.json', { eager: true, query: '?raw', import: 'default' })
const pictures = import.meta.glob<string>(['../../mac/Skins/**/*', '!../../mac/Skins/*/skin.json', '!**/*.md'], {
  eager: true, query: '?url', import: 'default',
})
const bundled: [string, Source][] = Object.entries(texts).map(([path, json]) => {
  const folder = path.slice(root.length).split('/')[0]
  return [
    folder,
    {
      json,
      async read(file) {
        const reply = await fetch(pictures[`${root}${folder}/${file}`])
        if (!reply.ok) throw new Error()
        return reply.blob()
      },
    },
  ]
})

const isRemastered = (key: string) => remastered.includes(key)
const addressOf = (key: string, isLight: boolean) => {
  const [folder, type] = isRemastered(key) ? ['remastered/', 'msz'] : [isLight ? 'light/' : '', 'wampskin']
  return `${import.meta.env.VITE_ASSETS ?? ''}/skins/${folder}${encodeURIComponent(key.replace(/\.$/, ''))}.${type}`
}
const mostDecoded = 14

const stampOf = ({ headers }: Response) => headers.get('etag') ?? headers.get('last-modified') ?? ''

export class Skins {
  private readonly sources = new Map<string, Source>(bundled)
  private readonly coming = new Map<string, Promise<Saved>>()
  private readonly decoded = new Map<string, Decoded>()
  private readonly checked = new Set<string>()
  private soon: string[] = []
  private fetching = 0

  isOwn(theme: SkinTheme) {
    return !!theme.key && !bundled.some(([key]) => key === theme.key)
  }

  async load() {
    for (const [key, saved] of await files.all<Saved>('skins')) this.sources.set(key, this.source(saved))
    setInstalled([...this.sources].flatMap(([key, { json }]) => {
      try {
        return [new SkinFile(json).outline(key)]
      } catch {
        return []
      }
    }))
  }
  private source({ json, files, isLight }: Saved): Source {
    return {
      json, isLight,
      read: async path => {
        const blob = files.get(path)
        if (!blob) throw new Error()
        return blob
      },
    }
  }
  find(name: string) {
    return themes.find(theme => theme.key === name || (!theme.key && theme.name === name)) ?? builtIn[0]
  }
  // Reads the skin that is about to be shown and lets go of the last one.
  async open(theme: SkinTheme): Promise<SkinTheme> {
    if (theme.isLoaded || !theme.key) return theme
    const source = this.sources.get(theme.key)!
    const fresh = await this.decode(theme.key, source)
    this.replace(fresh)
    const { warnings } = new SkinFile(source.json)
    if (warnings[0]) app.flash('Skin: ' + warnings[0], 8)
    return fresh
  }
  private decode(key: string, source: Source) {
    let entry = this.decoded.get(key)
    if (entry?.source !== source) entry = { source, theme: new SkinFile(source.json).theme(key, source.read) }
    this.decoded.delete(key)
    this.decoded.set(key, entry)
    for (const old of this.decoded.keys()) {
      if (this.decoded.size <= mostDecoded) break
      this.decoded.delete(old)
    }
    entry.theme.catch(() => {
      if (this.decoded.get(key) === entry) this.decoded.delete(key)
    })
    return entry.theme
  }
  private replace(fresh: SkinTheme) {
    const others = installed.filter(skin => skin.key !== fresh.key).map(skin => {
      const source = skin.isLoaded && skin.key ? this.sources.get(skin.key) : null
      return source ? new SkinFile(source.json).outline(skin.key!) : skin
    })
    setInstalled([...others, fresh])
  }
  async remove(theme: SkinTheme) {
    if (!this.isOwn(theme) || !(await confirm('Remove Skin', `Remove “${theme.name}” from this browser?`, 'Remove'))) return
    await app.selectTheme(builtIn[0])
    this.sources.delete(theme.key!)
    this.decoded.delete(theme.key!)
    setInstalled(installed.filter(skin => skin.key !== theme.key))
    await files.delete('skins', theme.key!)
    app.player.themes.select(app.themeIndex)
  }

  private async unpack(file: File, report: (step: string, share: number) => void): Promise<Saved & { note: string | null }> {
    let type = extension(file.name)
    let data: Blob = file
    if (type === 'wsz' || type === 'msz' || type === 'wal') {
      const { convertSkin, redrawn } = await import('./import/index')
      const better = type === 'wsz' ? await redrawn(file, share => report('Downloading the 3D version...', share * 0.8)) : null
      if (better) [type, data] = ['msz', better]
      const { files, note } = await convertSkin(data, type as 'wsz' | 'msz' | 'wal', stem(file.name), share =>
        report('Redrawing the pictures...', share))
      const json = files.get('skin.json')
      if (!json) throw new SkinError('There is no skin.json in this skin')
      return { json: await json.text(), files, note }
    }
    const archive = await Archive.open(data)
    const inside = archive.names.find(name => nameOf(name) === 'skin.json' && !name.startsWith('__MACOSX'))
    if (inside === undefined) throw new SkinError('There is no skin.json in this skin')
    const folder = inside.slice(0, -'skin.json'.length)
    const json = new TextDecoder().decode(await archive.read(inside))
    const wanted = new SkinFile(json).files
    const contents = new Map<string, Blob>()
    for (const [i, path] of wanted.entries()) {
      contents.set(path, new Blob([await archive.read(folder + path)]))
      report('Unpacking...', (i / wanted.length) * 0.5)
    }
    return { json, files: contents, note: null }
  }

  private async fetch(key: string, isLight: boolean, options?: RequestInit): Promise<Saved> {
    // The site lets a browser reuse a skin for a week, which would bring back one that has changed since.
    const reply = await fetch(addressOf(key, isLight), { cache: 'no-cache', ...options })
    if (!reply.ok) throw new Error()
    const type = isRemastered(key) ? '.msz' : '.wampskin'
    const { note, ...unpacked } = await this.unpack(new File([await reply.blob()], key + type), () => {})
    return { ...unpacked, stamp: stampOf(reply), isLight: isLight && !isRemastered(key) }
  }
  private keep(key: string, saved: Saved) {
    this.sources.set(key, this.source(saved))
    const outline = new SkinFile(saved.json).outline(key)
    this.replace(outline)
    void files.put('skins', key, saved)
    return outline
  }
  private incoming(key: string, priority: RequestPriority = 'high') {
    let coming = this.coming.get(key)
    if (!coming) {
      coming = this.fetch(key, true, { priority })
      this.coming.set(key, coming)
      coming.catch(() => this.coming.delete(key))
    }
    return coming
  }
  async download(key: string) {
    const saved = await this.incoming(key)
    const outline = this.keep(key, saved)
    const ready = this.decoded.get(key)
    if (ready) ready.source = this.sources.get(key)!
    this.coming.delete(key)
    this.checked.add(key)
    return outline
  }

  // Downloads skins before someone picks them.
  warm(first: string[], later: string[] = []) {
    this.soon = [...new Set([...first, ...this.soon, ...later])]
    void scriptEngine().catch(() => null)
    while (this.fetching < 4 && this.soon.length) void this.fetchSoon()
  }
  private async fetchSoon() {
    this.fetching++
    for (let key = this.soon.shift(); key !== undefined; key = this.soon.shift()) {
      if (!this.sources.has(key)) await this.incoming(key, 'low').catch(() => null)
    }
    this.fetching--
  }
  // Reads the pictures of skins that someone may pick next.
  async prepare(keys: string[]) {
    for (const key of keys) await this.prepareOne(key)
  }
  private async prepareOne(key: string) {
    try {
      let source = this.sources.get(key) ?? this.decoded.get(key)?.source
      if (!source) {
        const saved = await this.incoming(key)
        source = this.sources.get(key) ?? this.decoded.get(key)?.source ?? this.source(saved)
      }
      const { content } = await this.decode(key, source)
      if (content.visualizers.length) app.scope.ready(content.visualizers[0])
    } catch {}
  }

  // Downloads a saved skin again when the site has another version of it.
  async update(key: string) {
    if (this.checked.has(key)) return null
    this.checked.add(key)
    const saved = await files.get<Saved>('skins', key)
    if (!saved || saved.stamp === null) return null
    const isLight = saved.isLight ?? true
    const reply = await fetch(addressOf(key, isLight), { method: 'HEAD', cache: 'no-cache' }).catch(() => null)
    if (!reply?.ok || stampOf(reply) === saved.stamp) return null
    const fresh = await this.fetch(key, isLight, { cache: 'reload' }).catch(() => null)
    return fresh && this.keep(key, fresh)
  }
  // Light skins have two pixels per point, which looks soft on a player that shows more.
  async sharpen(key: string) {
    if (!this.sources.get(key)?.isLight) return null
    const full = await this.fetch(key, false).catch(() => null)
    return full && this.sources.get(key)?.isLight ? this.keep(key, full) : null
  }

  // Redrawing the pictures of an old skin takes a few seconds, so the player keeps going meanwhile.
  async install(file: File) {
    app.flash(`Installing ${stem(file.name)}...`, 60)
    const type = extension(file.name)
    const status = new Progress(
      'Install Skin', stem(file.name), type === 'wsz' ? 'Looking for the 3D version...' : 'Installing...')
    let isShown = false
    const timer = setTimeout(() => {
      isShown = true
      void status.run()
    }, 300)
    const finish = () => {
      clearTimeout(timer)
      if (isShown) status.close('ok')
      app.messageUntil = 0
    }
    try {
      const { note, ...saved } = await this.unpack(file, (step, share) => status.update(step, share))
      const skin = new SkinFile(saved.json)
      const key = skin.name.replace(/[/:]/g, '-').replace(/^[. ]+|[. ]+$/g, '') || 'Skin'
      const source = this.source(saved)
      const fresh = await skin.theme(key, source.read, share => status.update('Loading the pictures...', 0.5 + share * 0.5))
      this.sources.set(key, source)
      this.replace(fresh)
      const isKept = await files.put('skins', key, { ...saved, stamp: null } satisfies Saved)
      await app.selectTheme(fresh)
      finish()
      app.flash(`Installed ${skin.name}` + (skin.author ? ` by ${skin.author}` : ''), 4)
      if (!isKept) app.flash(`Installed ${skin.name} until this page closes`, 5)
      if (note) await tell('Install Skin', `${skin.name} is installed.\n\n${note}`)
    } catch (error) {
      finish()
      await tell('Install Skin', `${file.name}\n${(error as Error).message}`)
    }
  }
}
