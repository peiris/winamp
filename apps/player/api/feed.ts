import { answer, Failure, open, read } from './_net'

const root = /^(?:\xef\xbb\xbf)?\s*(?:<\?[^>]*>\s*|<!--[\s\S]*?-->\s*|<!DOCTYPE[^>[]*>\s*)*<rss[\s>]/i

export const GET = (request: Request) =>
  answer(async () => {
    const address = new URL(request.url).searchParams.get('url') ?? ''
    if (!URL.canParse(address)) throw new Failure('This address is not a podcast feed.')
    const reply = await open(address.replace(/^http:/, 'https:'), {
      secure: true, headers: { Accept: 'application/rss+xml, application/xml, text/xml' }, signal: request.signal,
    })
    if (reply.statusCode !== 200) throw new Failure('This address is not a podcast feed.')
    const page = await read(reply, 20_000_000)
    if (!root.test(page.subarray(0, 4000).toString('latin1'))) {
      throw new Failure('This address is not a podcast feed.')
    }
    return new Response(new Uint8Array(page), {
      headers: {
        'Content-Type': 'text/xml', 'Content-Security-Policy': "default-src 'none'; sandbox",
        'X-Content-Type-Options': 'nosniff', 'Content-Disposition': 'attachment; filename="feed.xml"',
        'Cache-Control': 'public, s-maxage=600',
      },
    })
  })
