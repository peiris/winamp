import Link from 'next/link'

async function countStars() {
  try {
    const reply = await fetch('https://api.github.com/repos/peiris/winamp', { next: { revalidate: 3600 } })
    if (!reply.ok) return null
    const { stargazers_count: stars } = await reply.json()
    return new Intl.NumberFormat('en', { notation: 'compact', maximumFractionDigits: 1 }).format(stars)
  } catch {
    return null
  }
}

export async function Header() {
  const stars = await countStars()
  return (
    <header>
      <Link className="brand" href="/">
        <img src="/assets/icon.png" alt="" width="44" height="44" />
        Winamp for Mac
      </Link>
      <nav>
        <Link href="/skins">
          <img src="/assets/palette.svg" width="18" height="18" alt="" />
          <span>Skins</span>
        </Link>
        <a href="https://github.com/peiris/winamp" target="_blank" rel="noopener">
          <img src="/assets/github.svg" width="18" height="18" alt="" />
          <span>GitHub</span>
          {stars && (
            <span className="stars">
              <svg viewBox="0 0 16 16" aria-hidden="true">
                <path d="m8 1.2 2.1 4.3 4.7.7-3.4 3.3.8 4.7L8 12l-4.2 2.2.8-4.7L1.2 6.2l4.7-.7Z" />
              </svg>
              {stars}
              <span className="sr-only"> stars</span>
            </span>
          )}
        </a>
        <a href="/winamp-1.0.dmg" download>
          <img className="apple" src="/assets/apple.svg" width="15" height="18" alt="" />
          <span>Download</span>
        </a>
      </nav>
    </header>
  )
}
