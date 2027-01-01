import { execFileSync } from 'node:child_process'
import type { NextConfig } from 'next'

const image = '/winamp.dmg'
const assets = 'https://assets.winampformac.com'
const visual0Port = process.env.VISUAL0_PORT ?? 4577
const visual0 = `http://localhost:${visual0Port} http://127.0.0.1:${visual0Port}`

const site = (
  process.env.NODE_ENV === 'development'
    ? [
        "default-src 'self'",
        "base-uri 'none'",
        "frame-ancestors 'self'",
        "object-src 'none'",
        `style-src 'self' 'unsafe-inline' ${visual0} https://fonts.googleapis.com`,
        `script-src 'self' 'unsafe-inline' 'unsafe-eval' blob: ${visual0}`,
        `connect-src 'self' blob: data: ${visual0} ${visual0.replaceAll('http:', 'ws:')}`,
        `img-src 'self' blob: data: ${visual0}`,
        `font-src 'self' data: ${visual0} https://fonts.gstatic.com`,
        "worker-src 'self' blob:",
      ]
    : [
        "default-src 'self'",
        "base-uri 'none'",
        "frame-ancestors 'none'",
        "object-src 'none'",
        "style-src 'self' 'unsafe-inline'",
        "script-src 'self' 'unsafe-inline'",
        `img-src 'self' ${assets}`,
      ]
).join('; ')

const player = [
  "default-src 'self'",
  "base-uri 'none'",
  "object-src 'none'",
  "frame-ancestors 'self'",
  "script-src 'self' 'wasm-unsafe-eval'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' blob: data: https:",
  "media-src 'self' blob: https:",
  "connect-src 'self' blob: data: https:",
  "font-src 'self' blob: data:",
  "worker-src 'self' blob:",
  'frame-src https://www.youtube.com',
].join('; ')

const lastChange = execFileSync('git', ['log', '-1', '--format=%cI', '--', '.', '../../packages/skins', '../../packages/remastered-skins'], {
  cwd: import.meta.dirname, encoding: 'utf8',
}).trim()

const config: NextConfig = {
  cacheComponents: true,
  partialPrefetching: true,
  typedRoutes: true,
  env: { LAST_CHANGE: lastChange },
  poweredByHeader: false,
  turbopack: { rules: { '*.css': { loaders: ['@tailwindcss/turbopack'] } } },
  redirects: async () => {
    if (process.env.NODE_ENV === 'development') return []
    const old = ['/WinAmp-mac-1.0.zip', '/winamp-mac-1.0.zip', '/winamp-mac-1.0.dmg', '/winamp-1.0.dmg', image]
    return [
      ...old.map(source => ({ source, destination: assets + image, permanent: false })),
      ...['/assets/:path+', '/skins/:path+', '/appcast.xml'].map(source => ({
        source,
        destination: assets + source,
        permanent: false,
      })),
    ]
  },
  headers: async () => [
    {
      source: '/(.*)',
      headers: [
        { key: 'X-Content-Type-Options', value: 'nosniff' },
        { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
        { key: 'Content-Security-Policy', value: site },
      ],
    },
    {
      source: '/player/:path*',
      headers: [
        { key: 'Content-Security-Policy', value: player },
        { key: 'X-Robots-Tag', value: 'noindex' },
      ],
    },
    {
      source: '/player/api/:path*',
      headers: [{ key: 'Content-Security-Policy', value: "default-src 'none'; sandbox" }],
    },
    {
      source: '/player/assets/:path*',
      headers: [{ key: 'Cache-Control', value: 'public, max-age=31536000, immutable' }],
    },
  ],
}

export default config
