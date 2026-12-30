const shifts = [7, 12, 17, 22, 5, 9, 14, 20, 4, 11, 16, 23, 6, 10, 15, 21]
const sines = Array.from({ length: 64 }, (_, i) => Math.floor(Math.abs(Math.sin(i + 1)) * 2 ** 32))

export function md5(data: Uint8Array) {
  const bytes = new Uint8Array(((data.length + 72) >> 6) << 6)
  bytes.set(data)
  bytes[data.length] = 0x80
  const view = new DataView(bytes.buffer)
  view.setUint32(bytes.length - 8, data.length << 3, true)
  view.setUint32(bytes.length - 4, Math.floor(data.length / 2 ** 29), true)
  const state = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476]
  for (let at = 0; at < bytes.length; at += 64) {
    let [a, b, c, d] = state
    for (let i = 0; i < 64; i++) {
      const round = i >> 4
      const mix = [(b & c) | (~b & d), (d & b) | (~d & c), b ^ c ^ d, c ^ (b | ~d)][round]
      const word = [i, 5 * i + 1, 3 * i + 5, 7 * i][round] & 15
      const sum = (a + mix + sines[i] + view.getUint32(at + word * 4, true)) | 0
      const shift = shifts[round * 4 + (i & 3)]
      const next = (b + ((sum << shift) | (sum >>> (32 - shift)))) | 0
      a = d
      d = c
      c = b
      b = next
    }
    for (const [i, value] of [a, b, c, d].entries()) state[i] = (state[i] + value) | 0
  }
  state.forEach((value, i) => view.setInt32(i * 4, value, true))
  return [...bytes.subarray(0, 16)].map(byte => byte.toString(16).padStart(2, '0')).join('')
}
