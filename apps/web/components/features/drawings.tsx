import type { ReactNode } from 'react'
import { Concert } from './concert'
import { Crossfade } from './crossfade'
import { Equalizer } from './equalizer'
import { Files } from './files'
import { Keys } from './keys'
import { Lyrics } from './lyrics'
import { Milkdrop } from './milkdrop'
import { Tuner } from './tuner'
import { Windows } from './windows'

function Tile({ name, about, className = '', children }: { name: string; about: string; className?: string; children: ReactNode }) {
  return (
    <article className={`relative isolate flex h-80 flex-col overflow-hidden rounded-md bg-panel sm:rounded-lg ${className}`}>
      <div className="flex min-h-0 flex-1 items-center justify-center" aria-hidden="true">
        {children}
      </div>
      <div className="relative p-6 pt-5">
        <h3 className="font-semibold">{name}</h3>
        <p className="text-md text-pretty opacity-65">{about}</p>
      </div>
    </article>
  )
}

export function Drawings() {
  return (
    <>
      <h2 className="text-title font-semibold text-balance text-center" id="features-title">
        All the good parts.
      </h2>
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 min-[961px]:grid-cols-4">
        <Tile className="sm:col-span-2" name="A 10-band equalizer" about="Save a preset, or a setting for one song.">
          <Equalizer />
        </Tile>
        <Tile name="76 file types" about="From MP3 to old game music.">
          <Files />
        </Tile>
        <Tile className="bg-[#1c0a02]! text-white" name="Live radio" about="Thousands of stations.">
          <Tuner />
        </Tile>
        <Tile className="bg-linear-to-b from-[#ff7a45] to-[#e5264f] text-white [&_p]:opacity-85" name="Timed lyrics" about="Follow along, line by line.">
          <Lyrics />
        </Tile>
        <Tile className="bg-black! text-white sm:col-span-2 max-[960px]:sm:order-last [&_p]:opacity-80" name="Milkdrop and 11 more visualizations" about="In a window, or all over your screen.">
          <Milkdrop />
        </Tile>
        <Tile name="YouTube" about="Any song, no account needed.">
          <Concert />
        </Tile>
        <Tile className="sm:col-span-2" name="The classic shortcuts" about="Previous, play, pause, stop and next, right where you left them.">
          <Keys />
        </Tile>
        <Tile name="Crossfade" about="No silence between local songs.">
          <Crossfade />
        </Tile>
        <Tile className="bg-linear-to-b from-[#58b4f5] to-[#1f6fd0] text-white [&_p]:opacity-90" name="Windows that snap" about="Move one and the rest follow.">
          <Windows />
        </Tile>
      </div>
    </>
  )
}
