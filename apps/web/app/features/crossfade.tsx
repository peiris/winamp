const count = 40
const loudness = (i: number, seed: number) => 0.34 + 0.66 * Math.abs(Math.sin(i * 0.83 + seed) * Math.cos(i * 0.31 + seed * 2))
const rise = (x: number) => {
  const t = Math.min(1, Math.max(0, (x - 0.3) / 0.4))
  return t * t * (3 - 2 * t)
}
const bars = Array.from({ length: count }, (_, i) => ({
  x: i * 7,
  out: Math.round(150 * loudness(i, 1) * (1 - rise(i / count))),
  in: Math.round(150 * loudness(i, 4) * rise(i / count)),
}))

const css = `
@keyframes crossfade-head { from { transform: translateX(-10px) } to { transform: translateX(286px) } }`

export function Crossfade() {
  return (
    <>
      <style href="crossfade" precedence="default">{css}</style>
      <svg className="size-full" viewBox="0 0 276 200" preserveAspectRatio="xMidYMid slice">
        <defs>
          <linearGradient id="crossfade-out" gradientUnits="userSpaceOnUse" y1="25" x2="0" y2="175">
            <stop stopColor="#4db1ff" />
            <stop offset="1" stopColor="#0057d6" />
          </linearGradient>
          <linearGradient id="crossfade-in" gradientUnits="userSpaceOnUse" y1="25" x2="0" y2="175">
            <stop stopColor="#ffb52e" />
            <stop offset="1" stopColor="#ff4d1c" />
          </linearGradient>
        </defs>
        {bars.map(bar => (
          <g key={bar.x}>
            {bar.out > 3 && <rect fill="url(#crossfade-out)" x={bar.x} y={100 - bar.out / 2} width="4" height={bar.out} rx="2" />}
            {bar.in > 3 && <rect fill="url(#crossfade-in)" x={bar.x + (bar.out > 3 ? 3 : 0)} y={100 - bar.in / 2} width="4" height={bar.in} rx="2" />}
          </g>
        ))}
        <g className="animate-[crossfade-head_7s_linear_infinite] motion-reduce:animate-none" style={{ transform: 'translateX(138px)' }}>
          <path className="stroke-ink stroke-2" strokeLinecap="round" d="M0 14V186" />
          <circle className="fill-ink" cy="14" r="5" />
        </g>
      </svg>
    </>
  )
}
