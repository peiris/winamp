import { cacheLife } from 'next/cache'
import Link from 'next/link'
import { DownloadLink } from '@/components/download-link'
import { asset } from '@/lib/assets'
import { source } from '@/lib/site'

async function countStars() {
  'use cache'
  cacheLife({ revalidate: 3600 })
  try {
    const reply = await fetch('https://api.github.com/repos/peiris/winamp')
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
    <header className="sticky top-0 z-3 bg-canvas/82 py-4 backdrop-blur-[20px] backdrop-saturate-180">
      <div className="container flex items-center justify-between">
        <Link className="flex items-center gap-2 font-semibold" href="/">
          <img src={asset('/assets/icon.webp')} alt="" width="44" height="44" />
          Winamp for Mac
        </Link>
        <nav className="flex items-center gap-4 sm:gap-6">
          <a
            className="flex min-h-11 items-center gap-3 text-sm hover:text-link"
            href={source}
            target="_blank"
            rel="noopener"
          >
            <span className="flex items-center gap-2">
              <img src={asset('/assets/github.svg')} width="18" height="18" alt="" />
              <span className="sr-only sm:not-sr-only">GitHub</span>
            </span>
            {stars && (
              <span className="relative flex items-center gap-1 text-muted tabular-nums">
                <svg className="size-3.5 fill-current" viewBox="0 0 16 16" aria-hidden="true">
                  <path d="m8 1.2 2.1 4.3 4.7.7-3.4 3.3.8 4.7L8 12l-4.2 2.2.8-4.7L1.2 6.2l4.7-.7Z" />
                </svg>
                {stars}
                <span className="sr-only"> stars</span>
              </span>
            )}
          </a>
          <DownloadLink className="flex min-h-9 items-center gap-2 rounded-full bg-ink px-4 text-sm text-white hover:bg-ink-soft">
            <img className="-mt-[3px]" src={asset('/assets/apple.svg')} width="15" height="18" alt="" />
            <span className="sr-only sm:not-sr-only">Download</span>
          </DownloadLink>
        </nav>
      </div>
    </header>
  )
}
