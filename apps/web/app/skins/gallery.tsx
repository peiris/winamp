'use client'

import { useEffect, useRef, useState } from 'react'
import { usePlayer } from '../player-frame'
import { groups, type Skin } from '../skins'

function PlayerDialog({ skin, onClose }: { skin: Skin; onClose: () => void }) {
  const dialog = useRef<HTMLDialogElement>(null)
  const { player } = usePlayer(() => skin)

  useEffect(() => {
    if (!dialog.current!.open) dialog.current!.showModal()
  }, [])

  return (
    <dialog
      ref={dialog}
      className="tryout"
      aria-label={`${skin.name} skin`}
      onClose={onClose}
      onClick={event => event.target === dialog.current && dialog.current.close()}
    >
      <div className="desk">
        <h2>{skin.name}</h2>
        <p>
          {skin.file && (
            <a href={skin.file} download>
              Download Skin
            </a>
          )}
          <a className="app" href="/winamp-1.0.dmg" download>
            <img src="/assets/apple.svg" width="13" height="15" alt="" />
            Download App
          </a>
        </p>
        <button aria-label="Close" onClick={() => dialog.current!.close()}>
          <svg viewBox="0 0 16 16"><path d="m4 4 8 8m0-8-8 8" /></svg>
        </button>
        <div data-player-home />
      </div>
      {player}
    </dialog>
  )
}

export function Gallery() {
  const [chosen, setChosen] = useState<Skin | null>(null)
  return (
    <>
      {groups.map(({ title, skins }) => (
        <section key={title} aria-label={title}>
          <h2>
            {title} <small>{skins.length}</small>
          </h2>
          <ul>
            {skins.map(skin => (
              <li key={skin.name}>
                <button aria-haspopup="dialog" onClick={() => setChosen(skin)}>
                  <img src={skin.picture} alt="" loading="lazy" />
                  <span>{skin.name}</span>
                </button>
                {skin.file && (
                  <a href={skin.file} download aria-label={`Download ${skin.name}`}>
                    Download
                  </a>
                )}
              </li>
            ))}
          </ul>
        </section>
      ))}
      {chosen && <PlayerDialog skin={chosen} onClose={() => setChosen(null)} />}
    </>
  )
}
