import type { ReactNode } from 'react'
import { Greeting } from './greeting'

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
  { file: 'espresso-machine', name: 'Espresso Machine', width: 415, height: 368, grow: 'grow-415' },
  { file: 'virtual-pet-egg', name: 'Virtual Pet Egg', width: 273, height: 348, grow: 'grow-273' },
  { file: 'guitar-amp', name: 'Guitar Amp', width: 369, height: 288, grow: 'grow-369' },
]

export function Agents() {
  return (
    <article className="rounded-md bg-panel p-6 sm:rounded-lg sm:p-15">
      <h3 className="mb-2 text-center text-xl font-semibold">Ask your AI agent for a skin</h3>
      <p className="mx-auto mb-8 max-w-130 text-center text-md text-balance text-muted">
        Winamp teaches Claude Code, Codex and other agents on your Mac how to make skins. Describe an idea or add a
        picture, and your agent does the rest.
      </p>
      <div
        className="flex flex-col items-center rounded-sm bg-white pb-20 text-md tracking-[-.012em] text-chat shadow-chat sm:pb-32"
        role="img"
        aria-label="A new chat with a photo of an espresso machine and the request: Turn this photo of my espresso machine into a Winamp skin"
      >
        <div className="flex h-12 w-full items-center gap-4 px-4 text-chat-muted">
          <i className="-mr-2 size-3 rounded-full bg-[#ff5f57] inset-ring-[.5px] inset-ring-black/18" />
          <i className="-mr-2 size-3 rounded-full bg-[#febc2e] inset-ring-[.5px] inset-ring-black/18" />
          <i className="size-3 rounded-full bg-[#28c840] inset-ring-[.5px] inset-ring-black/18" />
          <Icon size={19}>
            <rect x="3" y="3" width="18" height="18" rx="4" />
            <path d="M9 3v18" />
          </Icon>
          <Icon size={18}>
            <path d="M12 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7" />
            <path d="M18.375 2.625a1 1 0 0 1 3 3l-9.013 9.014a2 2 0 0 1-.853.505l-2.873.84a.5.5 0 0 1-.62-.62l.84-2.873a2 2 0 0 1 .506-.852z" />
          </Icon>
          <Icon size={19} className="ml-auto stroke-[3.4]">
            <path d="M5 12h.01M12 12h.01M19 12h.01" />
          </Icon>
        </div>
        <Greeting />
        <div className="w-160 max-w-[calc(100%-32px)] rounded-[26px] pt-4 pr-3 pb-3 pl-4 shadow-composer">
          <span className="relative block w-16">
            <img className="rounded-sm" src="/assets/agents/photo.webp" width="64" height="64" alt="" loading="lazy" />
            <b className="absolute -top-[5px] -right-[5px] grid size-4.5 place-items-center rounded-full border-[1.5px] border-white bg-chat text-white">
              <Icon size={11} className="stroke-3">
                <path d="M18 6 6 18M6 6l12 12" />
              </Icon>
            </b>
          </span>
          <p className="my-3 text-pretty after:ml-px after:inline-block after:h-4.5 after:w-[1.5px] after:bg-current after:align-[-3px]">
            Turn this photo of my espresso machine into a Winamp skin
          </p>
          <div className="flex items-center gap-4 text-chat-muted">
            <Icon size={21}>
              <path d="M5 12h14M12 5v14" />
            </Icon>
            <span className="ml-auto flex items-center gap-1 text-sm">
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
        <ul className="mx-4 mt-4 flex flex-wrap justify-center gap-2 text-sm text-chat-muted">
          {ideas.map(idea => (
            <li key={idea} className="flex h-9 items-center gap-2 rounded-full px-4 inset-ring inset-ring-black/10">
              <Picture />
              {idea}
            </li>
          ))}
        </ul>
      </div>
      <div className="relative mx-auto -mt-12 flex max-w-160 items-end gap-[5%] px-2 drop-shadow-skin sm:-mt-20 sm:gap-[6%]">
        {skins.map(({ file, name, width, height, grow }) => (
          <img
            key={file}
            className={`min-w-0 flex-1 ${grow}`}
            src={`/assets/agents/${file}.webp`}
            width={width}
            height={height}
            alt={`${name} skin`}
            loading="lazy"
          />
        ))}
      </div>
    </article>
  )
}
