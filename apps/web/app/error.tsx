'use client'

export default function ErrorPage({ retry }: { retry: () => void }) {
  return (
    <main className="container flex min-h-dvh flex-col items-center justify-center gap-6 py-20 text-center">
      <h1 className="text-title font-semibold text-balance">Something went wrong.</h1>
      <button
        className="cursor-pointer rounded-full bg-ink px-4 py-2 text-sm text-white hover:bg-ink-soft"
        onClick={() => retry()}
      >
        Try again
      </button>
    </main>
  )
}
