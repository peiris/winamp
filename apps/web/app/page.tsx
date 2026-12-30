import { Desktop } from './desktop'
import { Player } from './preview'

const official = [
  { href: 'https://winamp.com/', name: 'winamp.com', about: 'The official website' },
  { href: 'https://winamp.com/player', name: 'Winamp Player', about: 'For Windows, iOS, and Android' },
  {
    href: 'https://support.winamp.com/winamp-desktop-player-for-windows',
    name: 'Winamp Help Center',
    about: 'Support for the Windows player',
  },
]

export default function Page() {
  return (
    <>
      <header>
        <div className="brand">
          <img src="/assets/icon.png" alt="" width="44" height="44" />
          Winamp for Mac
        </div>
        <a className="github" href="https://github.com/peiris/winamp" target="_blank" rel="noopener">
          <img src="/assets/github.svg" width="18" height="18" alt="" />
          GitHub
        </a>
      </header>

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
          <Desktop>
            <div className="screen" data-player-home />
          </Desktop>
          <Player />
        </div>

        <section className="tribute" aria-labelledby="tribute-title">
          <div>
            <h2 id="tribute-title">A tribute to the original Winamp.</h2>
            <p>
              Winamp for Mac is an independent player built from scratch keeping the feature parity. It’s inspired by the original Winamp, created in 1997 by{' '}
              <a href="https://www.1014.org/">Justin Frankel</a> and{' '}
              <a href="https://en.wikipedia.org/wiki/MacAmp">Dmitry Boldyrev</a> at{' '}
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

      <footer>
        <p>
          Made by Kasun Peiris / <a href="https://x.com/khpeiris">@khpeiris</a>.{' '}
          <a href="https://github.com/peiris/winamp">Source on GitHub</a>.
        </p>
        <p>
          Winamp for Mac is an independent player, not affiliated with or endorsed by Winamp or YouTube. Winamp
          belongs to Winamp Group.
        </p>
        <p>
          Presets from <a href="https://github.com/WACUP/Winamp-Modern-Skin">Winamp Modern++</a>. Bolt adapted from
          the <a href="https://commons.wikimedia.org/wiki/File:Winamp-logo.svg">Winamp logo</a> by Emrrans and
          Pduive23 (<a href="https://creativecommons.org/licenses/by-sa/3.0/">CC BY-SA 3.0</a>).{' '}
          <a href="/fonts/LICENSE.txt">Inter typeface</a>.
        </p>
      </footer>
    </>
  )
}
