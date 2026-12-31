import { asset } from '@/lib/assets'
const beams = [
  { x: 40, color: '#ff3b6b', angle: -14 },
  { x: 100, color: '#ffb020', angle: 9 },
  { x: 160, color: '#33c3ff', angle: -8 },
  { x: 220, color: '#b45cff', angle: 15 },
]
const crowd = Array.from({ length: 17 }, (_, i) => ({ x: i * 17 - 6, y: 134 + ((i * 7) % 5) * 2.4, r: 8 + ((i * 5) % 3) }))
const hands = [30, 72, 118, 171, 214]

const css = `
@keyframes concert-beam { from { transform: rotate(-9deg) } to { transform: rotate(9deg) } }
@keyframes concert-bounce { from { transform: translateY(2px) } to { transform: translateY(-3px) } }
@keyframes concert-progress { from { transform: scaleX(.12) } to { transform: scaleX(1) } }`

export function Concert() {
  return (
    <>
      <style href="concert" precedence="default">{css}</style>
      <div className="relative mx-6 aspect-260/160 w-full max-w-75 overflow-hidden rounded-sm bg-black shadow-[0_0_0_.5px_#0000004d,0_14px_24px_-8px_#00000073]">
        <svg className="size-full" viewBox="0 0 260 160" preserveAspectRatio="xMidYMid slice">
          <defs>
            <radialGradient id="concert-stage" cy=".85" r=".8">
              <stop stopColor="#ff6a3d" />
              <stop offset=".45" stopColor="#8a1f6b" />
              <stop offset="1" stopColor="#140a2e" />
            </radialGradient>
            {beams.map(({ x, color }) => (
              <linearGradient key={x} id={`concert-${x}`} x2="0" y2="1">
                <stop stopColor={color} stopOpacity=".95" />
                <stop offset="1" stopColor={color} stopOpacity="0" />
              </linearGradient>
            ))}
          </defs>
          <path fill="url(#concert-stage)" d="M0 0H260V160H0Z" />
          {beams.map(({ x, color, angle }, i) => (
            <g key={x} transform={`rotate(${angle} ${x} 0)`} className="mix-blend-screen">
              <g
                className="animate-[concert-beam_2.6s_ease-in-out_infinite_alternate] motion-reduce:animate-none"
                style={{ transformOrigin: `${x}px 0`, animationDelay: `${-i * 900}ms` }}
              >
                <path fill={`url(#concert-${x})`} d={`M${x - 3} 0H${x + 3}L${x + 30} 150H${x - 30}Z`} />
                <circle fill={color} cx={x} cy="2" r="5" />
              </g>
            </g>
          ))}
          <g fill="#0b0518" stroke="#0b0518" className="animate-[concert-bounce_.48s_ease-in-out_infinite_alternate] motion-reduce:animate-none">
            {hands.map((x, i) => (
              <path key={x} strokeWidth="5" strokeLinecap="round" d={`M${x} 150L${x + (i % 2 ? 5 : -5)} ${106 + (i % 3) * 5}`} />
            ))}
            {crowd.map(({ x, y, r }) => (
              <circle key={x} cx={x} cy={y} r={r} />
            ))}
            <path d="M0 140H260V170H0Z" />
          </g>
        </svg>
        <img className="absolute top-1/2 left-1/2 w-17 -translate-1/2 drop-shadow-[0_4px_10px_#00000080]" src={asset('/assets/youtube.svg')} width="28" height="20" alt="" />
        <i className="absolute inset-x-3 bottom-3 h-1 overflow-hidden rounded-full bg-white/35">
          <i className="block size-full origin-left animate-[concert-progress_14s_linear_infinite] bg-[#f00] motion-reduce:animate-none" style={{ transform: 'scaleX(.4)' }} />
        </i>
      </div>
    </>
  )
}
