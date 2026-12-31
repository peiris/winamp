'use client'

import { useCallback, useEffect, useRef, useState } from 'react'
import type { Skin } from '@/lib/skins'

interface Wish {
  theme?: string
  isOnSite?: boolean
  view?: string
  search?: string
  greet?: boolean
  warm?: string[]
  later?: string[]
  prepare?: string[]
}

const namesOnSite = (skins: Skin[]) => skins.filter(({ file }) => file).map(({ name }) => name)

export function usePlayer(findFirst: () => Skin | undefined, { greets = false } = {}) {
  const frame = useRef<HTMLIFrameElement>(null)
  const [current, setCurrent] = useState<string | null>(null)
  const [pending, setPending] = useState<string | null>(null)
  const isReady = useRef(false)
  const wanted = useRef<{ warm: string[]; later: string[]; prepare: string[] }>({ warm: [], later: [], prepare: [] })

  function tell(wish: Wish) {
    frame.current?.contentWindow?.postMessage({ winamp: wish }, location.origin)
  }
  function wear({ name, file }: Skin) {
    setPending(name)
    tell({ theme: name, isOnSite: !!file })
  }
  const warm = useCallback((first: Skin[], later: Skin[] = []) => {
    const [names, rest] = [namesOnSite(first), namesOnSite(later)]
    if (isReady.current) return tell({ warm: names, later: rest })
    wanted.current.warm.push(...names)
    wanted.current.later.push(...rest)
  }, [])
  const prepare = useCallback((skins: Skin[]) => {
    if (isReady.current) tell({ prepare: namesOnSite(skins) })
    else wanted.current.prepare.push(...namesOnSite(skins))
  }, [])

  useEffect(() => {
    function hear({ data, source, origin }: MessageEvent) {
      if (source !== frame.current?.contentWindow || origin !== location.origin || !data?.winamp) return
      if (data.winamp.theme) {
        setCurrent(data.winamp.theme)
        setPending(null)
      }
      if (!data.winamp.ready) return
      if (data.winamp.isNew) tell({ view: 'player', search: 'dj mike llama' })
      if (greets) tell({ greet: true })
      const first = findFirst()
      if (first) wear(first)
      isReady.current = true
      tell(wanted.current)
    }
    addEventListener('message', hear)
    const element = frame.current!
    // The player starts here so that it cannot be ready before anyone listens. Setting src instead would add
    // a step to the browser's history each time the page comes back.
    element.contentWindow!.location.replace('/player/index.html')
    return () => {
      removeEventListener('message', hear)
      isReady.current = false
      // Next.js hides a page someone leaves and keeps its frame, which would play on.
      element.contentWindow?.location.replace('about:blank')
    }
  }, [])

  const player = (
    <iframe
      ref={frame}
      className="absolute inset-0 z-2 size-full scheme-light [clip-path:inset(50%)] [&:fullscreen]:[clip-path:none]!"
      title="Winamp"
      allow="autoplay; fullscreen; clipboard-write; encrypted-media"
    />
  )
  return { player, current, pending, wear, warm, prepare }
}
