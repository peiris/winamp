'use client'

import { useEffect, useRef, useState } from 'react'
import { skins } from './skins'

interface Props {
  current: string | null
  pending: string | null
  onPick: (skin: (typeof skins)[number]) => void
}

export function Carousel({ current, pending, onPick }: Props) {
  const strip = useRef<HTMLUListElement>(null)
  const [atStart, setAtStart] = useState(true)
  const [atEnd, setAtEnd] = useState(false)

  function measure() {
    if (!strip.current) return
    const { scrollLeft, clientWidth, scrollWidth } = strip.current
    setAtStart(scrollLeft < 2)
    setAtEnd(scrollLeft + clientWidth > scrollWidth - 2)
  }
  function turn(direction: number) {
    strip.current!.scrollBy({ left: direction * strip.current!.clientWidth * 0.8 })
  }

  useEffect(() => {
    const observer = new ResizeObserver(measure)
    observer.observe(strip.current!)
    return () => observer.disconnect()
  }, [])

  useEffect(() => {
    const list = strip.current!
    const chosen = list.children[skins.findIndex(skin => skin.name === current)]
    if (!chosen) return
    const [view, box] = [list.getBoundingClientRect(), chosen.getBoundingClientRect()]
    if (box.left >= view.left && box.right <= view.right) return
    list.scrollBy({ left: box.left + box.width / 2 - view.left - view.width / 2 })
  }, [current])

  return (
    <section className="skins" aria-label="Skins">
      <button className="chevron" aria-label="Previous skins" disabled={atStart} onClick={() => turn(-1)}>
        <svg viewBox="0 0 16 16"><path d="M10 3 5 8l5 5" /></svg>
      </button>
      <ul ref={strip} onScroll={measure}>
        {skins.map(skin => (
          <li key={skin.name}>
            <button aria-pressed={skin.name === current} aria-busy={skin.name === pending} onClick={() => onPick(skin)}>
              <img src={skin.picture} alt="" loading="lazy" draggable={false} />
              <span>{skin.name}</span>
            </button>
          </li>
        ))}
      </ul>
      <button className="chevron" aria-label="Next skins" disabled={atEnd} onClick={() => turn(1)}>
        <svg viewBox="0 0 16 16"><path d="m6 3 5 5-5 5" /></svg>
      </button>
    </section>
  )
}
