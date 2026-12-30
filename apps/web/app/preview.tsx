'use client'

import { type CSSProperties, useEffect, useRef, useState } from 'react'
import { Desktop } from './desktop'
import { themes } from './themes'

const views = [
  { id: 'player', name: 'Player', search: 'dj mike llama' },
  { id: 'equalizer', name: 'Equalizer' },
  { id: 'playlist', name: 'Playlist', search: 'daft punk' },
  { id: 'youtube', name: 'YouTube', search: 'daft punk' },
]

export function Preview() {
  const frame = useRef<HTMLIFrameElement>(null)
  const [view, setView] = useState('player')
  const [theme, setTheme] = useState('modern')

  function tell(wish: { theme?: string; view?: string; search?: string }) {
    frame.current?.contentWindow?.postMessage({ winamp: wish }, location.origin)
  }
  function show(id: string) {
    const { search } = views.find(view => view.id === id)!
    setView(id)
    tell({ view: id, search })
  }
  function pick(id: string) {
    setTheme(id)
    tell({ theme: themes.find(theme => theme.id === id)?.name })
  }

  useEffect(() => {
    function hear({ data, source, origin }: MessageEvent) {
      if (source !== frame.current?.contentWindow || origin !== location.origin || !data?.winamp) return
      const { ready, isNew, theme } = data.winamp
      if (theme !== undefined) setTheme(themes.find(({ name }) => name === theme)?.id ?? '')
      if (!ready) return
      if (isNew) show('player')
      const requested = new URLSearchParams(location.search).get('theme')
      if (requested && themes.some(theme => theme.id === requested)) pick(requested)
    }
    addEventListener('message', hear)
    // The player starts here so that it cannot be ready before anyone listens.
    frame.current!.src = '/player/index.html'
    return () => removeEventListener('message', hear)
  }, [])

  return (
    <section className="stage" aria-label="Try Winamp">
      <fieldset className="views">
        <legend className="sr-only">Window</legend>
        {views.map(({ id, name }) => (
          <label key={id}>
            <input type="radio" name="view" value={id} checked={view === id} readOnly onClick={() => show(id)} />
            {name}
          </label>
        ))}
      </fieldset>
      <Desktop>
        <iframe ref={frame} className="player" title="Winamp" allow="autoplay; fullscreen; clipboard-write; encrypted-media" />
      </Desktop>
      <fieldset className="themes">
        <legend className="sr-only">Color theme</legend>
        {themes.map(({ id, name, ...colors }) => (
          <label key={id} style={{ '--case': colors.case, '--screen': colors.screen } as CSSProperties}>
            <input type="radio" name="theme" value={id} checked={theme === id} onChange={() => pick(id)} />
            <span>{name}</span>
          </label>
        ))}
      </fieldset>
    </section>
  )
}
