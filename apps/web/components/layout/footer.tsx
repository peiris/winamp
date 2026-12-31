import { asset } from '@/lib/assets'
import { author, source } from '@/lib/site'

export function Footer() {
  return (
    <footer className="bg-panel py-6 text-xs text-muted [&_a]:text-ink-soft [&_a]:hover:underline">
      <div className="container flex flex-col gap-1">
        <p>
          Made by {author.name} / <a href={author.url} target="_blank" rel="noopener">@khpeiris</a>.{' '}
          <a href={source} target="_blank" rel="noopener">Source on GitHub</a>.
        </p>
        <p>
          Winamp for Mac is an independent player, not affiliated with or endorsed by Winamp or YouTube. Winamp
          belongs to Winamp Group.
        </p>
        <p>
          Presets from <a href="https://github.com/WACUP/Winamp-Modern-Skin" target="_blank" rel="noopener">Winamp Modern++</a>. Bolt adapted from
          the <a href="https://commons.wikimedia.org/wiki/File:Winamp-logo.svg" target="_blank" rel="noopener">Winamp logo</a> by Emrrans and
          Pduive23 (<a href="https://creativecommons.org/licenses/by-sa/3.0/" target="_blank" rel="noopener">CC BY-SA 3.0</a>).{' '}
          <a href={asset('/fonts/LICENSE.txt')}>Geist typeface</a>.
        </p>
      </div>
    </footer>
  )
}
