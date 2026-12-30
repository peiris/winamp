import type { Metadata } from 'next'
import { Footer } from '../footer'
import { Header } from '../header'
import { groups, madeWithAI, skins } from '../skins'

const title = 'Skins for Winamp for Mac'
const description = `Try ${skins.length} skins in your browser, and download ${madeWithAI} of them for Winamp for Mac.`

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
            Click a skin to try it in your browser. Download one and drop it on Winamp to install it.
          </p>
        </div>
        {groups.map(({ title, skins }) => (
          <section key={title} aria-label={title}>
            <h2>
              {title} <small>{skins.length}</small>
            </h2>
            <ul>
              {skins.map(({ name, picture, file }) => (
                <li key={name}>
                  <a href={`/?skin=${encodeURIComponent(name)}#player`}>
                    <img src={picture} alt="" loading="lazy" />
                    <span>{name}</span>
                  </a>
                  {file && (
                    <a className="get" href={file} download aria-label={`Download ${name}`}>
                      Download
                    </a>
                  )}
                </li>
              ))}
            </ul>
          </section>
        ))}
      </main>

      <Footer />
    </>
  )
}
