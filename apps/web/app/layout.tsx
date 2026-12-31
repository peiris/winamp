import { Analytics } from '@vercel/analytics/next'
import type { Metadata, Viewport } from 'next'
import { Geist, Geist_Mono } from 'next/font/google'
import type { ReactNode } from 'react'
import { Visual0 } from 'visual0/host'
import { asset } from '@/lib/assets'
import { author, description, name, url } from '@/lib/site'
import './globals.css'

const geistSans = Geist({ subsets: ['latin'], variable: '--font-geist-sans' })
const geistMono = Geist_Mono({ subsets: ['latin'], variable: '--font-geist-mono' })

export const metadata: Metadata = {
  metadataBase: new URL(url),
  title: { default: name, template: `%s | ${name}` },
  description,
  applicationName: name,
  authors: [author],
  creator: author.name,
  robots: { 'max-image-preview': 'large' },
  twitter: { card: 'summary_large_image', creator: '@khpeiris' },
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
        <Analytics />
      </body>
    </html>
  )
}
