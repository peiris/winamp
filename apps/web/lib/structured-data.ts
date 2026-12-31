import { questions } from './questions'
import { author, cover, description, download, name, url, version } from './site'

const maker = { '@id': `${url}/#author` }
export const homeGraph = [
  { '@type': 'WebSite', '@id': `${url}/#website`, url: `${url}/`, name, description, inLanguage: 'en', publisher: maker },
  { '@type': 'Person', ...maker, name: author.name, url: author.url, sameAs: [author.url] },
  {
    '@type': 'SoftwareApplication',
    '@id': `${url}/#app`,
    name,
    description,
    disambiguatingDescription: 'An independent tribute to Winamp, not the official app from Winamp.',
    url: `${url}/`,
    applicationCategory: 'MultimediaApplication',
    operatingSystem: 'macOS 14 or later',
    processorRequirements: 'Apple silicon or Intel',
    softwareVersion: version,
    downloadUrl: download,
    image: cover.url,
    screenshot: cover.url,
    author: maker,
    isAccessibleForFree: true,
    offers: { '@type': 'Offer', price: 0, priceCurrency: 'USD' },
  },
  {
    '@type': 'FAQPage',
    '@id': `${url}/#questions`,
    mainEntity: questions.map(({ question, answer }) => ({
      '@type': 'Question',
      name: question,
      acceptedAnswer: { '@type': 'Answer', text: answer },
    })),
  },
]
