import { MetalError, tokenize, type Token } from './tokens'
import { named } from './types'

export interface TypeNode {
  name: string
  inputs: (TypeNode | Expression)[]
  isConst: boolean
  space: 'constant' | 'thread' | null
  line: number
}
export interface Declarator {
  name: string
  indirect: '' | '&' | '*'
  sizes: (Expression | null)[]
  first: Expression | null
  line: number
}
export type Expression = { line: number } & (
  | { kind: 'number'; text: string }
  | { kind: 'truth'; value: boolean }
  | { kind: 'name'; name: string; space: string }
  | { kind: 'before' | 'after'; mark: string; of: Expression }
  | { kind: 'both' | 'assign'; mark: string; a: Expression; b: Expression }
  | { kind: 'choose'; test: Expression; a: Expression; b: Expression }
  | { kind: 'call'; of: Expression; inputs: Expression[]; types: (TypeNode | Expression)[] }
  | { kind: 'make'; type: TypeNode; inputs: Expression[] }
  | { kind: 'cast' | 'bits'; type: TypeNode; of: Expression }
  | { kind: 'member'; of: Expression; name: string }
  | { kind: 'index'; of: Expression; at: Expression }
  | { kind: 'list'; items: Expression[] }
)
export type Statement = { line: number } & (
  | { kind: 'declare'; type: TypeNode; names: Declarator[] }
  | { kind: 'run'; of: Expression }
  | { kind: 'block'; body: Statement[] }
  | { kind: 'if'; test: Expression; yes: Statement; no: Statement | null }
  | { kind: 'for'; first: Statement | null; test: Expression | null; next: Expression | null; body: Statement }
  | { kind: 'each'; type: TypeNode; name: Declarator; list: Expression; body: Statement }
  | { kind: 'while' | 'do'; test: Expression; body: Statement }
  | { kind: 'switch'; of: Expression; body: Statement[] }
  | { kind: 'case'; value: Expression | null }
  | { kind: 'return'; of: Expression | null }
  | { kind: 'break' | 'continue' }
)
export interface Input {
  type: TypeNode
  name: Declarator
}
export interface FunctionNode {
  kind: 'function'
  name: string
  result: TypeNode
  resultIndirect: string
  inputs: Input[]
  generics: { name: string; isType: boolean }[]
  body: Statement[] | null
  line: number
}
export type Declaration =
  | FunctionNode
  | {
      kind: 'struct'
      name: string
      fields: { type: TypeNode; name: Declarator }[]
      methods: FunctionNode[]
      line: number
    }
  | { kind: 'alias'; name: string; type: TypeNode; line: number }
  | { kind: 'enum'; name: string; isScoped: boolean; items: { name: string; value: Expression | null }[]; line: number }
  | { kind: 'variable'; type: TypeNode; names: Declarator[]; line: number }

const qualifiers = [
  'const',
  'constexpr',
  'constant',
  'thread',
  'device',
  'threadgroup',
  'static',
  'inline',
  'volatile',
  'typename',
  'struct',
  'extern',
  'consteval',
  'constinit',
]
const generic = ['vec', 'matrix', 'array', 'texture2d', 'numeric_limits']
const missing = [
  'texture1d',
  'texture3d',
  'texturecube',
  'texture2d_array',
  'texture_buffer',
  'depth2d',
  'atomic_int',
  'atomic_uint',
  'atomic',
  'command_buffer',
  'imageblock',
  'visible_function_table',
  'double',
  'goto',
  'asm',
  'try',
  'throw',
  'new',
  'delete',
  'operator',
  'class',
  'union',
  'virtual',
  'concept',
  'decltype',
  'sizeof',
  'alignof',
  'reinterpret_cast',
  'dynamic_cast',
  'const_cast',
]
const levels = [
  ['||'],
  ['&&'],
  ['|'],
  ['^'],
  ['&'],
  ['==', '!='],
  ['<', '>', '<=', '>='],
  ['<<', '>>'],
  ['+', '-'],
  ['*', '/', '%'],
]

export class Syntax {
  private at = 0
  private readonly types = new Set(['Sound', 'Pictures'])
  private readonly templates = new Set<string>()
  private tokens: Token[] = []

  read(source: string): Declaration[] {
    this.tokens = tokenize(source)
    this.at = 0
    const result: Declaration[] = []
    while (this.next.kind !== 'end') this.top(result)
    return result
  }

  private get next() {
    return this.tokens[this.at]
  }
  private peek(ahead = 1) {
    return this.tokens[Math.min(this.at + ahead, this.tokens.length - 1)]
  }
  private take() {
    const token = this.next
    if (token.kind !== 'end') this.at++
    return token
  }
  private is(text: string) {
    return this.next.text === text && this.next.kind !== 'end'
  }
  private skip(text: string) {
    if (!this.is(text)) return false
    this.at++
    return true
  }
  private expect(text: string, where = '') {
    if (this.skip(text)) return
    const line = text === ';' && this.next.first ? (this.tokens[this.at - 1]?.line ?? this.next.line) : this.next.line
    throw new MetalError(`expected '${text}'${where}`, line)
  }
  private name(what = 'identifier') {
    if (this.next.kind !== 'name') throw new MetalError(`expected ${what}`, this.next.line)
    return this.take().text
  }
  private attributes() {
    while (this.is('[') && this.peek().text === '[') {
      let depth = 0
      do {
        const { text, kind, line } = this.take()
        if (kind === 'end') throw new MetalError("expected ']'", line)
        if (text === '[') depth++
        if (text === ']') depth--
      } while (depth)
    }
  }

  private top(result: Declaration[]) {
    this.attributes()
    const { line } = this.next
    if (this.skip(';')) return
    if (this.skip('using')) {
      if (this.skip('namespace')) {
        while (!this.skip(';')) this.take()
        return
      }
      const name = this.name()
      this.expect('=')
      const type = this.type()
      this.expect(';')
      this.types.add(name)
      result.push({ kind: 'alias', name, type, line })
      return
    }
    if (this.skip('typedef')) {
      if (this.is('struct') && (this.peek().text === '{' || this.peek(2).text === '{')) {
        this.struct(result)
        return
      }
      const type = this.type()
      const name = this.name()
      this.expect(';')
      this.types.add(name)
      result.push({ kind: 'alias', name, type, line })
      return
    }
    if (this.skip('namespace')) {
      if (this.next.kind === 'name') this.take()
      this.expect('{')
      while (!this.skip('}')) {
        if (this.next.kind === 'end') throw new MetalError("expected '}'", this.next.line)
        this.top(result)
      }
      return
    }
    if (this.is('static_assert')) {
      while (!this.skip(';')) this.take()
      return
    }
    if (this.is('struct') && this.peek().kind === 'name' && ['{', ';'].includes(this.peek(2).text)) {
      this.struct(result)
      return
    }
    if (this.is('enum')) {
      result.push(this.enumeration())
      return
    }
    const generics: FunctionNode['generics'] = []
    if (this.skip('template')) {
      this.expect('<')
      while (!this.skip('>')) {
        const isType = this.is('typename') || this.is('class')
        if (isType) this.take()
        else this.type()
        const name = this.name()
        if (isType) this.types.add(name)
        generics.push({ name, isType })
        if (!this.skip(',') && !this.is('>')) throw new MetalError("expected ',' or '>'", this.next.line)
      }
      if (this.is('struct')) throw new MetalError('templates of structs can’t be translated for the web', line)
    }
    const isStage = ['vertex', 'fragment', 'kernel'].includes(this.next.text)
    if (isStage) this.take()
    const type = this.type('unknown type name')
    const indirect = ['&', '*'].includes(this.next.text) ? this.take().text : ''
    if (this.next.kind === 'name' && this.peek().text === '(' && type.name !== 'sampler') {
      const made = this.function(type, indirect, generics)
      if (!isStage) result.push(made)
      return
    }
    if (indirect) this.at--
    const names = this.declarators()
    this.expect(';', ' after top level declarator')
    result.push({ kind: 'variable', type, names, line })
  }

  private function(result: TypeNode, resultIndirect: string, generics: FunctionNode['generics']): FunctionNode {
    const { line } = this.next
    const name = this.name()
    if (generics.length) this.templates.add(name)
    this.expect('(')
    const inputs: Input[] = []
    if (this.is('void') && this.peek().text === ')') this.take()
    while (!this.skip(')')) {
      this.attributes()
      const type = this.type()
      const input = this.declarator(false)
      this.attributes()
      if (this.skip('=')) input.first = this.assignment()
      inputs.push({ type, name: input })
      if (!this.skip(',') && !this.is(')')) throw new MetalError("expected ')'", this.next.line)
    }
    while (this.is('const') || this.is('thread') || this.is('constant')) this.take()
    this.attributes()
    const body = this.is('{') ? this.block() : null
    if (!body) this.expect(';', ' after function declaration')
    return { kind: 'function', name, result, resultIndirect, inputs, generics, body, line }
  }

  private struct(result: Declaration[]) {
    const { line } = this.take()
    let name = this.next.kind === 'name' ? this.name() : ''
    if (name) this.types.add(name)
    if (this.skip(';')) return
    this.expect('{')
    const fields: { type: TypeNode; name: Declarator }[] = []
    const methods: FunctionNode[] = []
    while (!this.skip('}')) {
      if (this.next.kind === 'end') throw new MetalError("expected '}'", this.next.line)
      this.attributes()
      if (this.skip(';')) continue
      if (this.is(name) && this.peek().text === '(') {
        throw new MetalError('constructors of structs can’t be translated for the web', this.next.line)
      }
      if (this.is('enum') || (this.is('struct') && this.peek(2).text === '{')) {
        if (this.is('enum')) result.push(this.enumeration())
        else this.struct(result)
        continue
      }
      const type = this.type('unknown type name')
      const indirect = ['&', '*'].includes(this.next.text) ? this.take().text : ''
      if (this.next.kind === 'name' && this.peek().text === '(') {
        methods.push(this.function(type, indirect, []))
        continue
      }
      if (indirect) this.at--
      for (const field of this.declarators()) fields.push({ type, name: field })
      this.expect(';', ' at end of declaration list')
    }
    if (this.next.kind === 'name') {
      const after = this.name()
      if (!name) name = after
      else if (after !== name) result.push({ kind: 'alias', name: after, type: this.simple(name, line), line })
      this.types.add(after)
    }
    this.expect(';', ' after struct')
    result.push({ kind: 'struct', name, fields, methods, line })
  }

  private simple(name: string, line: number): TypeNode {
    return { name, inputs: [], isConst: false, space: null, line }
  }

  private enumeration(): Declaration {
    const { line } = this.take()
    const isScoped = this.skip('class') || this.skip('struct')
    const name = this.next.kind === 'name' ? this.name() : ''
    if (this.skip(':')) this.type()
    if (name) this.types.add(name)
    this.expect('{')
    const items: { name: string; value: Expression | null }[] = []
    while (!this.skip('}')) {
      const item = this.name()
      items.push({ name: item, value: this.skip('=') ? this.assignment() : null })
      if (!this.skip(',') && !this.is('}')) throw new MetalError("expected '}'", this.next.line)
    }
    this.expect(';', ' after enum')
    return { kind: 'enum', name, isScoped, items, line }
  }

  private startsType(ahead = 0): boolean {
    const token = this.peek(ahead)
    if (token.kind !== 'name') return false
    if (token.text === 'metal' && this.peek(ahead + 1).text === '::') return this.startsType(ahead + 2)
    return (
      qualifiers.includes(token.text) ||
      token.text === 'auto' ||
      token.text === 'unsigned' ||
      token.text === 'signed' ||
      token.text === 'sampler' ||
      this.types.has(token.text) ||
      generic.includes(token.text) ||
      named(token.text) !== null
    )
  }

  private type(problem = 'unknown type name'): TypeNode {
    const { line } = this.next
    let isConst = false
    let space: TypeNode['space'] = null
    const qualify = () => {
      while (qualifiers.includes(this.next.text) && this.next.kind === 'name') {
        const { text } = this.take()
        if (text === 'const' || text.startsWith('conste') || text.startsWith('consti')) isConst = true
        if (text === 'constant') space = 'constant'
        if (text === 'thread' || text === 'device' || text === 'threadgroup') space = 'thread'
      }
    }
    qualify()
    if (this.is('metal') && this.peek().text === '::') this.at += 2
    if (this.next.kind !== 'name') throw new MetalError('expected a type', this.next.line)
    const { text } = this.next
    if (missing.includes(text)) throw new MetalError(`'${text}' can’t be translated for the web`, this.next.line)
    if (!this.startsType()) throw new MetalError(`${problem} '${text}'`, this.next.line)
    this.take()
    let name = text
    const inputs: TypeNode['inputs'] = []
    if (text === 'unsigned' || text === 'signed') {
      name = ['char', 'short', 'int', 'long'].includes(this.next.text) ? this.take().text : 'int'
      if (text === 'unsigned') name = 'u' + name
      if (name.endsWith('long') || name.endsWith('short')) this.skip('int')
    } else if (generic.includes(text)) {
      this.expect('<')
      while (!this.is('>') && !this.is('>>')) {
        if (this.startsType()) inputs.push(this.type())
        else inputs.push(this.level(8))
        if (!this.skip(',') && !this.is('>') && !this.is('>>')) throw new MetalError("expected '>'", this.next.line)
      }
      if (this.is('>>')) this.tokens[this.at] = { ...this.next, text: '>' }
      else this.take()
    }
    if (name === 'long') while (this.is('long') || this.is('int')) this.take()
    if (name === 'short') this.skip('int')
    qualify()
    return { name, inputs, isConst, space, line }
  }

  private declarator(isRequired = true): Declarator {
    const { line } = this.next
    let indirect: Declarator['indirect'] = ''
    let isWrapped = false
    while (true) {
      if (this.is('*') || this.is('&') || this.is('&&')) {
        if (indirect) throw new MetalError('pointers to pointers can’t be translated for the web', line)
        indirect = this.take().text === '*' ? '*' : '&'
      } else if (this.is('(') && ['&', '*'].includes(this.peek().text)) {
        this.take()
        isWrapped = true
      } else if (qualifiers.includes(this.next.text)) this.take()
      else break
    }
    const name = isRequired || this.next.kind === 'name' ? this.name() : ''
    if (isWrapped) this.expect(')')
    const sizes: (Expression | null)[] = []
    while (this.is('[') && this.peek().text !== '[') {
      this.take()
      sizes.push(this.is(']') ? null : this.expression())
      this.expect(']')
    }
    return { name, indirect, sizes, first: null, line }
  }

  private declarators() {
    const names: Declarator[] = []
    do {
      const made = this.declarator()
      this.attributes()
      if (this.skip('=')) made.first = this.initial()
      else if (this.is('{')) made.first = this.initial()
      else if (this.is('(')) {
        const { line } = this.take()
        const items = this.inputs(')')
        made.first = { kind: 'list', items, line }
      }
      names.push(made)
    } while (this.skip(','))
    return names
  }
  private initial(): Expression {
    if (!this.is('{')) return this.assignment()
    const { line } = this.take()
    const items: Expression[] = []
    while (!this.skip('}')) {
      if (this.is('.') && this.peek().kind === 'name') {
        throw new MetalError('designated initializers can’t be translated for the web', this.next.line)
      }
      items.push(this.initial())
      if (!this.skip(',') && !this.is('}')) throw new MetalError("expected '}'", this.next.line)
    }
    return { kind: 'list', items, line }
  }
  private inputs(end: string) {
    const items: Expression[] = []
    while (!this.skip(end)) {
      items.push(this.initial())
      if (!this.skip(',') && !this.is(end)) throw new MetalError(`expected '${end}'`, this.next.line)
    }
    return items
  }

  private block(): Statement[] {
    this.expect('{')
    const body: Statement[] = []
    while (!this.skip('}')) {
      if (this.next.kind === 'end') throw new MetalError("expected '}'", this.next.line)
      body.push(this.statement())
    }
    return body
  }

  private declaration(): Statement | null {
    if (!this.startsType()) return null
    const start = this.at
    const { line } = this.next
    const type = this.type()
    const isDeclaration =
      (this.next.kind === 'name' && !this.is('metal')) ||
      this.is('&') ||
      this.is('*') ||
      this.is('&&') ||
      (this.is('(') && this.peek().text === '&' && this.peek(3).text === ')' && this.peek(4).text === '[')
    if (!isDeclaration) {
      this.at = start
      return null
    }
    return { kind: 'declare', type, names: this.declarators(), line }
  }

  private statement(): Statement {
    this.attributes()
    const { line, text, kind } = this.next
    if (text === '{') return { kind: 'block', body: this.block(), line }
    if (this.skip(';')) return { kind: 'block', body: [], line }
    if (kind === 'name') {
      if (this.skip('if')) {
        this.skip('constexpr')
        this.expect('(', " after 'if'")
        const first = this.declaration()
        if (first) this.expect(';')
        const test = this.expression()
        this.expect(')')
        const yes = this.statement()
        const made: Statement = { kind: 'if', test, yes, no: this.skip('else') ? this.statement() : null, line }
        return first ? { kind: 'block', body: [first, made], line } : made
      }
      if (this.skip('for')) {
        this.expect('(', " after 'for'")
        if (this.startsType()) {
          const start = this.at
          const type = this.type()
          const name = this.declarator()
          if (this.skip(':')) {
            const list = this.initial()
            this.expect(')')
            return { kind: 'each', type, name, list, body: this.statement(), line }
          }
          this.at = start
        }
        let first: Statement | null = this.declaration()
        if (!first && !this.is(';')) first = { kind: 'run', of: this.expression(), line }
        this.expect(';', " in 'for' statement specifier")
        const test = this.is(';') ? null : this.expression()
        this.expect(';', " in 'for' statement specifier")
        const next = this.is(')') ? null : this.expression()
        this.expect(')')
        return { kind: 'for', first, test, next, body: this.statement(), line }
      }
      if (this.skip('while')) {
        this.expect('(', " after 'while'")
        const test = this.expression()
        this.expect(')')
        return { kind: 'while', test, body: this.statement(), line }
      }
      if (this.skip('do')) {
        const body = this.statement()
        this.expect('while', ' in do/while loop')
        this.expect('(', " after 'while'")
        const test = this.expression()
        this.expect(')')
        this.expect(';', ' after do/while statement')
        return { kind: 'do', test, body, line }
      }
      if (this.skip('switch')) {
        this.expect('(', " after 'switch'")
        const of = this.expression()
        this.expect(')')
        return { kind: 'switch', of, body: this.block(), line }
      }
      if (this.skip('case')) {
        const value = this.expression()
        this.expect(':', " after 'case'")
        return { kind: 'case', value, line }
      }
      if (text === 'default' && this.peek().text === ':') {
        this.at += 2
        return { kind: 'case', value: null, line }
      }
      if (this.skip('return')) {
        const of = this.is(';') ? null : this.initial()
        this.expect(';', ' after return statement')
        return { kind: 'return', of, line }
      }
      if (text === 'break' || text === 'continue') {
        this.take()
        this.expect(';', ` after ${text} statement`)
        return { kind: text, line }
      }
      if (text === 'static_assert') {
        while (!this.skip(';')) this.take()
        return { kind: 'block', body: [], line }
      }
      if (text === 'using' || text === 'typedef' || (text === 'struct' && this.peek(2).text === '{')) {
        throw new MetalError(
          `'${text}' inside a function can’t be translated for the web, move it to the top of the file`,
          line,
        )
      }
      if (missing.includes(text)) throw new MetalError(`'${text}' can’t be translated for the web`, line)
      const declared = this.declaration()
      if (declared) {
        this.expect(';', ' at end of declaration')
        return declared
      }
      if (this.peek().kind === 'name' && !this.startsType()) throw new MetalError(`unknown type name '${text}'`, line)
    }
    const of = this.expression()
    this.expect(';', ' after expression')
    return { kind: 'run', of, line }
  }

  private expression(): Expression {
    let a = this.assignment()
    while (this.is(',')) {
      const { line } = this.take()
      a = { kind: 'both', mark: ',', a, b: this.assignment(), line }
    }
    return a
  }
  private assignment(): Expression {
    const a = this.level(0)
    const { line, text } = this.next
    if (this.skip('?')) {
      const yes = this.expression()
      this.expect(':')
      return { kind: 'choose', test: a, a: yes, b: this.assignment(), line }
    }
    if (['=', '+=', '-=', '*=', '/=', '%=', '&=', '|=', '^=', '<<=', '>>='].includes(text)) {
      this.take()
      return { kind: 'assign', mark: text.slice(0, -1), a, b: this.initial(), line }
    }
    return a
  }
  private level(rank: number): Expression {
    if (rank === levels.length) return this.unary()
    let a = this.level(rank + 1)
    while (levels[rank].includes(this.next.text)) {
      const { text, line } = this.take()
      a = { kind: 'both', mark: text, a, b: this.level(rank + 1), line }
    }
    return a
  }
  private unary(): Expression {
    const { text, line, kind } = this.next
    if (kind === 'mark' && ['-', '+', '!', '~', '++', '--', '&', '*'].includes(text)) {
      this.take()
      return { kind: 'before', mark: text, of: this.unary(), line }
    }
    if (text === '(' && this.startsType(1)) {
      const start = this.at
      this.take()
      const type = this.type()
      if (this.skip(')')) {
        if (this.is('{'))
          return this.after({ kind: 'make', type, inputs: (this.initial() as { items: Expression[] }).items, line })
        return { kind: 'cast', type, of: this.unary(), line }
      }
      this.at = start
    }
    return this.after(this.primary())
  }
  private after(of: Expression): Expression {
    while (true) {
      const { text, line } = this.next
      if (this.skip('.') || this.skip('->')) {
        this.skip('template')
        const name = this.name('a member name')
        of = { kind: 'member', of, name, line }
      } else if (this.skip('[')) {
        const at = this.expression()
        this.expect(']')
        of = { kind: 'index', of, at, line }
      } else if (this.skip('(')) {
        of = { kind: 'call', of, inputs: this.inputs(')'), types: [], line }
      } else if (this.is('++') || this.is('--')) {
        this.take()
        of = { kind: 'after', mark: text, of, line }
      } else return of
    }
  }
  private primary(): Expression {
    const { text, line, kind } = this.next
    if (kind === 'number') {
      this.take()
      return { kind: 'number', text, line }
    }
    if (this.skip('(')) {
      const inside = this.expression()
      this.expect(')')
      return inside
    }
    if (text === '[') throw new MetalError('lambda expressions can’t be translated for the web', line)
    if (kind !== 'name') throw new MetalError('expected expression', line)
    if (this.skip('true')) return { kind: 'truth', value: true, line }
    if (this.skip('false')) return { kind: 'truth', value: false, line }
    if (text === 'static_cast' || text === 'as_type') {
      this.take()
      this.expect('<')
      const type = this.type()
      this.expect('>')
      this.expect('(')
      const of = this.expression()
      this.expect(')')
      return { kind: text === 'as_type' ? 'bits' : 'cast', type, of, line }
    }
    if (missing.includes(text)) throw new MetalError(`'${text}' can’t be translated for the web`, line)
    if (this.startsType() && !(this.types.has(text) && this.peek().text === '::')) {
      const type = this.type()
      if (type.name === 'numeric_limits') {
        this.expect('::')
        const name = this.name()
        this.expect('(')
        this.expect(')')
        const inner = type.inputs[0]
        return { kind: 'name', name, space: 'numeric_limits:' + (inner && 'name' in inner ? inner.name : ''), line }
      }
      if (this.is('{')) return { kind: 'make', type, inputs: (this.initial() as { items: Expression[] }).items, line }
      this.expect('(', ' for function-style cast or type construction')
      return { kind: 'make', type, inputs: this.inputs(')'), line }
    }
    let name = this.take().text
    let space = ''
    while (this.skip('::')) {
      space = name
      name = this.name()
    }
    if (this.templates.has(name) && this.is('<')) {
      this.take()
      const types: (TypeNode | Expression)[] = []
      while (!this.skip('>')) {
        types.push(this.startsType() ? this.type() : this.level(8))
        if (!this.skip(',') && !this.is('>')) throw new MetalError("expected '>'", this.next.line)
      }
      this.expect('(')
      return { kind: 'call', of: { kind: 'name', name, space, line }, inputs: this.inputs(')'), types, line }
    }
    return { kind: 'name', name, space, line }
  }
}
