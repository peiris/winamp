import type { MetadataRoute } from 'next'
import { cover, url } from './site'
import { skins } from './skins'

export default function sitemap(): MetadataRoute.Sitemap {
  const lastModified = process.env.LAST_CHANGE
  return [
    { url, lastModified, images: [cover.url] },
    { url: `${url}/skins`, lastModified, images: skins.map(({ picture }) => picture) },
  ]
}
