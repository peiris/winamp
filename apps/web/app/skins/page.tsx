import type { Metadata } from 'next'
import { Footer } from '../footer'
import { Header } from '../header'
import { madeWithAI, skinCount } from '../skins'
import { Gallery } from './gallery'
import { asset } from '../assets'

const title = 'Skins for Winamp for Mac'
const description = `Try ${skinCount} skins in your browser, and download ${madeWithAI} of them for Winamp for Mac.`

export const metadata: Metadata = {
  title,
  description,
  alternates: { canonical: '/skins' },
  openGraph: { url: '/skins', type: 'website', title, description, images: [asset('/assets/winamp.png')] },
}

export default function Skins() {
  return (
    <>
      <Header />

      <main className="pb-16 sm:pb-24">
        <div className="container flex flex-col gap-6 pt-16 pb-15 text-center">
          <h1 className="text-display font-semibold">Skins</h1>
          <p className="text-lead text-balance text-muted">
            Click a skin to try it here. Download one and drop it on Winamp to install it.
          </p>
        </div>
        <Gallery />
      </main>

      <Footer />
    </>
  )
}
