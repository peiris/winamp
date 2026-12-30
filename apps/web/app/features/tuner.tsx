const perStation = 36
const first = 88
const last = 108
const ticks = Array.from({ length: (last - first) * 2 + 1 }, (_, i) => first + i / 2)
const place = (station: number) => `translateX(${-(station - first) * perStation}px)`

const css = `
@keyframes tuner {
  0%, 20%, 100% { transform: ${place(99)} }
  27%, 45% { transform: ${place(103)} }
  54%, 70% { transform: ${place(95)} }
  78%, 92% { transform: ${place(97)} }
}`

export function Tuner() {
  return (
    <>
      <style href="tuner" precedence="default">{css}</style>
      <div className="relative size-full overflow-hidden bg-[radial-gradient(90%_75%_at_50%_55%,#ffb13d,#e2700c_45%,#6b2400_80%,#2a0e02)]">
        <div className="absolute top-1/2 left-1/2 -mt-20 animate-[tuner_12s_cubic-bezier(.5,0,.15,1)_infinite] motion-reduce:animate-none" style={{ transform: place(99) }}>
          <svg className="h-40 overflow-visible" width={(last - first) * perStation} viewBox={`0 0 ${(last - first) * perStation} 160`}>
            {ticks.map(station => {
              const x = (station - first) * perStation
              const isNamed = station % 2 === 0
              return (
                <g key={station} fill="#2b0f00" stroke="#2b0f00">
                  <path strokeWidth={isNamed ? 3 : 1.5} strokeLinecap="round" d={`M${x} ${isNamed ? 66 : station % 1 ? 84 : 76}V98`} />
                  {isNamed && (
                    <text x={x} y="48" stroke="none" fontSize="28" fontWeight="600" letterSpacing="-1" textAnchor="middle">{station}</text>
                  )}
                  {isNamed && (
                    <text x={x} y="128" stroke="none" fontSize="13" fontWeight="600" opacity=".6" textAnchor="middle">{540 + (station - first) * 50}</text>
                  )}
                </g>
              )
            })}
          </svg>
        </div>
        <i className="absolute inset-y-0 left-1/2 w-1 -translate-x-1/2 bg-linear-to-r from-[#ff5a48] to-[#c80f00] shadow-[0_0_14px_#ff2a12,3px_0_6px_#00000059]" />
        <i className="absolute inset-0 bg-[linear-gradient(90deg,#140500e6,#0000_32%_68%,#140500e6),linear-gradient(#ffffff4d,#ffffff14_38%,#0000_38.5%)] shadow-[inset_0_10px_22px_#0000008c,inset_0_-10px_22px_#00000073]" />
      </div>
    </>
  )
}
