import type { ReactNode } from 'react'
import { Greeting } from './greeting'

const Icon = ({ size, children }: { size: number; children: ReactNode }) => (
  <svg width={size} height={size} viewBox="0 0 24 24">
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
  { file: 'espresso-machine', name: 'Espresso Machine', width: 415, height: 368 },
  { file: 'virtual-pet-egg', name: 'Virtual Pet Egg', width: 273, height: 348 },
  { file: 'guitar-amp', name: 'Guitar Amp', width: 369, height: 288 },
]

export function Agents() {
  return (
    <article className="agents">
      <h3>Ask your AI agent for a skin</h3>
      <p>
        Winamp teaches Claude Code, Codex and other agents on your Mac how to make skins. Describe an idea or add a
        picture, and your agent does the rest.
      </p>
      <div
        className="chat"
        role="img"
        aria-label="A new chat with a photo of an espresso machine and the request: Turn this photo of my espresso machine into a Winamp skin"
      >
        <div className="chat-bar">
          <i />
          <i />
          <i />
          <Icon size={19}>
            <rect x="3" y="3" width="18" height="18" rx="4" />
            <path d="M9 3v18" />
          </Icon>
          <Icon size={18}>
            <path d="M12 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7" />
            <path d="M18.375 2.625a1 1 0 0 1 3 3l-9.013 9.014a2 2 0 0 1-.853.505l-2.873.84a.5.5 0 0 1-.62-.62l.84-2.873a2 2 0 0 1 .506-.852z" />
          </Icon>
          <Icon size={19}>
            <path className="dots" d="M5 12h.01M12 12h.01M19 12h.01" />
          </Icon>
        </div>
        <Greeting />
        <div className="composer">
          <span className="photo">
            <img src="/assets/agents/photo.webp" width="64" height="64" alt="" loading="lazy" />
            <b>
              <Icon size={11}>
                <path d="M18 6 6 18M6 6l12 12" />
              </Icon>
            </b>
          </span>
          <p>Turn this photo of my espresso machine into a Winamp skin</p>
          <div>
            <Icon size={21}>
              <path d="M5 12h14M12 5v14" />
            </Icon>
            <span>
              Auto
              <Icon size={14}>
                <path d="m6 9 6 6 6-6" />
              </Icon>
            </span>
            <Icon size={19}>
              <path d="M12 19v3M19 10v2a7 7 0 0 1-14 0v-2" />
              <rect x="9" y="2" width="6" height="13" rx="3" />
            </Icon>
            <b>
              <Icon size={19}>
                <path d="m5 12 7-7 7 7M12 19V5" />
              </Icon>
            </b>
          </div>
        </div>
        <ul>
          {ideas.map(idea => (
            <li key={idea}>
              <Picture />
              {idea}
            </li>
          ))}
        </ul>
      </div>
      <div className="made">
        {skins.map(({ file, name, width, height }) => (
          <img
            key={file}
            src={`/assets/agents/${file}.webp`}
            width={width}
            height={height}
            style={{ flexGrow: width }}
            alt={`${name} skin`}
            loading="lazy"
          />
        ))}
      </div>
    </article>
  )
}
