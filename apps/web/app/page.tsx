import type { Metadata } from 'next'
import { Drawings } from '@/components/features/drawings'
import { Bolt } from '@/components/home/bolt'
import { Hero } from '@/components/home/hero'
import { Questions } from '@/components/home/questions'
import { Skins } from '@/components/home/skins'
import { JsonLd } from '@/components/json-ld'
import { Footer } from '@/components/layout/footer'
import { Header } from '@/components/layout/header'
import { Player } from '@/components/player/player'
import { cover, name } from '@/lib/site'
import { homeGraph } from '@/lib/structured-data'

export const metadata: Metadata = {
  title: { absolute: `${name} - The classic player, rebuilt for Mac.` },
  alternates: { canonical: '/', types: { 'text/plain': '/llms.txt' } },
  openGraph: {
    url: '/',
    type: 'website',
    siteName: name,
    title: name,
    description: 'The classic player, rebuilt for Mac. Play your music, YouTube and internet radio for free.',
    images: [cover],
  },
}

export default function Page() {
  return (
    <>
      <JsonLd graph={homeGraph} />
      <Header />

      <main>
        <Hero />

        <div className="flex flex-col items-center gap-6 sm:gap-8">
          <div className="container relative aspect-2/3 rounded-md bg-panel sm:aspect-16/10 sm:rounded-lg">
            <div className="absolute inset-4 sm:inset-8" data-player-home />
          </div>
          <Player />
        </div>

        <div className="flex flex-col gap-20 py-20">
          <Skins />

          <section className="container flex flex-col gap-x-10 gap-y-15" aria-labelledby="features-title">
            <Drawings />
          </section>

          <Questions />

          <section className="container" aria-labelledby="tribute-title">
            <Bolt />
          </section>
        </div>
      </main>

      <Footer />
    </>
  )
}
