import {
  isText, newId, smartFieldName, smartFields, smartTests, tagFields, tagName, type SmartField, type SmartList,
  type SmartTest, type TagField,
} from './catalog'
import { paintArt } from './cover'
import { DialogSurface } from './dialog'
import { Field } from './field'
import { files } from './files'
import { footerDisplay, footerSocket, footerTrim } from './footer'
import { clamp, pt, rect, type R } from './geometry'
import { fill } from './gfx'
import { label, star } from './metalwork'
import { extension, trackTime, type Track } from './model'
import type { Menu } from './popup'
import { ScrollBar } from './scrollbar'
import { app } from './state'
import { inks } from './theme'
import type { Press } from './view'

const places: Partial<Record<TagField, [x: number, row: number, right: number]>> = {
  title: [222, 0, 487], artist: [222, 1, 487], album: [222, 2, 487], albumArtist: [222, 3, 487], year: [222, 4, 262],
  track: [322, 4, 366], disc: [428, 4, 487], genre: [222, 5, 487], comment: [222, 6, 487],
}

export class SongDialog extends DialogSurface {
  private readonly rows: { tag: TagField; field: Field; frame: R; original: string }[]
  private status = ''
  private isSearching = false
  private summary = ''
  constructor(private readonly tracks: Track[]) {
    const one = tracks.length === 1
    super(one ? 'Song Details' : `Edit ${tracks.length} Songs`, { w: 504, h: 316 }, 'Save', 'Cancel')
    const sets = tracks.map(track => app.catalog.tags(track))
    this.rows = tagFields.map(tag => {
      const [x, row, right] = places[tag]!
      const values = new Set(sets.map(tags => tags[tag] ?? ''))
      const original = values.size === 1 ? [...values][0] : ''
      const field = new Field(tagName(tag), original)
      if (values.size > 1) field.input.placeholder = 'Different values'
      return { tag, field, original, frame: rect(x, 37 + row * 30, right - x, 15.5) }
    })
    this.fields = this.rows.map(row => row.field)
    this.summary = one ? '' : `${tracks.length} songs selected`
    if (one) void this.describe(tracks[0])
  }
  private async describe(track: Track) {
    const blob = files.has(track.url) ? await files.quiet(track.url) : null
    const seconds = app.catalog.duration(track)
    const megabytes = blob ? blob.size / 1e6 : 0
    const plays = app.prefs.counts[track.url]
    this.summary = [
      blob && extension(files.name(track.url)).toUpperCase(), seconds !== null && trackTime(seconds),
      blob && seconds && !track.url.includes('#') && `${Math.round((blob.size * 0.008) / seconds)} kbps`,
      blob && (megabytes >= 1 ? megabytes.toFixed(1) + ' MB' : Math.round(blob.size / 1000) + ' KB'),
      plays && `played ${plays}×`,
    ].filter(Boolean).join(', ')
    this.invalidate()
  }
  accept() {
    const changes: Partial<Record<TagField, string>> = {}
    for (const { tag, field, original } of this.rows) if (field.input.value !== original) changes[tag] = field.input.value
    if (Object.keys(changes).length) app.catalog.edit(this.tracks, changes)
    super.accept()
  }
  private async find() {
    if (this.isSearching) return
    this.isSearching = true
    this.status = 'Searching...'
    this.invalidate()
    try {
      const values = await app.catalog.findDetails(this.tracks[0])
      for (const { tag, field } of this.rows) if (!field.input.value) field.input.value = values[tag] ?? ''
      this.status = 'Found. Check it, then save.'
    } catch (error) {
      this.status = (error as Error).message
    }
    this.isSearching = false
    this.invalidate()
  }
  protected chosen(id: string) {
    const { catalog } = app
    if (id === 'find') void this.find()
    else if (id.startsWith('rate:')) {
      const stars = Number(id.slice(5))
      catalog.rate(this.tracks, catalog.rating(this.tracks[0]) === stars ? 0 : stars)
    }
  }
  protected paintContent() {
    const { tracks, w } = this
    paintArt(tracks[0], rect(11, 31, 118, 118))
    const rating = app.catalog.rating(tracks[0])
    for (let n = 1; n <= 5; n++) {
      const center = pt(30 + (n - 1) * 20, 166)
      star(center, 8, n <= rating, inks.case, 0.22)
      this.hit('rate:' + n, rect(center.x - 10, 155, 20, 22))
    }
    for (const { tag, field, frame } of this.rows) {
      const small = tag === 'track' || tag === 'disc'
      const width = small ? 44 : 80
      label(
        tag === 'track' ? 'Track' : tag === 'disc' ? 'Disc' : tagName(tag),
        rect(frame.x - width - 5 + (small ? 4 : 0), frame.midY - 8.5, width, 17), 12.5, inks.case, { bold: true, as: 'field' },
      )
      this.well(field, frame)
    }
    label(this.summary, rect(13, 246, w - 26, 14), 11.5, inks.case, { as: 'details' })
    const place = tracks.length === 1 ? app.location(tracks[0]) : ''
    label(this.status || place, rect(13, 259, w - 26, 14), 11.5, inks.case.alpha(0.8), { as: 'status' })
  }
  protected paintFooterSpace(space: R) {
    if (this.tracks.length !== 1) {
      super.paintFooterSpace(space)
      return
    }
    footerSocket(this, 'find', 'Find Art and Details', rect(space.x, space.y, 150, space.h))
    footerTrim(space.x + 150, space.maxX, space.midY)
  }
}

const plain = (text: string) => text.normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase()

export class JumpDialog extends DialogSurface {
  private matches: number[] = []
  private place = 0
  private offset = 0
  private readonly page = 12
  private readonly viewport = rect(9.5, 62, 468, 12 * 19)
  private readonly words: string[]
  constructor() {
    super('Jump to File', { w: 504, h: 332 }, 'Play', 'Cancel')
    const { queue } = app.prefs
    this.words = queue.tracks.map((track, i) => plain(`${i + 1} ${track.title} ${app.catalog.tags(track).album ?? ''}`))
    const field = new Field('Find a song in the playlist')
    field.input.oninput = () => this.search()
    this.fields = [field]
    this.search()
    this.place = Math.max(0, this.matches.indexOf(queue.index))
    this.offset = Math.max(0, Math.min(this.place - this.page / 2, this.matches.length - this.page))
  }
  get choice() {
    return this.matches[this.place] ?? null
  }
  private search() {
    const { text } = this.fields[0]
    const wanted = plain(text).split(' ')
    this.matches = this.words.flatMap((words, i) => (wanted.every(word => words.includes(word)) ? [i] : []))
    // A number on its own goes straight to that place in the playlist.
    const at = /^\d+$/.test(text) ? this.matches.indexOf(Number(text) - 1) : -1
    if (at > 0) this.matches.unshift(...this.matches.splice(at, 1))
    this.place = this.offset = 0
    this.invalidate()
  }
  private move(delta: number) {
    this.place = clamp(this.place + delta, 0, Math.max(0, this.matches.length - 1))
    this.offset = Math.min(this.place, Math.max(this.offset, this.place - this.page + 1))
    this.invalidate()
  }
  key(event: KeyboardEvent) {
    const steps: Record<string, number> = { ArrowDown: 1, ArrowUp: -1, PageDown: this.page, PageUp: -this.page }
    if (!steps[event.key]) return super.key(event)
    this.move(steps[event.key])
    return true
  }
  get scrollBar() {
    return new ScrollBar(this.viewport, this.page, Math.max(0, this.matches.length - this.page), this.offset)
  }
  scroll(position: number) {
    this.offset = clamp(Math.round(position), 0, Math.max(0, this.matches.length - this.page))
    this.invalidate()
  }
  protected started(event: Press) {
    if (this.pressed.startsWith('entry:')) this.place = Number(this.pressed.slice(6))
    super.started(event)
  }
  protected chosen(id: string, event: Press) {
    if (id.startsWith('entry:') && event.clicks === 2) this.accept()
  }
  accept() {
    if (this.choice !== null) super.accept()
  }
  protected paintContent() {
    const { viewport, matches, offset } = this
    const [field] = this.fields
    const frame = rect(17, 35, 470, 15.5)
    this.well(field, frame)
    if (!field.input.value) {
      label('Type part of a title, artist or album', frame.inset(2, -1), 13, inks.lcd.alpha(0.7), { as: 'search' })
    }
    this.paintList(viewport, 'dialog')
    this.paintFrame(viewport)
    if (!matches.length) label('No matching songs', viewport, 13, inks.row(false), { center: true, as: 'empty' })
    const { queue } = app.prefs
    for (let i = offset; i < Math.min(matches.length, offset + this.page); i++) {
      const row = rect(viewport.x, viewport.y + (i - offset) * 19, viewport.w, 19)
      const index = matches[i]
      const track = queue.tracks[index]
      const id = 'entry:' + i
      const on = i === this.place
      const playing = index === queue.index
      const duration = app.catalog.duration(track)
      const time = duration === null ? '' : trackTime(duration)
      this.hit(id, row)
      const done = this.paintLine(
        'dialog', row, track.title,
        { on, hot: this.hover === id, playing, index, more: { detail: time, kind: 'song' } },
        () => {
          if (on) fill(row, inks.selectedFace)
        },
      )
      if (done) continue
      const ink = inks.row(on, playing)
      label(`${index + 1}.  ${track.title}`, rect(row.x + 7, row.y, row.w - 66, 19), 13, ink, { role: 'list' })
      label(time, rect(row.maxX - 52, row.y, 48, 19), 13, ink, { role: 'list' })
    }
  }
  protected paintFooterSpace(space: R) {
    const lcd = rect(space.x, space.y, 116.5, space.h)
    footerDisplay(lcd, `${this.matches.length} ${this.matches.length === 1 ? 'SONG' : 'SONGS'}`)
    footerTrim(lcd.maxX, space.maxX, space.midY)
  }
}

export class SmartListDialog extends DialogSurface {
  readonly list: SmartList
  constructor(old: SmartList | null) {
    super(old ? 'Edit Smart List' : 'New Smart List', { w: 504, h: 276 }, 'Save', 'Cancel')
    this.list = old ? structuredClone(old) : { id: newId(), name: '', any: false, rules: [] }
    while (this.list.rules.length < 4) this.list.rules.push({ field: 'artist', test: 'contains', value: '' })
    this.fields = [
      new Field('Name', this.list.name), ...this.list.rules.map((rule, i) => new Field(`Value ${i + 1}`, rule.value)),
    ]
  }
  options(menu: string): Menu {
    const [, index, kind] = menu.split(':')
    const rule = this.list.rules[Number(index)]
    if (!rule) return []
    if (kind === 'field') {
      return smartFields.map(field => ({ title: smartFieldName(field), id: `${menu}:${field}`, on: rule.field === field }))
    }
    const tests: SmartTest[] = isText(rule.field) ? ['contains', 'lacks', 'equals'] : ['atLeast', 'atMost', 'equals']
    return tests.map(test => ({ title: smartTests[test], id: `${menu}:${test}`, on: rule.test === test }))
  }
  pick(id: string) {
    const [, index, kind, value] = id.split(':')
    const rule = this.list.rules[Number(index)]
    if (!rule) return
    if (kind === 'field') {
      const field = value as SmartField
      if (isText(field) !== isText(rule.field)) rule.test = isText(field) ? 'contains' : 'atLeast'
      rule.field = field
    } else {
      rule.test = value as SmartTest
    }
    this.invalidate()
  }
  accept() {
    const [name, ...values] = this.fields
    this.list.name = name.text
    values.forEach((field, i) => (this.list.rules[i].value = field.text))
    if (!this.list.name) name.focus()
    else if (this.list.rules.every(rule => !rule.value)) values[0].focus()
    else super.accept()
  }
  protected chosen(id: string) {
    if (id === 'any') this.list.any = !this.list.any
    const r = this.hits.find(([name]) => name === id)?.[1]
    if (id.startsWith('Smart:') && r) app.popup.open(id, this, pt(r.x, r.maxY))
    this.invalidate()
  }
  protected paintContent() {
    const bold = { bold: true, as: 'field' }
    const name = rect(72, 37, 415, 15.5)
    label('Name', rect(14.5, name.midY - 8.5, 50, 17), 12.5, inks.case, bold)
    this.well(this.fields[0], name)
    label('Show songs that match', rect(14.5, 66, 146, 20.5), 12.5, inks.case, bold)
    footerSocket(this, 'any', this.list.any ? 'Any rule' : 'Every rule', rect(162, 66, 92, 20.5))
    this.list.rules.forEach((rule, i) => {
      const frame = rect(306, 102 + i * 31, 181, 15.5)
      const y = frame.midY - 10.25
      footerSocket(this, `Smart:${i}:field`, smartFieldName(rule.field), rect(12, y, 146, 20.5))
      footerSocket(this, `Smart:${i}:test`, smartTests[rule.test], rect(162, y, 128, 20.5))
      this.well(this.fields[i + 1], frame)
    })
  }
  protected paintFooterSpace(space: R) {
    label('Rules without a value are ignored.', space.inset(5, 0), 12, inks.case, { as: 'status' })
  }
}
