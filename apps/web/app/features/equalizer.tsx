import type { CSSProperties } from 'react'

const bands = ['70', '180', '320', '600', '1K', '3K', '6K', '12K', '14K', '16K']
const rock = [5, 3, -3, -5, -2, 3, 6, 7, 7, 7]
const pop = [-1, 3, 5, 6, 4, 0, -2, -2, -1, -1]
const bass = [8, 7, 5, 2, -1, -3, -4, -3, -1, 1]
const share = (gain: number) => (gain + 12) / 24

const css = `
@keyframes fader {
  0%, 26%, 100% { transform: translateY(calc(var(--rock) * -138px)) }
  34%, 60% { transform: translateY(calc(var(--pop) * -138px)) }
  68%, 93% { transform: translateY(calc(var(--bass) * -138px)) }
}
@keyframes fader-fill {
  0%, 26%, 100% { transform: scaleY(var(--rock)) }
  34%, 60% { transform: scaleY(var(--pop)) }
  68%, 93% { transform: scaleY(var(--bass)) }
}`

export function Equalizer() {
  return (
    <>
      <style href="equalizer" precedence="default">{css}</style>
      <div className="grid w-full grid-cols-10 px-3 pt-8 sm:px-6">
        {bands.map((band, i) => (
          <div
            key={band}
            className="flex flex-col items-center gap-3 [--ease:cubic-bezier(.3,1.25,.5,1)]"
            style={{ '--rock': share(rock[i]), '--pop': share(pop[i]), '--bass': share(bass[i]), '--late': `${i * 35}ms` } as CSSProperties}
          >
            <div className="relative h-41 w-full max-w-9">
              <div className="absolute inset-x-0 inset-y-3 bg-[repeating-linear-gradient(#0000_0_16.25px,#c4c4cb_16.25px_17.25px)] [mask-image:linear-gradient(90deg,#000_22%,#0000_22%_78%,#000_78%)]" />
              <div className="absolute inset-y-1 left-1/2 w-2 -translate-x-1/2 overflow-hidden rounded-full bg-[#d3d3da] shadow-[inset_0_1px_3px_#00000047,0_1px_0_#fff]">
                <div className="size-full origin-bottom animate-[fader-fill_9s_var(--ease)_var(--late)_infinite] bg-linear-to-t from-[#0050c8] to-[#3aa0ff] motion-reduce:animate-none" style={{ transform: 'scaleY(var(--rock))' }} />
              </div>
              <div
                className="absolute inset-x-0 bottom-0 mx-auto h-6.5 w-full max-w-8.5 animate-[fader_9s_var(--ease)_var(--late)_infinite] rounded-[7px] bg-[linear-gradient(#fff,#f3f3f6_42%,#c9c9d1_46%_54%,#e9e9ee_58%,#d6d6dd)] shadow-[inset_0_0_0_.5px_#00000024,inset_0_1px_0_#fff,0_1px_2px_#00000040,0_7px_10px_-2px_#00000040] motion-reduce:animate-none"
                style={{ transform: 'translateY(calc(var(--rock) * -138px))' }}
              >
                <i className="absolute inset-x-1.5 top-1/2 h-0.5 -translate-y-1/2 rounded-full bg-accent" />
              </div>
            </div>
            <span className="text-[11px]/4 font-medium text-muted tabular-nums">{band}</span>
          </div>
        ))}
      </div>
    </>
  )
}
