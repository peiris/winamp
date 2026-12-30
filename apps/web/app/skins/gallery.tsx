'use client'

import { useEffect, useRef, useState } from 'react'
import { usePlayer } from '../player-frame'
import { groups, type Skin } from '../skins'
import { asset } from '../assets'

function PlayerDialog({ skin, onClose }: { skin: Skin; onClose: () => void }) {
  const dialog = useRef<HTMLDialogElement>(null)
  const { player } = usePlayer(() => skin)

  useEffect(() => {
    if (!dialog.current!.open) dialog.current!.showModal()
  }, [])

  return (
    <dialog
      ref={dialog}
      className="size-full max-h-none max-w-none grid-cols-1 place-items-center overflow-hidden bg-transparent backdrop:bg-black/50 open:grid"
      aria-label={`${skin.name} skin`}
      onClose={onClose}
      onClick={event => event.target === dialog.current && dialog.current.close()}
    >
      <div className="container relative h-[min(664px,100%-32px)] rounded-md bg-panel sm:rounded-lg">
        <h2 className="absolute top-6 left-4 text-base/5 font-semibold text-balance sm:left-8">{skin.name}</h2>
        <p className="absolute inset-x-4 bottom-4 flex gap-2 sm:inset-x-auto sm:top-4 sm:right-16 sm:bottom-auto">
          {skin.file && (
            <a
              className="flex h-9 flex-1 items-center justify-center gap-2 rounded-full px-2 text-sm/6 whitespace-nowrap sm:flex-initial sm:px-4 bg-control text-ink hover:bg-control-hover"
              href={skin.file}
              download
            >
              Download Skin
            </a>
          )}
          <a
            className="flex h-9 flex-1 items-center justify-center gap-2 rounded-full px-2 text-sm/6 whitespace-nowrap sm:flex-initial sm:px-4 bg-accent text-white hover:bg-accent-hover"
            href={asset('/winamp-1.0.dmg')}
            download
          >
            <img className="-mt-0.5" src={asset('/assets/apple.svg')} width="13" height="15" alt="" />
            Download App
          </a>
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

export function Gallery() {
  const [chosen, setChosen] = useState<Skin | null>(null)
  return (
    <>
      <div className="flex flex-col gap-16">
        {groups.map(({ title, skins }) => (
          <section key={title} className="container flex flex-col gap-6" aria-label={title}>
            <h2 className="flex items-baseline gap-2.5 text-2xl font-semibold text-balance">
              {title} <small className="text-base/8 font-normal text-muted">{skins.length}</small>
            </h2>
            <ul className="grid grid-cols-[repeat(auto-fill,minmax(min(50%_-_8px,200px),1fr))] gap-x-4 gap-y-8">
              {skins.map(skin => (
                <li key={skin.name} className="grid grid-cols-[minmax(0,1fr)_auto] gap-x-2 text-sm">
                  <button
                    className="group col-span-full row-start-1 grid cursor-pointer grid-cols-subgrid grid-rows-[auto_auto] gap-y-2 rounded-md text-left"
                    aria-haspopup="dialog"
                    onClick={() => setChosen(skin)}
                  >
                    <img
                      className="col-span-full h-32 w-full rounded-md bg-panel object-contain p-3 transition-colors duration-160 ease-[ease] group-hover:bg-panel-hover motion-reduce:transition-none sm:h-42 sm:p-4"
                      src={skin.picture}
                      alt=""
                      loading="lazy"
                    />
                    <span className="truncate">{skin.name}</span>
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
          </section>
        ))}
      </div>
      {chosen && <PlayerDialog skin={chosen} onClose={() => setChosen(null)} />}
    </>
  )
}
