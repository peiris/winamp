const lines = ['Dim the lights', 'Turn it up', 'One more song', 'Until sunrise']
const step = 48
const seconds = 10
const at = (line: number) => `translateY(${-(line + 0.5) * step}px)`

const css = `
@keyframes lyrics-scroll {
  0%, 20% { transform: ${at(4)} }
  25%, 45% { transform: ${at(5)} }
  50%, 70% { transform: ${at(6)} }
  75%, 95% { transform: ${at(7)} }
  100% { transform: ${at(8)} }
}
@keyframes lyrics-sing {
  0% { background-position: 100% 0 }
  17%, 21% { background-position: 50% 0 }
  25%, 100% { background-position: 0 0 }
}`

export function Lyrics() {
  return (
    <>
      <style href="lyrics" precedence="default">{css}</style>
      <div className="relative size-full overflow-hidden [mask-image:linear-gradient(#0000,#000_40%_65%,#0000)]">
        <div
          className="absolute top-1/2 left-6 animate-[lyrics-scroll_10s_cubic-bezier(.6,0,.2,1)_infinite] motion-reduce:animate-none"
          style={{ transform: at(4) }}
        >
          {[...lines, ...lines, ...lines].map((line, i) => (
            <span
              key={i}
              className="block w-fit animate-[lyrics-sing_10s_linear_infinite] bg-[linear-gradient(90deg,#ffffff61_33.3%,#fff_33.3%_66.6%,#ffffff61_66.6%)] bg-size-[300%_100%] bg-clip-text text-[30px] font-bold tracking-[-.035em] whitespace-nowrap text-transparent motion-reduce:animate-none"
              style={{
                height: step,
                lineHeight: `${step}px`,
                backgroundPosition: i === 4 ? '50% 0' : '0 0',
                animationDelay: `${((i % lines.length) * seconds) / lines.length - seconds}s`,
              }}
            >
              {line}
            </span>
          ))}
        </div>
      </div>
    </>
  )
}
