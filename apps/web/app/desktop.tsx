import type { ReactNode } from 'react'

const app = 'Winamp'
const menus = ['File', 'Edit', 'Play', 'Options', 'View', 'Help']
const clock = { weekday: 'Sat', month: 'Dec', day: 26, time: '16:13' }

const icon = (name: string) => `/assets/dock/${name}.webp`

const dock: { name: string; src?: string; running?: boolean }[][] = [
  [
    { name: 'Finder', src: icon('finder'), running: true },
    { name: 'Apps', src: icon('apps') },
    { name: 'Safari', src: icon('safari') },
    { name: 'Messages', src: icon('messages') },
    { name: 'Mail', src: icon('mail') },
    { name: 'Maps', src: icon('maps') },
    { name: 'Photos', src: icon('photos') },
    { name: 'FaceTime', src: icon('facetime') },
    { name: 'Phone', src: icon('phone') },
    { name: 'Calendar' },
    { name: 'Contacts', src: icon('contacts') },
    { name: 'Reminders', src: icon('reminders') },
    { name: 'Notes', src: icon('notes') },
    { name: 'TV', src: icon('tv') },
    { name: 'Music', src: icon('music') },
    { name: 'App Store', src: icon('app-store') },
    { name: 'System Settings', src: icon('system-settings') },
  ],
  [{ name: 'Winamp', src: '/assets/icon.png', running: true }],
  [
    { name: 'Downloads', src: icon('downloads') },
    { name: 'Trash', src: icon('trash') },
  ],
]

export function Desktop({ children }: { children: ReactNode }) {
  return (
    <div className="desktop container mx-auto">
      <div className="menubar" aria-hidden="true">
        <img src="/assets/apple.svg" alt="" />
        <b>{app}</b>
        {menus.map(menu => (
          <span key={menu}>{menu}</span>
        ))}
        <div className="status">
          <svg viewBox="0 0 14 14" fill="none" stroke="currentColor" strokeWidth="1.2">
            <circle cx="7" cy="7" r="6.3" />
            <path d="M5.3 4.4v5.2L9.8 7Z" fill="currentColor" stroke="none" />
          </svg>
          <span className="input-source">US</span>
          <svg viewBox="0 0 14 14" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round">
            <circle cx="5.8" cy="5.8" r="4.6" />
            <path d="m9.3 9.3 3.6 3.6" strokeWidth="1.8" />
          </svg>
          <svg viewBox="0 0 14 14" fill="none" stroke="currentColor" strokeWidth="1.2">
            <rect x=".9" y=".9" width="12.2" height="5.2" rx="2.6" />
            <rect x="2.2" y="2.2" width="5" height="2.6" rx="1.3" fill="currentColor" stroke="none" />
            <path
              d="M3.5 7.3h7a3.2 3.2 0 0 1 0 6.4h-7a3.2 3.2 0 0 1 0-6.4Zm4.5 1.2a2 2 0 0 0 0 4h2.5a2 2 0 0 0 0-4Z"
              fill="currentColor"
              fillRule="evenodd"
              stroke="none"
            />
          </svg>
          <i className="siri" />
          <span>
            {clock.weekday} {clock.month} {clock.day}
          </span>
          <span>{clock.time}</span>
        </div>
      </div>
      {children}
      <div className="dock" aria-hidden="true">
        {dock.map((group, i) => (
          <ul key={i}>
            {group.map(item => (
              <li key={item.name} className={item.running ? 'running' : undefined}>
                {item.src ? (
                  <img src={item.src} alt="" />
                ) : (
                  <div className="calendar">
                    <span>{clock.weekday}</span>
                    {clock.day}
                  </div>
                )}
              </li>
            ))}
          </ul>
        ))}
      </div>
    </div>
  )
}
