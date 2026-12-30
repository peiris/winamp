import Link from 'next/link'
import { Agents } from './agents'
import { Footer } from './footer'
import { Header } from './header'
import { Player } from './preview'
import { madeWithAI } from './skins'

const official = [
  { href: 'https://winamp.com/', name: 'winamp.com', about: 'The official website' },
  { href: 'https://winamp.com/player', name: 'Winamp Player', about: 'For Windows, iOS, and Android' },
  {
    href: 'https://support.winamp.com/winamp-desktop-player-for-windows',
    name: 'Winamp Help Center',
    about: 'Support for the Windows player',
  },
]

const picture = (skin: string) => `/assets/skins/${encodeURIComponent(skin)}.webp`

const features = [
  {
    name: 'Your files',
    items: [
      'Plays 76 file types, from MP3 and FLAC to old MOD and game music',
      'Opens M3U, PLS, XSPF and CUE playlists',
      'Plays video files, with fullscreen',
      'Watches folders and adds new songs',
      'Shows the songs and playlists in your Music app',
    ],
  },
  {
    name: 'Online',
    items: [
      'YouTube search and playlists, no account needed',
      'Thousands of radio stations from Radio Browser and SHOUTcast',
      'Podcasts',
      'Songs saved for listening offline',
      'Bookmarks for anything you play',
    ],
  },
  {
    name: 'Sound',
    items: [
      '10-band equalizer with preamp and balance',
      'Presets, and settings remembered for each file',
      'Crossfade between local songs',
      'Even volume from song to song',
    ],
  },
  {
    name: 'Visuals',
    items: [
      'Spectrum analyzer and oscilloscope in time with the music',
      'Eleven visualizations modeled on the Winamp originals',
      'Milkdrop scenes in a window or fullscreen',
      'Lyrics timed to the song',
    ],
  },
  {
    name: 'Library',
    items: [
      'Artists, albums, ratings and play counts',
      'Smart lists that fill themselves',
      'Playlists you can sort, search and reorder',
      'Recently added, most played and never played',
      'Song details and tags you can edit',
    ],
  },
  {
    name: 'On your Mac',
    items: [
      'Media keys and Now Playing controls',
      'The classic Winamp keyboard shortcuts',
      'Windows that snap together and roll up',
      'Sizes from 100% to 200%',
      'Picks up where you left off',
    ],
  },
]

export default function Page() {
  return (
    <>
      <Header />

      <main>
        <section className="container pt-16 pb-12 text-center" aria-labelledby="hero-title">
          <h1 className="text-display font-semibold" id="hero-title">
            The classic player, <br />
            rebuilt for Mac.
          </h1>
          <p className="mt-6 text-lead text-balance text-muted *:mx-1 *:whitespace-nowrap [&_img]:mr-1 [&_img]:inline-block [&_img]:align-[-.13em]">
            <span>
              <img src="/assets/bolt.svg" width="20" height="20" alt="Winamp" />
              Skins,
            </span>{' '}
            <span>
              <img src="/assets/music.svg" width="20" height="20" alt="" />
              Local Music,
            </span>{' '}
            <span>
              <img className="-mt-[3px] brightness-0" src="/assets/apple.svg" width="17" height="20" alt="Apple" />
              Music,
            </span>{' '}
            <span>
              <img src="/assets/youtube.svg" width="25" height="18" alt="" />
              YouTube,
            </span>{' '}
            <span>
              and <img src="/assets/radio.svg" width="20" height="20" alt="" />
              Internet Radio.
            </span>
          </p>
          <a
            className="mt-8 inline-flex items-center gap-2 rounded-full bg-accent px-6 py-3 text-white transition-[scale,background-color] duration-150 ease-out hover:bg-accent-hover active:scale-98 motion-reduce:transition-none"
            href="/winamp-1.0.dmg"
            download
          >
            <img className="-mt-[3px]" src="/assets/apple.svg" width="18" height="21" alt="" />
            Download for Free
          </a>
          <p className="mt-3 text-[13px]/5 tracking-[-.01em] text-muted">Supports macOS 14 or later, Apple silicon or Intel</p>
        </section>

        <div className="flex flex-col items-center">
          <div className="container relative my-6 aspect-2/3 rounded-md bg-panel sm:my-8 sm:aspect-16/10 sm:rounded-lg">
            <div className="absolute inset-4 sm:inset-8" data-player-home />
          </div>
          <Player />
        </div>

        <section className="container pt-16 sm:pt-24" aria-labelledby="skins-title">
          <h2 className="text-title font-semibold text-balance" id="skins-title">
            Use any original skin, or
            <br />
            Create new skins with AI
          </h2>
          <p className="mt-4 text-pretty text-muted">
            Drop a skin on the player or ask your AI agent to create a new one from a reference image
          </p>
          <div className="mt-8 mb-6 grid grid-cols-1 gap-6 md:grid-cols-2">
            <article className="flex flex-col rounded-md bg-panel p-6 sm:rounded-lg sm:p-15">
              <div className="mb-6 grid h-38 grid-cols-[100%] grid-rows-[100%] sm:h-48">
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
              <div className="flex flex-col items-start">
                <h3 className="mb-2 text-lg font-semibold">Your old Winamp skins</h3>
                <p className="text-md text-pretty text-muted">
                  Double click and open the <code className="text-[13px] leading-none tracking-normal text-ink">.wsz</code> and <code className="text-[13px] leading-none tracking-normal text-ink">.wal</code> skins you saved years ago. Classic skins are sharpened for Retina
                  displays as they install.
                </p>
                <a className="mt-3 text-md text-link hover:underline" href="https://skins.webamp.org" target="_blank" rel="noopener">Find your favourite on skins.webamp.org ↗</a>
              </div>
            </article>
            <article className="flex flex-col rounded-md bg-panel p-6 sm:rounded-lg sm:p-15">
              <div className="mb-6 flex h-38 items-center justify-center gap-6 sm:h-48">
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
              <div className="flex flex-col items-start">
                <h3 className="mb-2 text-lg font-semibold">New skins gallery</h3>
                <p className="text-md text-pretty text-muted">
                  Try {madeWithAI} of them in the player above. A new skin can change the shape of every window, and bring its own
                  buttons, motion, sounds and visualizers.
                </p>
                <Link className="mt-3 text-md text-link hover:underline" href="/skins">See all new skins</Link>
              </div>
            </article>
          </div>
          <Agents />
        </section>

        <section className="container pt-16 sm:pt-24" aria-labelledby="features-title">
          <h2 className="text-title font-semibold text-balance" id="features-title">
            Everything it plays and does.
          </h2>
          <div className="mt-8 grid grid-cols-[repeat(auto-fit,minmax(min(100%,280px),1fr))] gap-x-6 gap-y-12">
            {features.map(({ name, items }) => (
              <article key={name} className="border-t border-line pt-4">
                <h3 className="mb-2 text-lg font-semibold">{name}</h3>
                <ul className="grid gap-3">
                  {items.map(item => (
                    <li key={item} className="text-md text-pretty text-muted">
                      {item}
                    </li>
                  ))}
                </ul>
              </article>
            ))}
          </div>
        </section>

        <section
          className="container grid grid-cols-1 items-start justify-items-start gap-x-[clamp(48px,8vw,96px)] gap-y-12 py-16 sm:py-24 md:grid-cols-2"
          aria-labelledby="tribute-title"
        >
          <div>
            <h2 className="text-title font-semibold text-balance" id="tribute-title">
              A tribute to the original Winamp.
            </h2>
            <p className="mt-4 text-pretty text-muted [&_a]:text-ink [&_a]:hover:underline">
              Winamp for Mac is an independent player built from scratch keeping the feature parity. It’s inspired by the original Winamp, created in 1997 by{' '}
              <a href="https://www.1014.org/" target="_blank" rel="noopener">Justin Frankel</a> and{' '}
              Dmitry Boldyrev at{' '}
              <a href="https://en.wikipedia.org/wiki/Nullsoft" target="_blank" rel="noopener">Nullsoft</a>.
            </p>
          </div>
          <div className="justify-self-stretch">
            <h3 className="mb-2 text-sm font-semibold">Official links for classic Winamp</h3>
            <ul className="border-b border-line">
              {official.map(link => (
                <li key={link.href}>
                  <a
                    className="group grid grid-cols-[1fr_auto] items-center border-t border-line py-4 text-link after:col-start-2 after:row-[1/span_2] after:text-[18px] after:content-['↗'_/_'']"
                    href={link.href}
                    target="_blank"
                    rel="noopener"
                  >
                    <strong className="font-semibold group-hover:underline">{link.name}</strong>
                    <span className="text-sm text-muted">{link.about}</span>
                  </a>
                </li>
              ))}
            </ul>
          </div>
        </section>
      </main>

      <Footer />
    </>
  )
}
