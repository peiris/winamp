'use client'

import { useEffect, useRef, useState, type KeyboardEvent } from 'react'
import { featured, type Skin } from '@/lib/skins'

interface Props {
  current: string | null
  pending: string | null
  onPick: (skin: Skin) => void
  onSee: (skins: Skin[], later?: Skin[]) => void
  onNear: (skins: Skin[]) => void
}

function Chevron({ label, path, disabled, onClick }: { label: string; path: string; disabled: boolean; onClick: () => void }) {
  return (
    <button
      className="mb-11 grid size-9 cursor-pointer place-items-center rounded-full bg-panel disabled:cursor-default disabled:opacity-35"
      aria-label={label}
      disabled={disabled}
      onClick={onClick}
    >
      <svg
        className="size-4 fill-none stroke-current stroke-[1.8]"
        viewBox="0 0 16 16"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <path d={path} />
      </svg>
    </button>
  )
}

export function Carousel({ current, pending, onPick, onSee, onNear }: Props) {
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
  function center(item: Element) {
    const list = strip.current!
    const [view, box] = [list.getBoundingClientRect(), item.getBoundingClientRect()]
    list.scrollTo({ left: list.scrollLeft + box.left + box.width / 2 - view.left - view.width / 2 })
  }
  function step(event: KeyboardEvent, index: number) {
    if (event.metaKey || event.ctrlKey || event.altKey || event.shiftKey) return
    const direction = { ArrowLeft: -1, ArrowRight: 1 }[event.key]
    if (!direction) return
    event.preventDefault()
    const next = index + direction
    if (!featured[next]) return
    const item = strip.current!.children[next]
    item.querySelector('button')!.focus({ preventScroll: true })
    center(item)
    onPick(featured[next])
  }

  useEffect(() => {
    const observer = new ResizeObserver(measure)
    observer.observe(strip.current!)
    return () => observer.disconnect()
  }, [])

  useEffect(() => {
    const items = [...strip.current!.children]
    const watch = (rootMargin: string, tell: (skins: Skin[]) => void) => {
      const observer = new IntersectionObserver(entries => {
        const seen = entries.filter(entry => entry.isIntersecting).map(({ target }) => featured[items.indexOf(target)])
        if (seen.length) tell(seen)
      }, { root: strip.current, rootMargin })
      for (const item of items) observer.observe(item)
      return observer
    }
    const { connection } = navigator as Navigator & { connection?: { saveData?: boolean } }
    const observers = [watch('0px 100% 0px 100%', onSee), watch('0px', onNear)]
    if (!connection?.saveData) onSee([], featured)
    return () => observers.forEach(observer => observer.disconnect())
  }, [onSee, onNear])

  useEffect(() => {
    const index = featured.findIndex(skin => skin.name === current)
    if (index >= 0) onNear([featured[index + 1], featured[index - 1]].filter(Boolean))
  }, [current, onNear])

  useEffect(() => {
    const list = strip.current!
    const chosen = list.children[featured.findIndex(skin => skin.name === current)]
    if (!chosen) return
    const [view, box] = [list.getBoundingClientRect(), chosen.getBoundingClientRect()]
    if (box.left >= view.left && box.right <= view.right) return
    center(chosen)
  }, [current])

  return (
    <section className="container grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-2" aria-label="Skins">
      <Chevron label="Previous skins" path="M10 3 5 8l5 5" disabled={atStart} onClick={() => turn(-1)} />
      <ul
        ref={strip}
        className="scrollbar-none flex gap-3 overflow-x-auto overscroll-x-contain scroll-smooth p-1 motion-reduce:scroll-auto"
        onScroll={measure}
      >
        {featured.map((skin, index) => (
          <li key={skin.name} className="flex flex-none flex-col items-center gap-1">
            <button
              className="group flex w-34 flex-col gap-2 cursor-pointer rounded-sm outline-none!"
              aria-pressed={skin.name === current}
              aria-busy={skin.name === pending}
              onPointerEnter={() => onNear([skin])}
              onPointerDown={() => onNear([skin])}
              onClick={() => onPick(skin)}
              onKeyDown={event => step(event, index)}
            >
              <img
                className="h-24 w-full rounded-sm object-contain p-2 transition-opacity duration-160 ease-[ease] group-aria-busy:opacity-40 group-aria-pressed:ring-2 group-aria-pressed:ring-accent group-focus-visible:outline-3 group-focus-visible:outline-accent motion-reduce:transition-none"
                src={skin.picture}
                alt=""
                loading="lazy"
                draggable={false}
              />
              <span className="truncate text-xs text-muted group-aria-pressed:text-ink">{skin.name}</span>
            </button>
            {skin.file ? (
              <a
                className="rounded-sm text-xs text-link hover:underline"
                href={skin.file}
                download
                aria-label={`Download ${skin.name}`}
              >
                Download
              </a>
            ) : (
              <span className="text-xs text-muted">Built in</span>
            )}
          </li>
        ))}
      </ul>
      <Chevron label="Next skins" path="m6 3 5 5-5 5" disabled={atEnd} onClick={() => turn(1)} />
    </section>
  )
}
