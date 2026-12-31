import Link from 'next/link'
import { asset } from '@/lib/assets'
import { fileOf, madeWithAI } from '@/lib/skins'
import { Agents } from './agents'

const picture = (skin: string) => asset(`/assets/skins/${fileOf(skin)}.webp`)

export function Skins() {
  return (
    <section className="container flex flex-col gap-15" aria-labelledby="skins-title">
      <div className="flex flex-col gap-6">
        <h2 className="text-title leading-[48px] font-semibold text-balance text-center" id="skins-title">
          Any original skin, <br/>or new skins with AI
        </h2>
        <p className="text-pretty text-muted text-center">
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
              <a className="rounded-full bg-control px-5 py-3 text-md whitespace-nowrap hover:bg-control-hover" href="https://skins.webamp.org" target="_blank" rel="noopener">Find your favourite on skins.webamp.org ↗</a>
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
              <Link className="flex items-center gap-2 rounded-full bg-ink px-5 py-3 text-md text-white hover:bg-ink-soft" href="/skins">
                <svg className="size-4" viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">
                  <rect x="1.5" y="1.5" width="5.5" height="5.5" rx="1.5" />
                  <rect x="9" y="1.5" width="5.5" height="5.5" rx="1.5" />
                  <rect x="1.5" y="9" width="5.5" height="5.5" rx="1.5" />
                  <rect x="9" y="9" width="5.5" height="5.5" rx="1.5" />
                </svg>
                See all new skins
              </Link>
            </div>
          </article>
        </div>
        <Agents />
      </div>
    </section>
  )
}
