import type { Metadata, Viewport } from 'next'
import { Geist, Geist_Mono } from 'next/font/google'
import type { ReactNode } from 'react'
import './globals.css'
import { Visual0 } from 'visual0/host'
import { asset } from './assets'

const geistSans = Geist({ subsets: ['latin'], variable: '--font-geist-sans' })
const geistMono = Geist_Mono({ subsets: ['latin'], variable: '--font-geist-mono' })

export const metadata: Metadata = {
  metadataBase: new URL('https://winampformac.com'),
  title: 'Winamp for Mac',
  description:
    'A free, independent music player for Mac with the Winamp Modern skin. Play local files, YouTube and internet radio with a 10-band EQ and 38 themes.',
  alternates: { canonical: '/' },
  openGraph: {
    url: '/',
    type: 'website',
    title: 'Winamp for Mac',
    description: 'The classic player, rebuilt for Mac. Play your music, YouTube and internet radio for free.',
    images: [
      {
        url: asset('/assets/winamp.png'),
        width: 1200,
        height: 630,
        alt: 'Winamp for Mac player with the equalizer, playlist and media library',
      },
    ],
  },
  twitter: { card: 'summary_large_image' },
  icons: {
    icon: { url: asset('/assets/bolt.svg'), type: 'image/svg+xml' },
    apple: asset('/assets/icon.png'),
  },
}

export const viewport: Viewport = { themeColor: '#fafafc' }

export default function Layout({ children }: { children: ReactNode }) {
  return (
    <html
      lang="en"
      className={`${geistSans.variable} ${geistMono.variable} bg-canvas text-ink antialiased has-[dialog[open]]:overflow-hidden **:focus-visible:outline-3 **:focus-visible:outline-offset-3 **:focus-visible:outline-accent`}
    >
      {process.env.NODE_ENV === 'production' && (
        <head>
          <link rel="preconnect" href={asset('')} />
          <link rel="preconnect" href={asset('')} crossOrigin="anonymous" />
        </head>
      )}
      <body className="relative text-base">
        {process.env.NODE_ENV === 'development' && <Visual0 />}
        {children}
      </body>
    </html>
  )
}
