import { lookup } from 'node:dns'
import http, { type IncomingMessage } from 'node:http'
import https from 'node:https'
import { BlockList, isIP, type LookupFunction } from 'node:net'

export const json = (value: unknown, status = 200, seconds = 0) =>
  Response.json(value, {
    status,
    headers: { 'Cache-Control': seconds ? `public, s-maxage=${seconds}` : 'no-store' },
  })

export async function answer(work: () => Promise<Response>) {
  try {
    return await work()
  } catch (error) {
    return json({ error: error instanceof Failure ? error.message : 'The service is unavailable. Try again later.' }, 502)
  }
}
export class Failure extends Error {}

const reserved = new BlockList()
for (const [address, bits] of [
  ['0.0.0.0', 8], ['10.0.0.0', 8], ['100.64.0.0', 10], ['127.0.0.0', 8], ['169.254.0.0', 16], ['172.16.0.0', 12],
  ['192.0.0.0', 24], ['192.0.2.0', 24], ['192.88.99.0', 24], ['192.168.0.0', 16], ['198.18.0.0', 15],
  ['198.51.100.0', 24], ['203.0.113.0', 24], ['224.0.0.0', 3],
] as const) {
  reserved.addSubnet(address, bits, 'ipv4')
}
const global = new BlockList()
global.addSubnet('2000::', 3, 'ipv6')
for (const [address, bits] of [['2001::', 23], ['2001:db8::', 32], ['2002::', 16], ['3fff::', 20]] as const) {
  reserved.addSubnet(address, bits, 'ipv6')
}
const isPublic = (address: string) =>
  isIP(address) === 4
    ? !reserved.check(address, 'ipv4')
    : isIP(address) === 6 && global.check(address, 'ipv6') && !reserved.check(address, 'ipv6')

// The address is checked at the moment of connecting, so a name cannot change to a private one after the check.
const publicLookup: LookupFunction = (name, options, done) => {
  lookup(name, { ...options, all: true }, (error, found) => {
    if (error) return done(error, '')
    const safe = found.filter(item => isPublic(item.address))
    if (!safe.length) return done(new Error('Private address'), '')
    if (options.all) done(null, safe)
    else done(null, safe[0].address, safe[0].family)
  })
}

interface Options {
  secure?: boolean
  headers?: Record<string, string>
  signal?: AbortSignal
}
export async function open(address: string, options: Options = {}): Promise<IncomingMessage> {
  let url = new URL(address)
  for (let hop = 0; hop < 6; hop++) {
    const secure = url.protocol === 'https:'
    if (!secure && (options.secure || url.protocol !== 'http:')) throw new Failure('This address is not supported.')
    const host = url.hostname.replace(/^\[|\]$/g, '')
    if (isIP(host) && !isPublic(host)) throw new Failure('This address is not supported.')
    const reply = await new Promise<IncomingMessage>((resolve, reject) => {
      const request = (secure ? https : http).get(
        url,
        {
          lookup: publicLookup, signal: options.signal, agent: false, insecureHTTPParser: !secure,
          headers: { 'User-Agent': 'Winamp/1.0', ...options.headers },
        },
        resolve,
      )
      request.setTimeout(15_000, () => request.destroy(new Error('Timed out')))
      request.on('error', reject)
    })
    const status = reply.statusCode ?? 0
    if (status < 300 || status >= 400 || !reply.headers.location) return reply
    reply.destroy()
    url = new URL(reply.headers.location, url)
  }
  throw new Failure('This address redirects too many times.')
}

export async function read(reply: IncomingMessage, limit: number) {
  const parts: Buffer[] = []
  let size = 0
  for await (const part of reply) {
    size += part.length
    if (size > limit) {
      reply.destroy()
      throw new Failure('The reply is too large.')
    }
    parts.push(part)
  }
  return Buffer.concat(parts)
}
