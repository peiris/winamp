'use client'

import { useEffect, useRef, useState } from 'react'
import { Carousel } from './carousel'
import { themes } from './themes'

export function Player() {
  const frame = useRef<HTMLIFrameElement>(null)
  const [current, setCurrent] = useState<string | null>(null)
  const [pending, setPending] = useState<string | null>(null)

  function tell(wish: { theme?: string; file?: string; view?: string; search?: string }) {
    frame.current?.contentWindow?.postMessage({ winamp: wish }, location.origin)
  }

  useEffect(() => {
    function hear({ data, source, origin }: MessageEvent) {
      if (source !== frame.current?.contentWindow || origin !== location.origin || !data?.winamp) return
      if (data.winamp.theme) {
        setCurrent(data.winamp.theme)
        setPending(null)
      }
      if (!data.winamp.ready) return
      if (data.winamp.isNew) tell({ view: 'player', search: 'dj mike llama' })
      const requested = new URLSearchParams(location.search).get('theme')
      const theme = themes.find(theme => theme.id === requested)
      if (theme) tell({ theme: theme.name })
    }
    addEventListener('message', hear)
    // The player starts here so that it cannot be ready before anyone listens.
    frame.current!.src = '/player/index.html'
    return () => removeEventListener('message', hear)
  }, [])

  return (
    <>
      <Carousel
        current={current}
        pending={pending}
        onPick={({ name, file }) => {
          setPending(name)
          tell({ theme: name, file })
        }}
      />
      <iframe ref={frame} className="player" title="Winamp" allow="autoplay; fullscreen; clipboard-write; encrypted-media" />
    </>
  )
}
