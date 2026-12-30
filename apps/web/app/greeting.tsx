'use client'

import { useSyncExternalStore } from 'react'

function greet() {
  const hour = new Date().getHours()
  if (hour >= 5 && hour < 12) return 'Good morning'
  if (hour >= 12 && hour < 17) return 'Good afternoon'
  return 'Good evening'
}
function everyMinute(update: () => void) {
  const timer = setInterval(update, 60_000)
  return () => clearInterval(timer)
}

export function Greeting() {
  return (
    <strong className="text-[28px]/9 font-medium tracking-[-.025em]">
      {useSyncExternalStore(everyMinute, greet, () => 'Hello')}
    </strong>
  )
}
