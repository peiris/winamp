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

const requests = [
  { ask: 'Design a Winamp skin that looks like a boombox', skin: 'Boombox' },
  { ask: 'Make my Winamp look like a cup of boba tea', skin: 'Boba Cup' },
  { ask: 'Turn this photo of my espresso machine into a Winamp skin', skin: 'Espresso Machine' },
]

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
        <section className="intro" aria-labelledby="hero-title">
          <h1 id="hero-title">
            The classic player, <br />
            rebuilt for Mac.
          </h1>
          <p className="lead">
            <span>
              <img src="/assets/bolt.svg" width="20" height="20" alt="Winamp" />
              Skins,
            </span>{' '}
            <span>
              <img src="/assets/music.svg" width="20" height="20" alt="" />
              local music,
            </span>{' '}
            <span>
              <img src="/assets/apple-music.svg" width="20" height="20" alt="Apple" />
              Music,
            </span>{' '}
            <span>
              <img src="/assets/youtube.svg" width="25" height="18" alt="" />
              YouTube,
            </span>{' '}
            and{' '}
            <span>
              <img src="/assets/radio.svg" width="20" height="20" alt="" />
              internet radio.
            </span>
          </p>
          <a className="download" href="/winamp-1.0.dmg" download>
            <img src="/assets/apple.svg" width="18" height="21" alt="" />
            Download for Free
          </a>
          <p className="requirements">Supports macOS 14 or later, Apple silicon or Intel</p>
        </section>

        <div className="showcase">
          <div className="desk container mx-auto">
            <div data-player-home />
          </div>
          <Player />
        </div>

        <section className="about-skins" aria-labelledby="skins-title">
          <h2 id="skins-title">
            Supports all original skins
            <br />
            and you can create new skins with AI
          </h2>
          <p>Drop a skin on the player or ask your AI agent to create a new one from a reference image</p>
          <div className="kinds">
            <article>
              <div className="pictures">
                <img src={picture('Winamp Classic')} alt="Winamp Classic skin" loading="lazy" />
                <img src={picture('Winamp Modern')} alt="Winamp Modern skin" loading="lazy" />
              </div>
              <h3>Your old Winamp skins</h3>
              <p>
                Double click and open the <code>.wsz</code> and <code>.wal</code> skins you saved years ago. Classic skins are sharpened for Retina
                displays as they install.
              </p>
            </article>
            <article>
              <div className="pictures">
                <img src={picture('Virtual Pet Egg')} alt="Virtual Pet Egg skin" loading="lazy" />
                <img src={picture('Guitar Amp')} alt="Guitar Amp skin" loading="lazy" />
                <img src={picture('Cassette Walkman')} alt="Cassette Walkman skin" loading="lazy" />
              </div>
              <h3>New skins gallery</h3>
              <p>
                Try {madeWithAI} of them in the player above. A new skin can change the shape of every window, and bring its own
                buttons, motion, sounds and visualizers.
              </p>
            </article>
          </div>
          <article className="agents">
            <div>
              <h3>Ask your AI agent for a skin</h3>
              <p>
                Winamp teaches Claude Code, Codex and other agents on your Mac how to make skins. Describe an idea or add a
                picture, and your agent does the rest.
              </p>
              <ol>
                <li>Open Winamp once, so your agents learn how.</li>
                <li>Ask for a skin in a new chat.</li>
                <li>Your agent draws it, checks it and puts it on your player.</li>
              </ol>
            </div>
            <ul>
              {requests.map(({ ask, skin }) => (
                <li key={skin}>
                  <q>{ask}</q>
                  <img src={picture(skin)} alt={`${skin} skin`} loading="lazy" />
                </li>
              ))}
            </ul>
          </article>
        </section>

        <section className="features" aria-labelledby="features-title">
          <h2 id="features-title">Everything it plays and does.</h2>
          <div>
            {features.map(({ name, items }) => (
              <article key={name}>
                <h3>{name}</h3>
                <ul>
                  {items.map(item => (
                    <li key={item}>{item}</li>
                  ))}
                </ul>
              </article>
            ))}
          </div>
        </section>

        <section className="tribute" aria-labelledby="tribute-title">
          <div>
            <h2 id="tribute-title">A tribute to the original Winamp.</h2>
            <p>
              Winamp for Mac is an independent player built from scratch keeping the feature parity. It’s inspired by the original Winamp, created in 1997 by{' '}
              <a href="https://www.1014.org/">Justin Frankel</a> and{' '}
              Dmitry Boldyrev at{' '}
              <a href="https://en.wikipedia.org/wiki/Nullsoft">Nullsoft</a>.
            </p>
          </div>
          <div>
            <h3>Official links for classic Winamp</h3>
            <ul>
              {official.map(link => (
                <li key={link.href}>
                  <a href={link.href}>
                    <strong>{link.name}</strong>
                    <span>{link.about}</span>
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
