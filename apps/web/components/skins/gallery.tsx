'use client'

import { useLayoutEffect, useRef, useState } from 'react'
import { usePlayer } from '@/hooks/use-player'
import { groups, type Group, type Skin } from '@/lib/skins'

function PlayerDialog({ skin, onClose }: { skin: Skin; onClose: () => void }) {
  const dialog = useRef<HTMLDialogElement>(null)
  const { player } = usePlayer(() => skin)

  useLayoutEffect(() => {
    const element = dialog.current!
    element.showModal()
    return () => element.close()
  }, [])

  return (
    <dialog
      ref={dialog}
      className="size-full max-h-none max-w-none grid-cols-1 place-items-center overflow-hidden bg-transparent backdrop:bg-black/50 open:grid"
      aria-label={`${skin.name} skin`}
      onClose={() => !dialog.current?.open && onClose()}
      onClick={event => event.target === dialog.current && dialog.current.close()}
    >
      <div className="container relative h-[min(664px,100%-32px)] rounded-md bg-panel sm:rounded-lg">
        <h2 className="absolute top-6 left-4 text-base/5 font-semibold text-balance sm:left-8">{skin.name}</h2>
        <p className="absolute inset-x-4 bottom-4 flex gap-2 sm:inset-x-auto sm:top-4 sm:right-16 sm:bottom-auto">
          {skin.file && (
            <a
              className="flex h-9 flex-1 items-center justify-center gap-2 rounded-full px-2 text-sm/6 whitespace-nowrap sm:flex-initial sm:px-4 bg-ink text-white hover:bg-ink-soft"
              href={skin.file}
              download
            >
              <svg className="-mt-0.5 size-4 fill-none stroke-white stroke-[1.8]" viewBox="0 0 16 16" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M8 2.5v8m-3.5-3.5L8 10.5 11.5 7M3 13.5h10" /></svg>
              Download Skin
            </a>
          )}
        </p>
        <button
          className="absolute top-4 right-4 grid size-9 cursor-pointer place-items-center rounded-full bg-control hover:bg-control-hover"
          aria-label="Close"
          onClick={() => dialog.current!.close()}
        >
          <svg className="size-4 stroke-ink stroke-[1.8]" viewBox="0 0 16 16" strokeLinecap="round"><path d="m4 4 8 8m0-8-8 8" /></svg>
        </button>
        <div className="absolute inset-x-4 top-16 bottom-17 sm:inset-x-8 sm:bottom-8" data-player-home />
      </div>
      {player}
    </dialog>
  )
}

const firstRows = 4
const moreRows = 2

function Section({ title, skins, isPaged, onChoose }: Group & { onChoose: (skin: Skin) => void }) {
  const grid = useRef<HTMLUListElement>(null)
  const [columns, setColumns] = useState(5)
  const [rows, setRows] = useState(firstRows)
  const shown = isPaged ? skins.slice(0, rows * columns) : skins

  useLayoutEffect(() => {
    const element = grid.current!
    const measure = () => setColumns(getComputedStyle(element).gridTemplateColumns.split(' ').length)
    measure()
    const observer = new ResizeObserver(measure)
    observer.observe(element)
    return () => observer.disconnect()
  }, [])

  return (
    <section className="container flex flex-col gap-6" aria-label={title}>
      <h2 className="flex items-baseline gap-2.5 text-2xl font-semibold text-balance">
        {title} <small className="text-base/8 font-normal text-muted">{skins.length}</small>
      </h2>
      <ul ref={grid} className="grid grid-cols-[repeat(auto-fill,minmax(min(50%_-_8px,200px),1fr))] gap-x-4 gap-y-8">
        {shown.map(skin => (
          <li key={skin.name} className="grid grid-cols-[minmax(0,1fr)_auto] gap-x-2 text-sm">
            <button
              className="group col-span-full row-start-1 grid cursor-pointer grid-cols-subgrid grid-rows-[auto_auto] gap-y-2 rounded-md text-left"
              aria-haspopup="dialog"
              onClick={() => onChoose(skin)}
            >
              <img
                className="col-span-full h-32 w-full rounded-md bg-panel object-contain p-3 transition-colors duration-160 ease-[ease] group-hover:bg-panel-hover motion-reduce:transition-none sm:h-42 sm:p-4"
                src={skin.picture}
                alt={`${skin.name} skin`}
                loading="lazy"
              />
              <span className="truncate" aria-hidden="true">{skin.name}</span>
            </button>
            {skin.file && (
              <a
                className="col-start-2 row-start-1 self-end text-link hover:underline"
                href={skin.file}
                download
                aria-label={`Download ${skin.name}`}
              >
                Download
              </a>
            )}
          </li>
        ))}
      </ul>
      {shown.length < skins.length && (
        <button
          className="cursor-pointer self-center rounded-full bg-control px-5 py-3 text-md hover:bg-control-hover"
          onClick={() => setRows(rows + moreRows)}
        >
          Show more
        </button>
      )}
    </section>
  )
}

export function Gallery() {
  const [chosen, setChosen] = useState<Skin | null>(null)
  return (
    <>
      <div className="flex flex-col gap-16">
        {groups.map(group => (
          <Section key={group.title} {...group} onChoose={setChosen} />
        ))}
      </div>
      {chosen && <PlayerDialog skin={chosen} onClose={() => setChosen(null)} />}
    </>
  )
}
