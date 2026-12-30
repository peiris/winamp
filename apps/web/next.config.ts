import type { NextConfig } from 'next'

const image = '/winamp-1.0.dmg'
const scripts = process.env.NODE_ENV === 'development' ? "'unsafe-inline' 'unsafe-eval'" : "'unsafe-inline'"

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

const config: NextConfig = {
  poweredByHeader: false,
  redirects: async () =>
    ['/WinAmp-mac-1.0.zip', '/winamp-mac-1.0.zip', '/winamp-mac-1.0.dmg'].map(source => ({
      source,
      destination: image,
      permanent: true,
    })),
  headers: async () => [
    {
      source: '/(.*)',
      headers: [
        { key: 'X-Content-Type-Options', value: 'nosniff' },
        { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
        {
          key: 'Content-Security-Policy',
          value: `default-src 'self'; base-uri 'none'; frame-ancestors 'none'; object-src 'none'; style-src 'self' 'unsafe-inline'; script-src 'self' ${scripts}`,
        },
      ],
    },
    { source: '/player/:path*', headers: [{ key: 'Content-Security-Policy', value: player }] },
    {
      source: image,
      headers: [{ key: 'Content-Disposition', value: 'attachment; filename="winamp-1.0.dmg"' }],
    },
  ],
}

export default config
