import type { Metadata } from 'next'
import Link from 'next/link'
import { Footer } from '@/components/layout/footer'
import { Header } from '@/components/layout/header'

export const metadata: Metadata = { title: 'Page not found' }

export default function NotFound() {
  return (
    <>
      <Header />

      <main className="container flex min-h-[70vh] flex-col items-center justify-center gap-6 py-20 text-center">
        <h1 className="text-title font-semibold text-balance">This page doesn’t exist.</h1>
        <p className="flex flex-wrap justify-center gap-3">
          <Link className="rounded-full bg-ink px-4 py-2 text-sm text-white hover:bg-ink-soft" href="/">Go to the player</Link>
          <Link className="rounded-full bg-control px-4 py-2 text-sm hover:bg-control-hover" href="/skins">See all skins</Link>
        </p>
      </main>

      <Footer />
    </>
  )
}
