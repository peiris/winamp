import { asset } from '@/lib/assets'
import { official } from '@/lib/official'

export function Bolt() {
  return (
    <div className="relative isolate flex flex-col gap-15 overflow-hidden rounded-md bg-ink p-6 text-white sm:rounded-lg sm:p-15">
      <img
        className="absolute -top-24 -right-30 -z-1 w-100 max-w-none max-md:opacity-35 sm:-top-40 sm:-right-28 sm:w-170"
        src={asset('/assets/bolt.svg')}
        width="1254"
        height="1254"
        alt=""
        loading="lazy"
      />
      <div className="flex max-w-130 flex-col gap-6">
        <h2 className="text-[clamp(36px,5.4vw,68px)] leading-[1.05] font-semibold tracking-[-.035em]" id="tribute-title">
          A tribute to the original Winamp.
        </h2>
        <p className="max-w-110 text-pretty text-white/70 [&_a]:text-white [&_a]:hover:underline">
          Winamp for Mac is an independent player, built from scratch. It’s inspired by the original that{' '}
          <a href="https://www.1014.org/" target="_blank" rel="noopener">Justin Frankel</a> and Dmitry Boldyrev created at{' '}
          <a href="https://en.wikipedia.org/wiki/Nullsoft" target="_blank" rel="noopener">Nullsoft</a> in 1997.
        </p>
      </div>
      <ul className="grid grid-cols-1 gap-4 sm:grid-cols-3">
        {official.map(({ href, name, about }) => (
          <li key={href}>
            <a
              className="flex h-full flex-col gap-1 rounded-sm bg-black/45 p-4 backdrop-blur-xl hover:bg-black/60"
              href={href}
              target="_blank"
              rel="noopener"
            >
              <strong className="flex justify-between font-semibold">
                {name}
                <span aria-hidden="true">↗</span>
              </strong>
              <span className="text-sm text-white/70">{about}</span>
            </a>
          </li>
        ))}
      </ul>
    </div>
  )
}
