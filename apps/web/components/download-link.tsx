'use client'

import { track } from '@vercel/analytics'
import type { ReactNode } from 'react'
import { download } from '@/lib/site'

export function DownloadLink({ className, children }: { className: string; children: ReactNode }) {
  return (
    <a className={className} href={download} download onClick={() => track('Download')}>
      {children}
    </a>
  )
}
