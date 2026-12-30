'use client'

import { useEffect, useRef, useState } from 'react'
import type { Skin } from './skins'

export function usePlayer(findFirst: () => Skin | undefined) {
  const frame = useRef<HTMLIFrameElement>(null)
  const [current, setCurrent] = useState<string | null>(null)
  const [pending, setPending] = useState<string | null>(null)

  function tell(wish: { theme?: string; file?: string; view?: string; search?: string }) {
    frame.current?.contentWindow?.postMessage({ winamp: wish }, location.origin)
  }
  function wear({ name, file }: Skin) {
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
      const first = findFirst()
      if (first) wear(first)
    }
    addEventListener('message', hear)
    // The player starts here so that it cannot be ready before anyone listens.
    frame.current!.src = '/player/index.html'
    return () => removeEventListener('message', hear)
  }, [])

  const player = (
    <iframe
      ref={frame}
      className="absolute inset-0 z-2 size-full scheme-light [clip-path:inset(50%)] [&:fullscreen]:[clip-path:none]!"
      title="Winamp"
      allow="autoplay; fullscreen; clipboard-write; encrypted-media"
    />
  )
  return { player, current, pending, wear }
}
