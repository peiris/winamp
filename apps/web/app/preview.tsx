'use client'

import { type CSSProperties, useEffect, useState } from 'react'
import { Desktop } from './desktop'
import { themes } from './themes'

const views = [
  {
    id: 'app',
    name: 'Player',
    width: 1300,
    height: 1252,
    alt: 'Player playing La Bamba by DJ Mike, docked above the Media Library with YouTube search results',
  },
  { id: 'player', name: 'Equalizer', width: 1416, height: 1120, alt: 'Player with its 10-band equalizer open' },
  {
    id: 'list',
    name: 'Playlist',
    width: 1416,
    height: 1062,
    alt: 'Playlist Editor with One More Time by Daft Punk selected',
  },
  {
    id: 'library',
    name: 'YouTube',
    width: 1416,
    height: 932,
    alt: 'YouTube search results for Daft Punk in the Media Library',
  },
]

const screen = (theme: string, view: string) => `/assets/screens/${theme}-${view}.webp`

const loads = new Map<string, Promise<HTMLImageElement[]>>()

function load(theme: string) {
  let images = loads.get(theme)
  if (!images) {
    images = Promise.all(
      views.map(async view => {
        const image = new Image()
        image.src = screen(theme, view.id)
        await image.decode()
        return image
      }),
    )
    loads.set(theme, images)
  }
  return images
}

export function Preview() {
  const [{ picked, shown, failed }, setTheme] = useState({ picked: 'modern', shown: 'modern', failed: false })
  const [fades, setFades] = useState(false)

  async function pick(theme: string) {
    setTheme(last => ({ ...last, picked: theme, failed: false }))
    try {
      await load(theme)
      setTheme(last => (last.picked === theme ? { ...last, shown: theme } : last))
    } catch {
      loads.delete(theme)
      setTheme(last => (last.picked === theme ? { ...last, picked: last.shown, failed: true } : last))
    }
  }

  useEffect(() => {
    const requested = new URLSearchParams(location.search).get('theme')
    if (requested && themes.some(theme => theme.id === requested)) pick(requested)
  }, [])

  return (
    <section className={fades ? 'stage fade' : 'stage'} aria-label="App preview">
      {/* Browsers fade the hidden views out on an uncached load if the transition is always on. */}
      <fieldset className="views" onChange={() => setFades(true)}>
        <legend className="sr-only">Window</legend>
        {views.map((view, i) => (
          <label key={view.id}>
            <input type="radio" name="view" value={view.id} defaultChecked={i === 0} />
            {view.name}
          </label>
        ))}
      </fieldset>
      <Desktop>
        <div className="screens">
          {views.map((view, i) => (
            <img
              key={view.id}
              data-view={view.id}
              width={view.width}
              height={view.height}
              fetchPriority={i === 0 ? 'high' : undefined}
              src={screen(shown, view.id)}
              alt={view.alt}
            />
          ))}
        </div>
      </Desktop>
      <fieldset className="themes">
        <legend className="sr-only">Color theme</legend>
        {themes.map(theme => (
          <label key={theme.id} style={{ '--case': theme.case, '--screen': theme.screen } as CSSProperties}>
            <input
              type="radio"
              name="theme"
              value={theme.id}
              checked={picked === theme.id}
              onChange={() => pick(theme.id)}
            />
            <span>{theme.name}</span>
          </label>
        ))}
      </fieldset>
      <span className="sr-only" role="status">
        {failed && 'The theme could not load. Please try again.'}
      </span>
    </section>
  )
}
