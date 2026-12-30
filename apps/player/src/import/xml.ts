export interface Node {
  name: string
  values: Map<string, string>
  children: Node[]
}
interface Tag {
  end: number
  isEnd: boolean
  name: string
  values: Map<string, string>
  isWhole: boolean
}

const utf8 = new TextDecoder()
const isLetter = (byte: number) => (byte >= 65 && byte <= 90) || (byte >= 97 && byte <= 122)
const isName = (byte: number) =>
  isLetter(byte) || (byte >= 48 && byte <= 58) || byte === 95 || byte === 45 || byte === 46 || byte >= 128

// Winamp accepts XML that is not well formed, so read it one tag at a time.
export function readTag(text: Uint8Array, start: number): Tag | null {
  const string = (from: number, to: number) => utf8.decode(text.subarray(from, to))
  let at = start + 1
  const isEnd = text[at] === 47
  if (isEnd) at++
  if (at >= text.length || !isLetter(text[at])) return null
  const first = at
  while (at < text.length && isName(text[at])) at++
  const name = string(first, at).toLowerCase()
  const values = new Map<string, string>()
  let word: string | null = null
  let assigns = false
  const limit = Math.min(text.length, start + 16_384)
  while (at < limit) {
    const byte = text[at]
    if (byte === 62) return { end: at + 1, isEnd, name, values, isWhole: text[at - 1] === 47 }
    if (byte === 34 || byte === 39) {
      const end = text.indexOf(byte, at + 1)
      if (end < 0 || end >= limit) return null
      if (assigns && word !== null) values.set(word.toLowerCase(), string(at + 1, end))
      word = null
      assigns = false
      at = end + 1
    } else if (isName(byte)) {
      const begin = at
      while (at < limit && isName(text[at])) at++
      word = string(begin, at)
      assigns = false
    } else {
      if (byte === 61 && word !== null && !assigns) {
        assigns = true
      } else if (![32, 9, 10, 13].includes(byte)) {
        word = null
        assigns = false
      }
      at++
    }
  }
  return null
}

export function readable(data: Uint8Array) {
  const ends = (at: number, mark: number[]) => mark.every((byte, i) => data[at + i] === byte)
  const find = (from: number, mark: number[]) => {
    for (let at = data.indexOf(mark[0], from); at >= 0; at = data.indexOf(mark[0], at + 1)) {
      if (ends(at, mark)) return at
    }
    return -1
  }
  const result = new Uint8Array(data.length)
  let [at, length] = [0, 0]
  for (;;) {
    const start = find(at, [60, 33, 45, 45])
    const part = data.subarray(at, start < 0 ? data.length : start)
    result.set(part, length)
    length += part.length
    if (start < 0) break
    const end = find(start + 4, [45, 45, 62])
    if (end < 0) break
    at = end + 3
  }
  const text = result.subarray(0, length)
  try {
    new TextDecoder('utf-8', { fatal: true }).decode(text)
    return text
  } catch {
    return new TextEncoder().encode(new TextDecoder('latin1').decode(text))
  }
}
