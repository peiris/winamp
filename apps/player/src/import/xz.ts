// Unpacks an xz file that holds one block of LZMA2, which is what Apple's LZMA compression writes.
export function unxz(input: Uint8Array, size: number) {
  const broken = () => new Error('The data is damaged')
  if (input[0] !== 0xfd || input[1] !== 0x37) throw broken()
  const output = new Uint8Array(size)
  let at = 12 + (input[12] + 1) * 4
  let filled = 0

  let range = 0
  let code = 0
  const bit = (table: Uint16Array, i: number) => {
    const chance = table[i]
    const bound = (range >>> 11) * chance
    let result = 0
    if (code < bound) {
      range = bound
      table[i] = chance + ((2048 - chance) >> 5)
    } else {
      range -= bound
      code -= bound
      table[i] = chance - (chance >> 5)
      result = 1
    }
    if (range < 0x1000000) {
      range = (range << 8) >>> 0
      code = ((code << 8) | input[at++]) >>> 0
    }
    return result
  }
  const direct = (count: number) => {
    let result = 0
    for (; count > 0; count--) {
      range >>>= 1
      const isSet = code >= range
      if (isSet) code -= range
      result = (result << 1) | (isSet ? 1 : 0)
      if (range < 0x1000000) {
        range = (range << 8) >>> 0
        code = ((code << 8) | input[at++]) >>> 0
      }
    }
    return result
  }
  const tree = (table: Uint16Array, start: number, bits: number) => {
    let node = 1
    for (let i = 0; i < bits; i++) node = (node << 1) | bit(table, start + node)
    return node - (1 << bits)
  }
  const reversed = (table: Uint16Array, start: number, bits: number) => {
    let node = 1
    let result = 0
    for (let i = 0; i < bits; i++) {
      const next = bit(table, start + node)
      node = (node << 1) | next
      result |= next << i
    }
    return result
  }

  const fresh = (count: number) => new Uint16Array(count).fill(1024)
  const lengths = () => ({ choice: fresh(2), low: fresh(128), middle: fresh(128), high: fresh(256) })
  const model = () => ({
    match: fresh(192), repeat: fresh(12), repeat0: fresh(12), repeat1: fresh(12), repeat2: fresh(12),
    long: fresh(192), slots: fresh(256), special: fresh(128), align: fresh(16), literal: fresh(0x300 << (lc + lp)),
    first: lengths(), again: lengths(),
  })
  let [lc, lp, pb] = [3, 0, 2]
  let odds = model()
  let state = 0
  let past = [0, 0, 0, 0]
  const readLength = (table: ReturnType<typeof lengths>, place: number) => {
    if (!bit(table.choice, 0)) return 2 + tree(table.low, place << 3, 3)
    if (!bit(table.choice, 1)) return 10 + tree(table.middle, place << 3, 3)
    return 18 + tree(table.high, 0, 8)
  }

  const run = (end: number) => {
    while (filled < end) {
      const place = filled & ((1 << pb) - 1)
      if (!bit(odds.match, (state << 4) + place)) {
        const before = filled > 0 ? output[filled - 1] : 0
        const start = 0x300 * (((filled & ((1 << lp) - 1)) << lc) + (before >> (8 - lc)))
        let node = 1
        if (state >= 7) {
          let guide = output[filled - past[0] - 1]
          while (node < 0x100) {
            const hint = (guide >> 7) & 1
            guide <<= 1
            const next = bit(odds.literal, start + ((1 + hint) << 8) + node)
            node = (node << 1) | next
            if (next !== hint) break
          }
        }
        while (node < 0x100) node = (node << 1) | bit(odds.literal, start + node)
        output[filled++] = node
        state = state < 4 ? 0 : state < 10 ? state - 3 : state - 6
        continue
      }
      let length: number
      if (!bit(odds.repeat, state)) {
        length = readLength(odds.first, place)
        state = state < 7 ? 7 : 10
        const slot = tree(odds.slots, Math.min(3, length - 2) << 6, 6)
        let distance = slot
        if (slot >= 4) {
          const bits = (slot >> 1) - 1
          distance = (2 | (slot & 1)) << bits
          if (slot < 14) distance += reversed(odds.special, distance - slot, bits)
          else distance = distance + (direct(bits - 4) << 4) + reversed(odds.align, 0, 4)
        }
        past = [distance, past[0], past[1], past[2]]
      } else {
        if (!bit(odds.repeat0, state)) {
          if (!bit(odds.long, (state << 4) + place)) {
            if (past[0] >= filled) throw broken()
            output[filled] = output[filled - past[0] - 1]
            filled++
            state = state < 7 ? 9 : 11
            continue
          }
        } else if (!bit(odds.repeat1, state)) {
          past = [past[1], past[0], past[2], past[3]]
        } else if (!bit(odds.repeat2, state)) {
          past = [past[2], past[0], past[1], past[3]]
        } else {
          past = [past[3], past[0], past[1], past[2]]
        }
        length = readLength(odds.again, place)
        state = state < 7 ? 8 : 11
      }
      if (past[0] >= filled || filled + length > end) throw broken()
      for (let i = 0; i < length; i++, filled++) output[filled] = output[filled - past[0] - 1]
    }
  }

  for (;;) {
    if (at >= input.length) throw broken()
    const control = input[at++]
    if (control === 0) break
    if (control < 0x80) {
      const count = ((input[at] << 8) | input[at + 1]) + 1
      at += 2
      if (control > 2 || filled + count > size || at + count > input.length) throw broken()
      output.set(input.subarray(at, at + count), filled)
      filled += count
      at += count
      continue
    }
    const count = (((control & 31) << 16) | (input[at] << 8) | input[at + 1]) + 1
    const packed = ((input[at + 2] << 8) | input[at + 3]) + 1
    at += 4
    if (filled + count > size || at + packed > input.length) throw broken()
    if (control >= 0xc0) {
      const facts = input[at++]
      pb = Math.floor(facts / 45)
      lp = Math.floor((facts % 45) / 9)
      lc = facts % 9
    }
    if (control >= 0xa0) {
      odds = model()
      state = 0
      past = [0, 0, 0, 0]
    }
    const end = at + packed
    range = 0xffffffff
    code = ((input[at + 1] << 24) | (input[at + 2] << 16) | (input[at + 3] << 8) | input[at + 4]) >>> 0
    at += 5
    run(filled + count)
    at = end
  }
  if (filled !== size) throw broken()
  return output
}
