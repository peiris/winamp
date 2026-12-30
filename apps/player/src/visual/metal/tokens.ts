export class MetalError extends Error {
  readonly line: number
  constructor(message: string, line = 0) {
    super(message)
    this.line = line
  }
}

export interface Token {
  kind: 'name' | 'number' | 'mark' | 'end'
  text: string
  line: number
  first: boolean
}

interface Macro {
  inputs: string[] | null
  body: Token[]
}

const pattern =
  /([A-Za-z_][A-Za-z0-9_]*)|(0[xX][0-9a-fA-F']+[uUlL]*|0[bB][01']+[uUlL]*|(?:\d[\d']*\.?[\d']*|\.\d[\d']*)(?:[eE][+-]?\d+)?[a-zA-Z]*)|(<<=|>>=|\.\.\.|->|\+\+|--|<<|>>|<=|>=|==|!=|&&|\|\||\+=|-=|\*=|\/=|%=|&=|\|=|\^=|::|##|[-+*/%<>=!&|^~?:;,.()[\]{}#])/y

function read(source: string) {
  const tokens: Token[] = []
  let at = 0
  let line = 1
  let first = true
  while (at < source.length) {
    const character = source[at]
    if (character === '\n') {
      line++
      at++
      first = true
    } else if (/\s/.test(character)) {
      at++
    } else if (source.startsWith('//', at)) {
      while (at < source.length && source[at] !== '\n') {
        if (source[at] === '\\' && source[at + 1] === '\n') {
          line++
          at++
        }
        at++
      }
    } else if (source.startsWith('/*', at)) {
      const end = source.indexOf('*/', at + 2)
      if (end < 0) throw new MetalError('unterminated /* comment', line)
      line += source.slice(at, end).split('\n').length - 1
      at = end + 2
    } else if (character === '\\' && /^\\[ \t]*\n/.test(source.slice(at, at + 80))) {
      at = source.indexOf('\n', at) + 1
      line++
    } else {
      pattern.lastIndex = at
      const match = pattern.exec(source)
      if (!match) throw new MetalError(`unexpected character '${String.fromCodePoint(source.codePointAt(at)!)}'`, line)
      const kind = match[1] ? 'name' : match[2] ? 'number' : 'mark'
      tokens.push({ kind, text: match[0], line, first })
      at += match[0].length
      first = false
    }
  }
  return tokens
}

export function numberValue(text: string) {
  const plain = text.replaceAll("'", '')
  if (/^0[xb]/i.test(plain)) return Number(plain.replace(/[uUlL]+$/, ''))
  const digits = plain.replace(/[a-zA-Z]+$/, '')
  if (/^0[0-7]+$/.test(digits)) return parseInt(digits, 8)
  return Number(digits)
}

const ranks = [['||'], ['&&'], ['|'], ['^'], ['&'], ['==', '!='], ['<', '>', '<=', '>='], ['<<', '>>'], ['+', '-'], ['*', '/', '%']]

function calculate(tokens: Token[], line: number) {
  let at = 0
  const wrong = () => new MetalError('invalid expression in #if', line)
  const single = (): number => {
    const token = tokens[at++]
    if (!token) throw wrong()
    if (token.text === '!') return single() ? 0 : 1
    if (token.text === '-') return -single()
    if (token.text === '+') return single()
    if (token.text === '~') return ~single()
    if (token.text === '(') {
      const value = whole()
      if (tokens[at++]?.text !== ')') throw wrong()
      return value
    }
    if (token.kind === 'number') return numberValue(token.text)
    if (token.kind === 'name') return token.text === 'true' ? 1 : 0
    throw wrong()
  }
  const level = (rank: number): number => {
    if (rank === ranks.length) return single()
    let a = level(rank + 1)
    while (tokens[at] && ranks[rank].includes(tokens[at].text)) {
      const mark = tokens[at++].text
      const b = level(rank + 1)
      const results: Record<string, number> = {
        '||': Number(!!a || !!b), '&&': Number(!!a && !!b), '|': a | b, '^': a ^ b, '&': a & b, '==': Number(a === b),
        '!=': Number(a !== b), '<': Number(a < b), '>': Number(a > b), '<=': Number(a <= b), '>=': Number(a >= b),
        '<<': a << b, '>>': a >> b, '+': a + b, '-': a - b, '*': a * b, '/': b ? Math.trunc(a / b) : 0, '%': b ? a % b : 0,
      }
      a = results[mark]
    }
    return a
  }
  const whole = (): number => {
    const test = level(0)
    if (tokens[at]?.text !== '?') return test
    at++
    const a = whole()
    if (tokens[at++]?.text !== ':') throw wrong()
    const b = whole()
    return test ? a : b
  }
  const value = whole()
  if (at < tokens.length) throw wrong()
  return value
}

export function tokenize(source: string): Token[] {
  const tokens = read(source.replace(/\r\n?/g, '\n'))
  const plain = (text: string): Macro => ({ inputs: null, body: read(text) })
  const macros = new Map([
    ['__METAL_VERSION__', plain('320')], ['__METAL_MACOS__', plain('1')], ['__METAL__', plain('1')],
  ])
  const output: Token[] = []
  let size = 0

  function expand(list: Token[], hidden: string[]): Token[] {
    const result: Token[] = []
    for (let i = 0; i < list.length; i++) {
      const token = list[i]
      const macro = token.kind === 'name' && !hidden.includes(token.text) ? macros.get(token.text) : undefined
      if (!macro || (macro.inputs && list[i + 1]?.text !== '(')) {
        result.push(token)
        continue
      }
      let body = macro.body
      if (macro.inputs) {
        const values: Token[][] = [[]]
        let depth = 0
        for (i++; ; i++) {
          const next = list[i]
          if (!next) throw new MetalError(`unterminated function-like macro invocation '${token.text}'`, token.line)
          if ('([{'.includes(next.text) && depth++ === 0) continue
          if (')]}'.includes(next.text) && --depth === 0) break
          if (next.text === ',' && depth === 1) values.push([])
          else values.at(-1)!.push(next)
        }
        const { inputs } = macro
        const last = inputs.at(-1)
        if (last === '__VA_ARGS__') {
          const rest = values.splice(inputs.length - 1)
          values.push(rest.flatMap((value, n) => (n ? [{ ...token, kind: 'mark' as const, text: ',' }, ...value] : value)))
        }
        if (values.length !== inputs.length && !(inputs.length === 0 && values.length === 1 && !values[0].length)) {
          throw new MetalError(`wrong number of arguments for macro '${token.text}'`, token.line)
        }
        const joined = (n: number) => body[n - 1]?.text === '##' || body[n + 1]?.text === '##'
        body = body.flatMap((piece, n) => {
          const input = piece.kind === 'name' ? inputs.indexOf(piece.text) : -1
          if (input < 0) return [piece]
          return joined(n) ? values[input] : expand(values[input], hidden)
        })
      }
      const pasted: Token[] = []
      for (let n = 0; n < body.length; n++) {
        if (body[n].text === '##' && pasted.length && body[n + 1]) {
          pasted.push(...read(pasted.pop()!.text + body[++n].text))
        } else pasted.push(body[n])
      }
      const moved = pasted.map(piece => ({ ...piece, line: token.line, first: false }))
      size += moved.length
      if (size > 400_000) throw new MetalError(`macro '${token.text}' grows too large`, token.line)
      result.push(...expand(moved, [...hidden, token.text]))
    }
    return result
  }

  const branches: { on: boolean; done: boolean; outer: boolean; line: number }[] = []
  let isOn = true
  let run: Token[] = []
  const flush = () => {
    if (run.length) output.push(...expand(run, []))
    run = []
  }
  for (let i = 0; i < tokens.length; ) {
    let end = i + 1
    while (end < tokens.length && !tokens[end].first) end++
    const line = tokens.slice(i, end)
    i = end
    if (line[0].text !== '#') {
      if (isOn) run.push(...line)
      continue
    }
    flush()
    const [mark, word, ...rest] = line
    if (!word) continue
    const test = () => {
      const known: Token[] = []
      for (let n = 0; n < rest.length; n++) {
        if (rest[n].text !== 'defined') {
          known.push(rest[n])
          continue
        }
        const name = rest[n + 1]?.text === '(' ? rest[n + 2] : rest[n + 1]
        n += rest[n + 1]?.text === '(' ? 3 : 1
        known.push({ ...mark, kind: 'number', text: macros.has(name?.text ?? '') ? '1' : '0' })
      }
      return calculate(expand(known, []), mark.line) !== 0
    }
    const branch = branches.at(-1)
    if (['if', 'ifdef', 'ifndef'].includes(word.text)) {
      const on: boolean = isOn && (word.text === 'if' ? test() : macros.has(rest[0]?.text ?? '') === (word.text === 'ifdef'))
      branches.push({ on, done: on, outer: isOn, line: mark.line })
      isOn = on
    } else if (word.text === 'elif' || word.text === 'else') {
      if (!branch) throw new MetalError(`#${word.text} without #if`, mark.line)
      branch.on = branch.outer && !branch.done && (word.text === 'else' || test())
      branch.done ||= branch.on
      isOn = branch.on
    } else if (word.text === 'endif') {
      if (!branch) throw new MetalError('#endif without #if', mark.line)
      isOn = branches.pop()!.outer
    } else if (!isOn || word.text === 'pragma' || word.text === 'warning') {
      continue
    } else if (word.text === 'undef') {
      macros.delete(rest[0]?.text ?? '')
    } else if (word.text === 'error') {
      throw new MetalError(rest.map(token => token.text).join(' ') || '#error', mark.line)
    } else if (word.text === 'define') {
      const name = rest.shift()
      if (name?.kind !== 'name') throw new MetalError('macro name must be an identifier', mark.line)
      let inputs: string[] | null = null
      if (rest[0]?.text === '(' && touches(source, name)) {
        const close = rest.findIndex(token => token.text === ')')
        if (close < 0) throw new MetalError("expected ')' in macro parameter list", mark.line)
        inputs = rest.splice(0, close + 1).slice(1, -1).filter(token => token.text !== ',')
          .map(token => (token.text === '...' ? '__VA_ARGS__' : token.text))
      }
      macros.set(name.text, { inputs, body: rest })
    } else throw new MetalError(`invalid preprocessing directive '#${word.text}'`, mark.line)
  }
  flush()
  if (branches.length) throw new MetalError('unterminated conditional directive', branches.at(-1)!.line)
  output.push({ kind: 'end', text: '', line: tokens.at(-1)?.line ?? 1, first: true })
  return output
}

// "#define A(x)" takes an input and "#define A (x)" does not.
function touches(source: string, name: Token) {
  const text = source.replace(/\r\n?/g, '\n').split('\n')[name.line - 1] ?? ''
  return new RegExp(`\\bdefine\\s+${name.text}\\(`).test(text)
}
