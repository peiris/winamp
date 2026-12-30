import type { Source } from './builder'
import { Classic } from './classic'
import { Modern } from './modern'

export type OldSkin = 'wsz' | 'msz' | 'wal'

export async function convert(source: Source, type: OldSkin, name: string, progress: (share: number) => void) {
  if (type !== 'wal') {
    const classic = await Classic.read(source, type === 'msz', progress)
    return { files: await classic.convert(name), note: null }
  }
  const modern = new Modern(source, progress)
  const files = await modern.convert(name)
  const { scripts } = modern
  const note =
    scripts > 0
      ? `Its pictures, buttons, sliders and text are here. It also has ${scripts} compiled ` +
        `${scripts === 1 ? 'script' : 'scripts'} that only run in Winamp, so anything they moved or animated stays still.`
      : null
  return { files, note }
}
