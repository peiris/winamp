import type { Metadata } from 'next'
import { Footer } from '../footer'
import { Header } from '../header'
import { madeWithAI, skinCount } from '../skins'
import { Gallery } from './gallery'

const title = 'Skins for Winamp for Mac'
const description = `Try ${skinCount} skins in your browser, and download ${madeWithAI} of them for Winamp for Mac.`

export const metadata: Metadata = {
  title,
  description,
  alternates: { canonical: '/skins' },
  openGraph: { url: '/skins', type: 'website', title, description, images: ['/assets/winamp.png'] },
}

export default function Skins() {
  return (
    <>
      <Header />

      <main className="gallery">
        <div className="intro">
          <h1>Skins</h1>
          <p className="lead">
            Click a skin to try it here. Download one and drop it on Winamp to install it.
          </p>
        </div>
        <Gallery />
      </main>

      <Footer />
    </>
  )
}
