const keys = [
  { letter: 'Z', icon: 'M5 5h3v14H5zM20 5v14L9 12z' },
  { letter: 'X', icon: 'M7 4.5v15L20 12z' },
  { letter: 'C', icon: 'M6 5h4v14H6zM14 5h4v14h-4z' },
  { letter: 'V', icon: 'M6 6h12v12H6z' },
  { letter: 'B', icon: 'M4 5v14l11-7zM16 5h3v14h-3z' },
]

const css = `
@keyframes key-press {
  0%, 7%, 100% { transform: none }
  2%, 4% { transform: translateY(5px) }
}`

export function Keys() {
  return (
    <>
      <style href="keys" precedence="default">{css}</style>
      <div className="grid w-full max-w-135 grid-cols-5 gap-1.5 px-4 sm:gap-2.5 sm:px-6">
        {keys.map(({ letter, icon }, i) => {
          const isPlay = letter === 'X'
          return (
            <div
              key={letter}
              className={`relative aspect-8/9 rounded-[16px] shadow-[inset_0_0_0_.5px_#00000040,inset_0_-2px_3px_#00000040,0_2px_3px_#00000033,0_14px_18px_-6px_#0000004d] ${
                isPlay ? 'bg-linear-to-b from-[#0062c9] to-[#00408c]' : 'bg-linear-to-b from-[#d3d3da] to-[#a5a5af]'
              }`}
            >
              <kbd
                className={`absolute inset-x-[8%] top-[4%] bottom-[17%] animate-[key-press_6s_ease-out_infinite] rounded-[12px] font-sans motion-reduce:animate-none ${
                  isPlay
                    ? 'bg-linear-to-b from-[#1684f5] to-[#3a9dff] text-white shadow-[inset_0_1px_0_#ffffff80,0_2px_3px_#00224d80]'
                    : 'bg-linear-to-b from-[#f1f1f4] to-white shadow-[inset_0_1px_0_#fff,0_2px_3px_#00000038]'
                }`}
                style={{ animationDelay: `${i * 900 + 600}ms` }}
              >
                <span className="absolute top-[9%] left-[13%] text-base font-semibold sm:text-xl">{letter}</span>
                <svg className="absolute right-[11%] bottom-[11%] w-[38%] fill-current stroke-current stroke-1" viewBox="0 0 24 24" strokeLinejoin="round">
                  <path d={icon} />
                </svg>
              </kbd>
            </div>
          )
        })}
      </div>
    </>
  )
}
