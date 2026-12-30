import type { Metadata } from 'next'
import { Footer } from '../footer'
import { Header } from '../header'
import { JsonLd } from '../json-ld'
import { cover, name, url } from '../site'
import { madeWithAI, skinCount, skins } from '../skins'
import { Gallery } from './gallery'

const title = 'Winamp Skins to Try and Download'
const description = `Try ${skinCount} skins in your browser, and download ${madeWithAI} of them for Winamp for Mac.`

export const metadata: Metadata = {
  title,
  description,
  alternates: { canonical: '/skins' },
  openGraph: { url: '/skins', type: 'website', siteName: name, title, description, images: [cover] },
}

const page = `${url}/skins`
const graph = [
  {
    '@type': 'CollectionPage',
    '@id': page,
    url: page,
    name: title,
    description,
    inLanguage: 'en',
    isPartOf: { '@id': `${url}/#website` },
    about: { '@id': `${url}/#app` },
    mainEntity: {
      '@type': 'ItemList',
      numberOfItems: skins.length,
      itemListElement: skins.map((skin, index) => ({
        '@type': 'ListItem',
        position: index + 1,
        item: { '@type': 'CreativeWork', name: `${skin.name} skin`, image: skin.picture },
      })),
    },
  },
  {
    '@type': 'BreadcrumbList',
    itemListElement: [
      { '@type': 'ListItem', position: 1, name, item: `${url}/` },
      { '@type': 'ListItem', position: 2, name: 'Skins', item: page },
    ],
  },
]

export default function Skins() {
  return (
    <>
      <JsonLd graph={graph} />
      <Header />

      <main className="pb-16 sm:pb-24">
        <div className="container flex flex-col gap-6 pt-16 pb-15 text-center">
          <h1 className="text-display font-semibold">Winamp Skins</h1>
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
