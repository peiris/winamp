import type { ReactNode } from 'react'
import { Spectrum } from './spectrum'

const gains = [72, 60, 42, 30, 38, 55, 68, 76]
const songs = [82, 64, 90, 56, 74, 86, 48, 70, 60]

const css = `
@keyframes snap-list {
  0%, 12%, 100% { transform: translate(20px, 14px) rotate(3deg) }
  22%, 88% { transform: none }
}
@keyframes snap-equalizer {
  0%, 26%, 100% { transform: translate(-12px, 20px) rotate(-3deg) }
  36%, 88% { transform: none }
}`

function Pane({ className, children }: { className: string; children: ReactNode }) {
  return (
    <div className={`absolute flex flex-col gap-1.5 rounded-[6px] bg-linear-to-b from-[#f4f6fa] to-[#b9c1d1] p-1.5 pt-0 shadow-[0_0_0_1px_#101c38,inset_0_1px_0_#fff,0_10px_18px_-4px_#00000073] motion-reduce:animate-none ${className}`}>
      <div className="-mx-1.5 flex h-4 flex-none items-center gap-1 rounded-t-[6px] bg-linear-to-b from-[#4a6299] to-[#1b2b52] px-1.5">
        <i className="h-0.5 flex-1 rounded-full bg-white/45" />
        <i className="size-1.5 rounded-[2px] bg-white" />
      </div>
      {children}
    </div>
  )
}

export function Windows() {
  return (
    <>
      <style href="windows" precedence="default">{css}</style>
      <div className="relative h-43 w-55 flex-none">
        <Pane className="top-0 left-0 h-21 w-32">
          <div className="flex min-h-0 flex-1 items-end rounded-[4px] bg-linear-to-b from-[#1d315f] to-[#2f4d8c] p-1.5 shadow-[inset_0_1px_3px_#000000a6]">
            <Spectrum bars={14} className="h-full w-full text-[#8fe3ff]" />
          </div>
          <div className="flex items-center gap-1">
            {[0, 1, 2, 3].map(i => (
              <i key={i} className={`size-3.5 rounded-full shadow-[0_0_0_1px_#26345a,inset_0_1px_0_#fff] ${i === 1 ? 'bg-[#ff9d1e]' : 'bg-linear-to-b from-white to-[#c5ccda]'}`} />
            ))}
            <i className="ml-1 h-1.5 flex-1 rounded-full bg-linear-to-r from-[#2f7df0] from-60% to-[#6d7890] to-60% shadow-[inset_0_1px_1px_#00000059]" />
          </div>
        </Pane>
        <Pane className="top-22 left-0 h-21 w-32 animate-[snap-equalizer_7s_cubic-bezier(.3,1.3,.5,1)_infinite]">
          <div className="flex flex-1 justify-between px-1.5 pb-0.5">
            {gains.map((gain, i) => (
              <i key={i} className="relative h-full w-1 rounded-full bg-[#3b4a6b]">
                <i className="absolute left-1/2 h-2 w-2.5 -translate-x-1/2 rounded-[3px] bg-linear-to-b from-white to-[#cfd5e1] shadow-[0_0_0_1px_#26345a]" style={{ bottom: `${gain}%` }} />
              </i>
            ))}
          </div>
        </Pane>
        <Pane className="top-0 left-33 h-43 w-22 animate-[snap-list_7s_cubic-bezier(.3,1.3,.5,1)_infinite]">
          <div className="flex flex-1 flex-col justify-between rounded-[4px] bg-[#1c3d7d] px-1 py-2 shadow-[inset_0_1px_3px_#000000a6]">
            {songs.map((length, i) => (
              <span key={i} className={`flex h-3 items-center rounded-[2px] px-1 ${i === 2 ? 'bg-[#ff9d1e]' : ''}`}>
                <i className={`h-1 rounded-full ${i === 2 ? 'bg-white' : 'bg-white/60'}`} style={{ width: `${length}%` }} />
              </span>
            ))}
          </div>
        </Pane>
      </div>
    </>
  )
}
