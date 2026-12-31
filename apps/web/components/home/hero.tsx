import { DownloadLink } from '@/components/download-link'
import { asset } from '@/lib/assets'

export function Hero() {
  return (
    <section className="container flex flex-col items-center gap-8 pt-16 pb-15 text-center" aria-labelledby="hero-title">
      <div className="flex flex-col gap-6">
        <h1 className="text-display font-semibold" id="hero-title">
          The classic player, <br />
          rebuilt for Mac.
        </h1>
        <p className="flex flex-wrap justify-center gap-x-3 text-lead text-muted *:flex *:items-center *:gap-1 *:whitespace-nowrap">
          <span>
            <img src={asset('/assets/bolt.svg')} width="20" height="20" alt="Winamp" />
            Skins,
          </span>
          <span>
            <img src={asset('/assets/music.svg')} width="14" height="20" alt="" />
            Local Music,
          </span>
          <span>
            <img className="brightness-0" src={asset('/assets/apple.svg')} width="17" height="20" alt="Apple" />
            Music,
          </span>
          <span>
            <img src={asset('/assets/youtube.svg')} width="25" height="18" alt="" />
            YouTube,
          </span>
          <span className="gap-3!">
            and
            <span className="flex items-center gap-1">
              <img src={asset('/assets/radio.svg')} width="20" height="20" alt="" />
              Internet Radio.
            </span>
          </span>
        </p>
      </div>
      <div className="flex flex-col items-center gap-3">
        <DownloadLink className="flex items-center gap-2 rounded-full bg-accent px-6 py-3 text-white transition-[scale,background-color] duration-150 ease-out hover:bg-accent-hover active:scale-98 motion-reduce:transition-none">
          <img className="-mt-[3px]" src={asset('/assets/apple.svg')} width="18" height="21" alt="" />
          Download for Free
        </DownloadLink>
        <p className="text-[13px]/5 tracking-[-.01em] text-muted">Supports macOS 14 or later, Apple silicon or Intel</p>
      </div>
    </section>
  )
}
