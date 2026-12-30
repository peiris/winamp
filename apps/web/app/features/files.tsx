const sheets = [
  { type: 'NSF', color: '#e8352b', light: '#ff978f', place: 'translate(-70px, 10px) rotate(-13deg) scale(.9)', x: 14 },
  { type: 'FLAC', color: '#f08a00', light: '#ffc876', place: 'translate(70px, 10px) rotate(13deg) scale(.9)', x: 55 },
  { type: 'MP3', color: '#0071e3', light: '#86c3ff', place: 'none', x: 14 },
]

export function Files() {
  return (
    <div className="relative h-36 w-27">
      {sheets.map(({ type, color, light, place, x }) => (
        <svg
          key={type}
          className="absolute inset-0 size-full overflow-visible drop-shadow-[0_8px_10px_#00000038]"
          style={{ transform: place }}
          viewBox="0 0 120 160"
        >
          <defs>
            <linearGradient id={`sheet-${type}`} x2="0" y2="1">
              <stop stopColor="#fff" stopOpacity=".26" />
              <stop offset=".6" stopColor="#fff" stopOpacity="0" />
            </linearGradient>
          </defs>
          <path fill={color} d="M14 0H84L120 36V146A14 14 0 0 1 106 160H14A14 14 0 0 1 0 146V14A14 14 0 0 1 14 0Z" />
          <path fill={`url(#sheet-${type})`} d="M14 0H84L120 36V146A14 14 0 0 1 106 160H14A14 14 0 0 1 0 146V14A14 14 0 0 1 14 0Z" />
          <path fill="#000" fillOpacity=".16" d="M84 36H120V62Z" />
          <path fill={light} d="M84 0L120 36H94A10 10 0 0 1 84 26Z" />
          <path
            fill="#fff"
            transform={`translate(${type === 'FLAC' ? 62 : 14} 42) scale(2.3)`}
            d="M16.8 3.2v12.9a3.4 3.1 0 1 1-2-2.8V7.6L6.8 9.3v9a3.4 3.1 0 1 1-2-2.8V5.7a1 1 0 0 1 .8-1l10-2.1a1 1 0 0 1 1.2.6Z"
          />
          <text x={x} y="143" fill="#fff" fontSize={place === 'none' ? 29 : 23} fontWeight="700" letterSpacing="-1">{type}</text>
        </svg>
      ))}
    </div>
  )
}
