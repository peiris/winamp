'use client'

import { useEffect, useRef, useState } from 'react'
import { Carousel } from './carousel'
import { skins } from './skins'
import { themes } from './themes'

export function Player() {
  const frame = useRef<HTMLIFrameElement>(null)
  const [current, setCurrent] = useState<string | null>(null)
  const [pending, setPending] = useState<string | null>(null)

  function tell(wish: { theme?: string; file?: string; view?: string; search?: string }) {
    frame.current?.contentWindow?.postMessage({ winamp: wish }, location.origin)
  }
  function wear({ name, file }: (typeof skins)[number]) {
    setPending(name)
    tell({ theme: name, file })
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
      const requested = new URLSearchParams(location.search)
      const theme = themes.find(theme => theme.id === requested.get('theme'))
      const skin = skins.find(skin => skin.name === (requested.get('skin') ?? theme?.name))
      if (skin) wear(skin)
    }
    addEventListener('message', hear)
    // The player starts here so that it cannot be ready before anyone listens.
    frame.current!.src = '/player/index.html'
    return () => removeEventListener('message', hear)
  }, [])

  return (
    <>
      <Carousel current={current} pending={pending} onPick={wear} />
      <iframe ref={frame} className="player" title="Winamp" allow="autoplay; fullscreen; clipboard-write; encrypted-media" />
    </>
  )
}
