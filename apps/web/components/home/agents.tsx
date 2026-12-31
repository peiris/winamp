import type { ReactNode } from 'react'
import { asset } from '@/lib/assets'

interface IconProps {
  size: number
  className?: string
  children: ReactNode
}

const Icon = ({ size, className = 'stroke-[1.7]', children }: IconProps) => (
  <svg
    className={`flex-none fill-none stroke-current ${className}`}
    width={size}
    height={size}
    viewBox="0 0 24 24"
    strokeLinecap="round"
    strokeLinejoin="round"
  >
    {children}
  </svg>
)
const Picture = () => (
  <Icon size={17}>
    <rect x="3" y="3" width="18" height="18" rx="4" />
    <circle cx="9" cy="9" r="2" />
    <path d="m21 15-3.1-3.1a2 2 0 0 0-2.8 0L6 21" />
  </Icon>
)

const ideas = ['A boombox with a tape deck', 'A cup of boba tea', 'My old guitar amp']
const skins = [
  { file: 'espresso-machine', name: 'Espresso Machine', width: 415, height: 368, fit: 'grow-217' },
  { file: 'virtual-pet-egg', name: 'Virtual Pet Egg', width: 263, height: 336, fit: 'grow-156 -mr-[2%]' },
  { file: 'ironman-suit', name: 'Ironman Suit', width: 600, height: 373, fit: 'grow-264' },
]

export function Agents() {
  return (
    <article className="flex flex-col items-center gap-10 rounded-md bg-panel p-6 sm:rounded-lg sm:p-15 sm:pb-20">
      <div className="flex flex-col items-center gap-5 text-center">
        <div className="flex flex-col gap-1 w-full">
          <h2 className="text-base font-semibold">Install the App</h2>
          <h3 className="text-2xl leading-9 font-semibold">Then, Ask your AI agent for a skin</h3>
        </div>
        <p className="max-w-130 text-md text-balance text-muted">
          Winamp teaches Claude Code, Codex and other agents on your Mac how to make skins. Describe an idea or add a
          picture, and your agent does the rest.
        </p>
      </div>
      <div className="flex w-full flex-col items-center">
        <div
          className="flex w-full flex-col items-center gap-6 rounded-sm bg-white pb-20 text-md tracking-[-.012em] text-chat shadow-chat sm:gap-12 sm:pb-32"
          role="img"
          aria-label="A new chat with a photo of an espresso machine and the request: Turn this photo of my espresso machine into a Winamp skin"
        >
          <div className="flex h-12 w-full items-center justify-between px-4 text-chat-muted">
            <div className="flex items-center gap-4">
              <div className="flex gap-2">
                <i className="size-3 rounded-full bg-[#ff5f57] inset-ring-[.5px] inset-ring-black/18" />
                <i className="size-3 rounded-full bg-[#febc2e] inset-ring-[.5px] inset-ring-black/18" />
                <i className="size-3 rounded-full bg-[#28c840] inset-ring-[.5px] inset-ring-black/18" />
              </div>
              <Icon size={19}>
                <rect x="3" y="3" width="18" height="18" rx="4" />
                <path d="M9 3v18" />
              </Icon>
              <Icon size={18}>
                <path d="M12 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7" />
                <path d="M18.375 2.625a1 1 0 0 1 3 3l-9.013 9.014a2 2 0 0 1-.853.505l-2.873.84a.5.5 0 0 1-.62-.62l.84-2.873a2 2 0 0 1 .506-.852z" />
              </Icon>
            </div>
            <Icon size={19} className="stroke-[3.4]">
              <path d="M5 12h.01M12 12h.01M19 12h.01" />
            </Icon>
          </div>
          <div className="flex w-full flex-col items-center gap-6">
            <div className="flex w-full flex-col items-center gap-4">
              <div className="flex w-160 max-w-[calc(100%-32px)] flex-col gap-3 rounded-[12px] pt-4 pr-3 pb-3 pl-4 shadow-composer">
                <span className="relative block w-16">
                  <img className="rounded-sm" src={asset('/assets/agents/photo.webp')} width="64" height="64" alt="" loading="lazy" />
                  <b className="absolute -top-[5px] -right-[5px] grid size-4.5 place-items-center rounded-full border-[1.5px] border-white bg-chat text-white">
                    <Icon size={11} className="stroke-3">
                      <path d="M18 6 6 18M6 6l12 12" />
                    </Icon>
                  </b>
                </span>
                <p className="text-pretty after:ml-px after:inline-block after:h-4.5 after:w-[1.5px] after:bg-current after:align-[-3px]">
                  Turn this photo of my espresso machine into a Winamp skin
                </p>
                <div className="flex items-center justify-between text-chat-muted">
                  <Icon size={21}>
                    <path d="M5 12h14M12 5v14" />
                  </Icon>
                  <div className="flex items-center gap-4">
                    <span className="flex items-center gap-1 text-sm">
                      Auto
                      <Icon size={14}>
                        <path d="m6 9 6 6 6-6" />
                      </Icon>
                    </span>
                    <Icon size={19}>
                      <path d="M12 19v3M19 10v2a7 7 0 0 1-14 0v-2" />
                      <rect x="9" y="2" width="6" height="13" rx="3" />
                    </Icon>
                    <b className="grid size-8 place-items-center rounded-full bg-chat text-white">
                      <Icon size={19} className="stroke-[2.2]">
                        <path d="m5 12 7-7 7 7M12 19V5" />
                      </Icon>
                    </b>
                  </div>
                </div>
              </div>
              <ul className="flex flex-wrap justify-center gap-2 px-4 text-sm text-chat-muted">
                {ideas.map(idea => (
                  <li key={idea} className="flex h-9 items-center gap-2 rounded-full px-4 inset-ring inset-ring-black/10">
                    <Picture />
                    {idea}
                  </li>
                ))}
              </ul>
            </div>
          </div>
        </div>
        <div className="relative -mt-12 flex w-full max-w-180 items-end gap-[5%] px-2 drop-shadow-skin sm:-mt-20 sm:gap-[6%]">
          {skins.map(({ file, name, width, height, fit }) => (
            <img
              key={file}
              className={`min-w-0 flex-1 ${fit}`}
              src={asset(`/assets/agents/${file}.webp`)}
              width={width}
              height={height}
              alt={`${name} skin`}
              loading="lazy"
            />
          ))}
        </div>
      </div>
    </article>
  )
}
