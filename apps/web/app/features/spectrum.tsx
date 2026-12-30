const css = `
@keyframes spectrum {
  0% { transform: scaleY(.35) }
  20% { transform: scaleY(.9) }
  40% { transform: scaleY(.5) }
  60% { transform: scaleY(1) }
  80% { transform: scaleY(.6) }
  100% { transform: scaleY(.35) }
}`

export function Spectrum({ bars, className }: { bars: number; className: string }) {
  return (
    <>
      <style href="spectrum" precedence="default">{css}</style>
      <div
        className={`flex items-end gap-[3px] [mask-image:repeating-linear-gradient(to_top,#000_0_4px,#0000_4px_6px)] ${className}`}
        aria-hidden="true"
      >
        {Array.from({ length: bars }, (_, i) => (
          <i
            key={i}
            className="min-w-0 flex-1 origin-bottom animate-[spectrum_1s_ease-in-out_infinite] bg-current motion-reduce:animate-none"
            style={{
              height: `${Math.round(92 - (i / bars) * 58 + Math.sin(i * 1.7) * 8)}%`,
              animationDuration: `${1100 + ((i * 370) % 900)}ms`,
              animationDelay: `${-((i * 530) % 1700)}ms`,
            }}
          />
        ))}
      </div>
    </>
  )
}
