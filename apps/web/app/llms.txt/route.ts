import { official } from '@/lib/official'
import { questions } from '@/lib/questions'
import { author, description, download, name, url, version } from '@/lib/site'
import { groups } from '@/lib/skins'

const text = `# ${name}

> ${description}

${name} is made by ${author.name}. It's a tribute to the original Winamp, not the official app, and is not affiliated with or endorsed by Winamp or YouTube.

- Version: ${version}
- Price: free
- Requires: macOS 14 or later, Apple silicon or Intel
- Install: open the disk image and drag Winamp into Applications. If macOS blocks it, follow [Apple's guide](https://support.apple.com/en-us/102445).

## Features

- 10-band equalizer with presets, and settings saved for one song
- 76 audio and video file types, from MP3 and FLAC to tracker and game music
- YouTube search and playback with no account
- Internet radio from Radio Browser and SHOUTcast
- Songs from the Music library on the Mac
- Timed lyrics, crossfade between local songs, and Milkdrop with 11 more visualizations
- The original keyboard shortcuts: Z, X, C, V and B for previous, play, pause, stop and next
- Old Winamp skins (.wsz and .wal) and new ones (.wampskin), including skins made by AI agents such as Claude Code and Codex

## Pages

- [Home](${url}/): what the app does, with a player that runs in the browser
- [Skins](${url}/skins): try every skin in the browser and download it
- [Download ${name} ${version}](${download}): disk image for Apple silicon and Intel

## Questions

${questions.map(({ question, answer }) => `### ${question}\n\n${answer}`).join('\n\n')}

## Skins

${groups.map(({ title, skins }) => `- ${title}: ${skins.map(skin => skin.name).join(', ')}`).join('\n')}

## The official Winamp

${official.map(({ href, name, about }) => `- [${name}](${href}): ${about}`).join('\n')}
`

export const GET = () => new Response(text, { headers: { 'Content-Type': 'text/plain; charset=utf-8' } })
