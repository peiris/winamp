import Link from 'next/link'
import { Agents } from './agents'
import { Drawings } from './features/drawings'
import { Footer } from './footer'
import { Header } from './header'
import { Player } from './preview'
import { madeWithAI } from './skins'
import { Bolt } from './tribute/bolt'
import { asset } from './assets'

const picture = (skin: string) => asset(`/assets/skins/${encodeURIComponent(skin)}.webp`)

export default function Page() {
  return (
    <>
      <Header />

      <main>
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
            <a
              className="flex items-center gap-2 rounded-full bg-accent px-6 py-3 text-white transition-[scale,background-color] duration-150 ease-out hover:bg-accent-hover active:scale-98 motion-reduce:transition-none"
              href={asset('/winamp-1.0.dmg')}
              download
            >
              <img className="-mt-[3px]" src={asset('/assets/apple.svg')} width="18" height="21" alt="" />
              Download for Free
            </a>
            <p className="text-[13px]/5 tracking-[-.01em] text-muted">Supports macOS 14 or later, Apple silicon or Intel</p>
          </div>
        </section>

        <div className="flex flex-col items-center gap-6 sm:gap-8">
          <div className="container relative aspect-2/3 rounded-md bg-panel sm:aspect-16/10 sm:rounded-lg">
            <div className="absolute inset-4 sm:inset-8" data-player-home />
          </div>
          <Player />
        </div>

        <div className="flex flex-col gap-20 py-20">
        <section className="container flex flex-col gap-15" aria-labelledby="skins-title">
          <div className="flex flex-col gap-6">
            <h2 className="text-title leading-[48px] font-semibold text-balance" id="skins-title">
              Any original skin, <br/>or new skins with AI
            </h2>
            <p className="text-pretty text-muted">
              Drop a skin on the player or ask your AI agent to create a new one from a reference image
            </p>
          </div>
          <div className="flex flex-col gap-6">
            <div className="grid grid-cols-1 gap-6 md:grid-cols-2">
              <article className="flex flex-col gap-10 rounded-md bg-panel p-6 sm:rounded-lg sm:p-15">
                <div className="grid h-38 grid-cols-[100%] grid-rows-[100%] sm:h-48">
                  <img
                    className="col-start-1 row-start-1 max-h-full w-[max(62%,216px)] place-self-start object-contain"
                    src={picture('Winamp Classic')}
                    alt="Winamp Classic skin"
                    loading="lazy"
                  />
                  <img
                    className="col-start-1 row-start-1 max-h-full w-[max(62%,216px)] place-self-end object-contain"
                    src={picture('Winamp Modern')}
                    alt="Winamp Modern skin"
                    loading="lazy"
                  />
                </div>
                <div className="flex flex-col items-start gap-6">
                  <div className="flex flex-col gap-4">
                    <h3 className="text-2xl leading-9 font-semibold">Your old Winamp skins</h3>
                    <p className="text-md text-pretty text-muted">
                      Double click and open the <code className="text-[13px] leading-none tracking-normal text-ink">.wsz</code> and <code className="text-[13px] leading-none tracking-normal text-ink">.wal</code> skins you saved years ago. Classic skins are sharpened for Retina
                      displays as they install.
                    </p>
                  </div>
                  <a className="rounded-full bg-control px-4 py-2 text-sm hover:bg-control-hover" href="https://skins.webamp.org" target="_blank" rel="noopener">Find your favourite on skins.webamp.org ↗</a>
                </div>
              </article>
              <article className="flex flex-col gap-10 rounded-md bg-panel p-6 sm:rounded-lg sm:p-15">
                <div className="flex h-38 items-center justify-center gap-6 sm:h-48">
                  <img
                    className="max-h-full min-w-0 object-contain"
                    src={picture('Severance')}
                    alt="Severance skin"
                    loading="lazy"
                  />
                  <img
                    className="max-h-full min-w-0 object-contain"
                    src={picture('Dr Doom')}
                    alt="Dr Doom skin"
                    loading="lazy"
                  />
                </div>
                <div className="flex flex-col items-start gap-6">
                  <div className="flex flex-col gap-4">
                    <h3 className="text-2xl leading-9 font-semibold">New skins gallery</h3>
                    <p className="text-md text-pretty text-muted">
                      Try {madeWithAI} of them in the player above. A new skin can change the shape of every window, and bring its own
                      buttons, motion, sounds and visualizers.
                    </p>
                  </div>
                  <Link className="rounded-full bg-ink px-4 py-2 text-sm text-white hover:bg-ink-soft" href="/skins">See all new skins</Link>
                </div>
              </article>
            </div>
            <Agents />
          </div>
        </section>

        <section className="container flex flex-col gap-10" aria-labelledby="features-title">
          <Drawings />
        </section>

        <section className="container" aria-labelledby="tribute-title">
          <Bolt />
        </section>
        </div>
      </main>

      <Footer />
    </>
  )
}
