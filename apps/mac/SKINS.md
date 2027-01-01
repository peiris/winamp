# Make a skin for Winamp for Mac

This guide is written for AI agents and for people working by hand. A skin is a folder with a `skin.json` file and any other files it uses. A skin sets the colors of every surface, can replace any part with artwork, and can give every window its own shape and [layout](#layout). It can design the [song rows](#song-rows), [menus](#menus) and [new song notification](#new-song-notification), draw any part [with code](#draw-any-part), and bring its own [visualizers](#visualizers), [motion](#motion), [fonts](#fonts), [sounds](#sounds) and [scripts](#scripts).

## Work on a skin

1. Make the folder `~/Library/Application Support/winamp/Skins/<name>/` with a `skin.json` that starts as `{"format": 1, "name": "<name>", "colors": {}, "art": {}}`, then choose the skin under **Options → Skins**.
2. Edit the files in that folder. The player redraws each time a file is saved. If there is a mistake, it keeps the last working version and shows the problem in the song display.
3. To look at the result, render every window to one image and open it:

   ```sh
   "/Applications/Winamp.app/Contents/MacOS/Winamp" --skin-preview "<skin folder>" /tmp/skin-preview.png
   ```

   The command prints errors, unknown names and pictures that take too much space. Lines that start with `Problem:` name text that is hard to read against what is really behind it, and controls that are missing or look the same on and off. It exits with status 1 if there are problems or the skin cannot load. Run it after each round of changes and check the picture for stretched artwork and parts that no longer match. The picture is large, so crop or shrink it to look at one window at a time.

   It also writes `/tmp/skin-preview-player.png`, a closer look at the main window and the playlist, and `/tmp/skin-preview-parts.png`, which shows each part the skin draws in every state, and prints `Standard look:` with the parts in the preview that the skin leaves alone. For a skin that should not look like Winamp Modern anywhere, work through that list. A number from 0 to 1 at the end of the command shows that place in the song, such as `1` for a tonearm at the end. The previews are stills: `s.time` is 1, events and timers do not run, and `g.content()` leaves the parts sheet empty.

   To see every part with its size, state and words, add `draw("*", (g, s) => { log(s); g.content(); });` to a script for one run.

**Options → Skins → Pick a Part** lets someone click anything in the player to copy its art name, color names, size and position. When a request includes that text, change the named part.

Start with colors, since four or five of them restyle the whole player. Then add artwork where the skin needs its own shapes or materials. Prefer SVG, which stays sharp at every size. Use [code](#draw-any-part) for anything that depends on a state, a value or the music.

### Start from a picture

```sh
"/Applications/Winamp.app/Contents/MacOS/Winamp" --skin-from-image photo.jpg "Skin name" "<new folder>"
```

This makes a finished skin from any picture, SVG included. It takes the colors from the picture, puts it behind every window and keeps the text readable. Then change whatever should be different.

The player gives the agents on your Mac a skill with these steps, so you can ask for a skin in any new chat. **Options → Skins → Let AI Agents Make Skins** turns this off.

## skin.json

```json
{
  "format": 1,
  "name": "Walnut Hi-Fi",
  "author": "Your name",
  "corners": 2,
  "colors": {
    "case": "#6B4226",
    "buttons": ["#3A2A10", "#D9B878", "#FFF6DC"],
    "display": "#1B120A",
    "displayText": "#FFB347",
    "lamp": "#FF7A2F",
    "spectrum": ["#FF3B1F", "#FFB347", "#FFE08A"]
  },
  "art": {
    "player": "art/wood.svg",
    "window": { "image": "art/wood.svg", "slice": [20, 20, 20, 20] },
    "transport": "art/knob.svg",
    "transport:pressed": "art/knob-down.svg",
    "transport.play": "art/play.svg",
    "dimple": "none"
  }
}
```

| Setting | Value |
| --- | --- |
| `format` | `1` |
| `name` | Required. 1 to 60 characters |
| `author` | Optional. Shown when someone installs the skin |
| `corners` | Optional. Window corner radius from 0 (square) to 12. The default is 7.6 |
| `onePlayButton` | Optional. `true` replaces Play, Pause and Stop with [one button](#one-play-button) in the standard main window and windowshade |
| `colors` | Optional. See [Colors](#colors) |
| `art` | Optional. See [Artwork](#artwork) |
| `layout`, `windows` | Optional. See [Layout](#layout) |
| `rows`, `menu` | Optional. See [Song rows](#song-rows) and [Menus](#menus) |
| `visualizers` | Optional. See [Visualizers](#visualizers) |
| `fonts`, `sounds`, `script` | Optional. See [Fonts](#fonts), [Sounds](#sounds) and [Scripts](#scripts) |

## Colors

Colors are written as `"#RRGGBB"`. Every color is optional. Anything left out follows the surface it belongs to, and text left out becomes black or white, whichever is readable. Text colors that are set are used exactly, so check that they are readable.

The player is drawn in 3D. A surface color is the middle of its shading, and the player works out the shadows and highlights. To control them, give three colors: `[shadow, middle, highlight]`.

| Surface | Used for | If left out |
| --- | --- | --- |
| `case` | Body of every window, drawer, trays and sockets | Winamp Modern silver |
| `shelf` | Raised panel behind the volume slider | `case`, lighter |
| `titlebar` | Title bars | `case`, darker |
| `trim` | Rails in title bars and footers, window buttons | `case` |
| `menu` | Menu strip and open menus | `case`, lighter |
| `buttons` | All buttons and slider handles | `case`, lighter |
| `buttonsHover` | Buttons under the pointer | `buttons`, lighter |
| `scrollbar` | Scroll bar buttons and handle | `buttons` |
| `display` | Glass of the main display, search field and small displays | Winamp Modern blue |
| `ticker` | Song title strip in the main display | `display`, darker |
| `list` | Playlist, library and dialog backgrounds | `display` |
| `selection` | Selected row | Between `list` and `listText` |
| `progress` | Filled part of the seek and volume sliders | `lamp` |
| `lamp` | Lit indicator lights | Blue |
| `activeIcon` | Icon of the current transport button, and PL and ML while open | `lamp` |
| `logo` | Lightning bolt | Orange |

| Text and marks | Sits on | If left out |
| --- | --- | --- |
| `titlebarText` | `titlebar` | Black or white |
| `menuText` | `menu` | Black or white |
| `buttonText` | `buttons`, both labels and icons | Black or white |
| `caseText` | `case`, labels in the drawer and column headings | Black or white |
| `equalizerText` | Equalizer frequency labels, on a darker shade of `case` | Black or white |
| `shelfText` | `shelf`, the CONFIG label | Black or white |
| `displayText` | `display`, clock, badges and search text | Black or white |
| `tickerText` | `ticker`, the song title | `displayText` |
| `windowshadeText` | `display`, the song title in windowshade mode | `displayText` |
| `spectrum` | `display`, the analyzer | `displayText` |
| `listText` | `list` | `displayText` |
| `listPlayingText` | `list`, the current track | `listText` mixed with `lamp` |
| `selectionText` | `selection` | Black or white |
| `lampGlow` | Halo around lit lamps | `lamp` |

Text and marks take one color, except `titlebarText`, which can take three because inactive windows use a darker shade, and `spectrum`, which can take a list from the top of the bars to the bottom.

## Artwork

Each entry in `art` maps a part to an image, to an object with options, or to `"none"` to draw nothing there.

Images can be SVG, PNG, JPEG, WebP or GIF, up to 16 MB, 16384 pixels per side and 67 million pixels each, and up to 1000 per skin. Paths are relative to the skin folder and use letters, numbers, spaces, `_`, `-`, `.` and `/`. Images must be self-contained, with no scripts, web links or external fonts. Convert text in an SVG to paths.

Save pictures as WebP, never PNG. A detailed skin takes 10 to 20 MB as PNG and 2 to 4 MB as WebP, and looks the same. Keep the PNG files outside the skin folder, and convert each one like this:

```sh
cwebp -q 92 -alpha_q 100 -sharp_yuv -m 6 walnut.png -o art/walnut.webp
```

For small icons, lettering and flat colors use `cwebp -lossless -m 6` instead, which is exact and often smaller. `brew install webp` installs `cwebp`. Without it, Pillow writes the same files with `image.save("art/walnut.webp", quality=92, method=6)` or `lossless=True`. WebP stops at 16383 pixels per side.

| Option | Meaning |
| --- | --- |
| `image` | Path to the file |
| `slice` | `[top, right, bottom, left]` in image pixels. These edges keep their size while the middle stretches. Use it for frames and for anything that changes width |
| `tile` | `true` repeats the image. Use it for textures |
| `fill` | `true` covers the part without stretching, by cutting off what sticks out. Use it for photos behind windows |
| `whole` | `true` keeps a scroll handle at the proportions of its image. Otherwise its length shows how much of the list is visible |
| `tint` | `true` paints the image in the color the player uses for that icon, so one picture works in every state. For icons, stars and menu icons |
| `scale` | Image pixels per player unit for `slice` and `tile`. Use `2` for artwork drawn at double size. The default is `1` |

[Motion](#motion) lists the options for animation. Without `slice`, `tile` or `fill`, the image stretches to fill the part, so draw it with the same proportions as the part.

### Names

Every button can have its own design. A family name such as `transport` covers every part of that kind, and the player draws its own icon or label on top. A full name such as `transport.play` covers one part and replaces its icon as well. The full name wins if both are set.

Add a state to either: `:pressed` while held down, `:on` while active, `:disabled`, or `:hover` under the pointer. Rows also have `:selected`, `:playing` and `:alternate`, which is every other row. The first one that applies is used, in the order pressed, on, disabled, selected, playing, hover, alternate. A part without a pressed image moves down slightly when clicked.

Sizes below are width x height in player units at the smallest player width, which is 425. The origin is the top left of the window. `W` and `H` are the window's width and height. People can widen every window.

#### Windows

| Name | Size | Position and notes |
| --- | --- | --- |
| `player` | W x 194.5 | 0, 0. The whole main window. Also removes the `shelf`, `hood`, `casing` and grip. The title bar and menu are drawn over the top 42 units |
| `drawer` | W-20.5 x 154 | 10, 180. Configuration drawer. The top 14.5 units are behind the player. Also removes the inner panel |
| `drawerPanel` | 391 x 132 | Centered, y 180. Panel behind the drawer controls |
| `tab` | 79 to 115 x 17 | y 312. Drawer tabs: `tab.equalizer`, `tab.options`, `tab.themes`. `:on` is the open tab |
| `equalizer` | 384 x 114 | (W-384)/2, 195. Equalizer tab. Replaces the panel, scales and labels behind the controls, so draw them. Inside it, the preamp is centered at x 106 and the ten bands at 168.5 + 21.5 for each, from 70 Hz to 16K. Their grooves run from y 3 to 96.5, with 0 dB at y 50 and 12 dB at 35 above and below. The labels are at y 98 to 110. Balance is centered at x 47, y 19.5, with L and R above its ends |
| `themesPanel` | 372 x 108 | (W-384)/2 + 6, 195.5. Color Themes tab. The list inside it starts at 6, 5 and is 247.5 x 97 with its scroll bar |
| `window` | W x H | `window.playlist`, `window.library`, `window.video`, `window.visualizer`, `window.dialog`, `window.notification`. Background of the other windows. Use `slice` or `tile` |
| `windowshade` | W x 30 | `windowshade.player`, `windowshade.playlist` |
| `titlebar` | W x 21.5 | 0, 0. `titlebar.player`, `titlebar.playlist`, `titlebar.library`, `titlebar.video`, `titlebar.dialog`. A full name also removes the title text. `:on` is the active window |
| `menubar` | W x 20.5 | 0, 21.5 |
| `list` | varies | Rows area: `list.playlist`, `list.player`, `list.library`, `list.sidebar`, `list.browser`, `list.dialog`. Use `tile` or a plain gradient. Lines in the sidebar are 20 apart, in the library, browser and dialogs 19 and in the playlist 16 |
| `casing` | window | Rounded shading around window edges |
| `grip` | 20.5 x 20.5 | Resize lines in the lower right corner |
| `popup` | varies | Panel of suggestions under a search field. Use `slice` |
| `screen` | varies | The black area behind a video |

#### Main display and sliders

| Name | Size | Position and notes |
| --- | --- | --- |
| `display` | W-61 x 77 | 7, 47. Frame and glass. The clock, badges, analyzer and title are drawn on top. The title strip starts at y 97 |
| `clock` | 78 x 26 | 40, 63.5. The time. `status` is the small mark beside it, with `status.playing`, `.paused`, `.stopped` and `.loading` |
| `badge` | varies | `badge.kbps`, `badge.khz`, `badge.channels`, `badge.eq`, `badge.repeat`, `badge.shuffle`. `:on` is lit |
| `title` | W-78 x 20.5 | 18, 97. The song title. Artwork replaces it, so draw the words with code |
| `spectrum` | 89 x 30 | W-168, 61. The analyzer, everywhere it appears. `spectrumGrid` is the scale behind it |
| `miniDisplay` | varies x 20.5 to 26.5 | Use `slice`. `miniDisplay.search`, `.field`, `.footer`, `.fade`, `.scaling` and `.windowshade` |
| `groove` | varies | `groove.seek` W-124 x 9.1 at 10, 134.2. `groove.volume` 97.6 x 8.15 at 221.8, 175.7. `groove.balance` 80.5 x 7. `groove.band` 12.5 x 93.5, upright. A full name also removes the `progress` fill |
| `thumb` | varies | `thumb.seek` 39.5 x 12. `thumb.volume` 20.5 x 10.1. `thumb.balance` 20.5 x 11.5. `thumb.band` 11.15 x 22.55, upright |
| `dimple` | 3.5 to 11, square | Seven dots above the volume slider |

#### Buttons

| Name | Size | Position and notes |
| --- | --- | --- |
| `transport` | 35 x 35 | `transport.play`, `transport.pause`, `transport.stop` centered at x 59, 95, 131, y 170. `transport.previous` and `transport.next` are 31 x 31, centered at 23.7 and 166.3, y 168. Family artwork on those two leans inward, and so does `draw("transport")`. Use the full names to keep them straight. `:on` is the current state. In windowshade mode they are 19 to 24 units |
| `key` | varies | `key.mute` 21.5 x 21.5 at 195, 165. `key.video` and `key.config` 31.9 x 11.5. `key.eq` 30 x 16.7. `key.autoEQ` 44.5 x 16.7. `key.presets` 65 x 16.7. `key.crossfade` 26.5 x 18. `key.fadeDown` and `key.fadeUp` 12 x 17.65. `key` also covers the switches on the Options tab |
| `flap` | 44.5 x 15 to 18 | `flap.video`, `flap.config`. Bumps behind those two keys |
| `panelKey` | 26.5 x 20.5 | `panelKey.repeat` at W-49, 67. `panelKey.shuffle` at W-49, 94.5 |
| `hood` | 42 x 17 | Ridge around Repeat and Shuffle |
| `cap` | 23 to 26.5 x 15.5 | `cap.open` at W-103.5, 130.5. `cap.playlist` at W-72, 130.5. `cap.library` at W-41, 130.5. `cap` also covers the wide footer buttons, so use `slice` |
| Footer buttons | 37 to 128.5 x 16.4 | Playlist: `cap.add`, `cap.remove`, `cap.select`, `cap.misc`, `cap.manage`. Library: `cap.libraryMenu`, `cap.play`, `cap.enqueue`, `cap.bookmark`, `cap.edit`, `cap.reload`, `cap.remove`, `cap.filter`. Dialogs: `cap.accept`, `cap.cancel`, `cap.go`, `cap.parent`, `cap.home`, `cap.newFolder`, `cap.find` (Find Art and Details), `cap.rule` (the choices in a smart list) and `cap.link`. Video: `cap.play`, `cap.pause`, `cap.normalVideo`, `cap.doubleVideo`, `cap.fullscreen`, `cap.external`. These replace the words too, so draw them as paths |
| Options switches | 39.5 x 19 | `key.top`, `key.ticker`, `key.hotkeys`, `key.time`, each with `:on`. `cap.scale0` to `cap.scale3` are the size buttons, 69 x 18.4 |
| `windowKey` | 13 x 13 | `windowKey.menu`, `windowKey.minimize`, `windowKey.shade`, `windowKey.close` |
| `scrollKey` | 17 x 17 | `scrollKey.up`, `scrollKey.down`, `scrollKey.left`, `scrollKey.right`, and `scrollKey.thumb`, which changes length in both directions. `scrollKey.thumbAcross` is the sideways one. `scrollTrack` is the strip behind them |
| Color Themes tab | 15 x 18 and 62.5 x 18 | `key.themePrevious`, `key.themeNext` and `panelKey.themeSwitch` |
| `lamp` | 8.65 x 8.65 | `lamp` is unlit and `lamp:on` is lit |
| `logo` | 18.7 x 20.05 | W-36, 164.9. Lightning bolt |

#### One play button

`transport.playPause` does the work of Play, Pause and Stop. A click plays or pauses, and holding it for half a second stops. Use it when the thing you draw has a single play button, or when someone asks for one.

- With a layout, place `transport.playPause` and leave out `transport.play`, `transport.pause` and `transport.stop`. A `button.<name>` with the action `playPause` works the same way.
- Without a layout, set `"onePlayButton": true`. The button is 35 x 35 and centered at x 95, y 170, with nothing at x 59 and 131.

`:on` is while a song plays or loads. Draw the play symbol in `transport.playPause` and the pause symbol in `transport.playPause:on`, or one picture with both symbols. With only `transport` artwork the player switches between `icon.play` and `icon.pause` itself.

#### Icons and words

`icon.<name>` changes only the symbol and keeps the button under it. Draw icons in a square with the symbol filling most of it. They are 8 to 16 units.

| Where | Names after `icon.` |
| --- | --- |
| Player | `previous`, `play`, `pause`, `stop`, `next`, `back`, `forward`, `mute` (`:on` is muted), `repeat`, `repeatOne`, `shuffle`, `open`, `playlist`, `library`, `video`, `config`. In a layout also `eq`, `autoEQ` and `presets` |
| Windows and scroll bars | `menu`, `minimize`, `shade`, `close`, `up`, `down`, `left`, `right`, `thumb` |
| Drawer | `crossfade`, `fadeDown`, `fadeUp`, `top`, `ticker`, `hotkeys`, `time`, `themePrevious`, `themeNext` |
| Footers and dialogs | `add`, `remove`, `select`, `misc`, `manage`, `menuButton`, `libraryMenu`, `enqueue`, `bookmark`, `edit`, `reload`, `filter`, `accept`, `cancel`, `go`, `parent`, `home`, `newFolder`, `normalVideo`, `doubleVideo`, `fullscreen`, `external` |
| Lists | `search`, `clear`, `added`, `clip`, `fold`, `unfold`, `folder`, `file`, `sortUp`, `sortDown` |

`label.<name>` is a piece of text printed on a window: `video` and `config` (the VIDEO/VIS and CONFIG labels), `top`, `ticker`, `hotkeys`, `time`, `themes`, `empty` (a list with nothing in it), `search`, `field`, `details`, `status`, `message`, `column`, `title`, `artist` and `album`. Artwork for a full name replaces the words, and `"none"` removes them. Words typed into a field and the text of a message follow `displayText` and `listText`, and can’t be drawn.

#### Lists and library

| Name | Notes |
| --- | --- |
| `row` | Background of a line in a list: `row.playlist`, `row.player` (the list in the main window), `row.library`, `row.sidebar`, `row.browser` (artists and albums), `row.dialog`, `row.suggestion`, `row.themes`. Pictures go behind the words. With `row:selected` alone, only the selected row changes. See [Song rows](#song-rows) to rearrange what is inside |
| `header`, `headerCell` | Strip of column headings, and one heading: `header.library`, `header.browser`, `header.dialog` and `headerCell.library`. `:on` is the sorted column |
| `star` | One star of a rating. `:on` is lit |
| `cover` | A picture is drawn over the album cover as its frame. A script replaces the cover, so call `g.cover(0, 0, s.width, s.height)` first. `cover.empty` stands in when there is no cover |
| `details` | Panel with the selected song under the library |
| `listFrame`, `dropLine`, `treeLine` | Outline of a list, the line where dragged songs will land, and the dotted lines in the library sections |
| `segment`, `segmentLine`, `searchLip` | Songs and Videos in the search field, the line beside them, and the metal edge above |

#### Menu parts

| Name | Notes |
| --- | --- |
| `menu` | Panel of an open menu. Transparent areas shape it. Use `slice` |
| `menuRow` | Every item, with `:hover`, `:on` (checked) and `:disabled`. Pictures go behind the words |
| `menuItem` | The highlight under the pointer, drawn over `menuRow` |
| `menuIcon.<command>` | An icon in the left margin, 12 x 12. See [Menus](#menus) for the commands |
| `menuTitle` | An open heading in the menu strip. `menuTitle.file`, `.play`, `.options`, `.view`, `.help`, `.playlist` and `.sort` replace the word as well, whether open or not |
| `menuLine`, `menuCheck`, `menuArrow` | Separator, check mark and submenu arrow |

#### Fittings

| Name | Notes |
| --- | --- |
| `tray` | Raised tray around the footer buttons and the OPEN, PL and ML buttons, W-dependent x 30. Use `slice` |
| `capSocket` | Dark well around each `cap` |
| `socket` | Recess behind the drawer and other keys |
| `trim` | Rails in title bars and footers |
| `shelf` | W-162 x 38 at 162, 156.5. Raised panel behind the volume slider |

When artwork covers a window, set the fittings that no longer suit it to `"none"`.

## Layout

A layout turns a window into one picture of any shape, with the controls wherever the picture needs them. Transparent areas become see-through and let clicks pass. `layout` is for the main window. `windows` holds the others, and any window without a layout keeps the standard arrangement.

```json
"layout": {
  "size": [495, 292],
  "resize": "both",
  "min": [400, 240],
  "drawer": 90,
  "parts": {
    "transport.play": [217, 36, 15, 15],
    "windowKey.close": { "frame": [470, 10, 10, 10], "anchor": "right" },
    "seek": { "frame": [194, 159, 106, 8], "thumb": [17, 8], "anchor": "left right" },
    "picture.gear": [20, 20, 40, 40],
    "button.party": { "frame": [20, 70, 50, 20], "action": "shuffle", "on": "shuffle", "label": "PARTY" },
    "text.artist": { "frame": [80, 72, 200, 14], "text": "{artist}", "size": 11 },
    "equalizer": { "frame": [59, 300, 300, 70], "labels": true }
  }
},
"windows": {
  "playlist": { "size": [320, 240], "resize": "both", "parts": { "list": { "frame": [10, 20, 300, 180], "anchor": "left right top bottom" } } },
  "dialog": { "frame": [30, 12, 12, 12] }
}
```

| Setting | Meaning |
| --- | --- |
| `size` | Width and height in player units, from 60 x 14 to 1600 x 1200. Draw the artwork with the same proportions, at 4 times the size for a picture |
| `scale` | Multiplies every number in the layout. Use it to place parts in the pixels of your picture |
| `resize` | `"both"`, `"width"` or `"height"`. `min` and `max` are `[width, height]`. The player remembers the size people choose |
| `drawer` | Main window only. While it is open, `player` is drawn that much taller, and the condition is `drawer`. Extra height that opens and closes with `key.config` or the `drawer` action. Place its parts below `size` |
| `parts` | Up to 800. Each is `[x, y, width, height]`, or an object with that as `frame` plus options. A part may reach past the edge of the window, which cuts it off |

The windows are `playlist`, `library`, `video`, `visualizer`, `windowshade`, `dialog` and `notification`. Their backgrounds are the art names `window.playlist` and so on, `player` for the main window and `windowshade.player` for the windowshade. To keep a standard window and put your own shape around it, give it only `"frame": [top, right, bottom, left]` under `windows`, where the main window is `player`. Then draw `frame.playlist`, `frame.player` and so on, or `frame` for all. It is drawn behind the window at its full size with the margins, which for `player` includes the open drawer. Dialogs hold a different number of fields each time, so they take a frame and not a layout.

### Parts

| Part | Options and notes |
| --- | --- |
| `transport.*`, `key.*`, `panelKey.*`, `cap.*`, `windowKey.*`, `logo` | Buttons, named as in [Buttons](#buttons), except the crossfade keys and the Options switches. They work in every window. `key.back` and `key.forward` move 5 seconds. `key.search` is a magnifier that opens the library ready to search for music. The playlist, library and video windows also take their own footer buttons |
| `button.<name>` | Your own button. `action`, `label`, and `on`, a condition that lights it. Draw it as `button.<name>` with `:pressed`, `:on` and `:hover`. Without artwork it is an invisible button over the picture |
| `picture.<name>` | Your own picture, drawn as `picture.<name>`. It sits behind the controls unless `layer` says otherwise |
| `text.<name>` | `text` with any of `{title}`, `{artist}`, `{song}`, `{album}`, `{year}`, `{genre}`, `{elapsed}`, `{remaining}`, `{duration}`, `{kbps}`, `{khz}`, `{volume}`, `{index}`, `{count}`, `{items}`, `{selected}`, `{total}`, `{status}`, `{message}`, `{lyric}`, `{nextLyric}` and `{previousLyric}`. `scroll: true` moves a line that is too long |
| `canvas.<name>` | An area that the skin's [script](#scripts) draws |
| `seek`, `volume`, `balance` | Sliders. `thumb` is `[width, height]`, `track` is the thickness of the groove, `vertical: true` stands them up, and `style: "knob"` makes a round knob. A knob is only `thumb.volume` or the like, drawn at the size of the part and turned by the player, so put a dial that stays still in a `picture` or `canvas` behind it |
| `equalizer`, `preamp`, `band.0` to `band.10` | All ten sliders side by side, the preamp, or one slider at a time. `band.0` is the preamp. `labels: true` adds frequencies in the 8 units below `equalizer` |
| `curve` | Line through the equalizer settings |
| `spectrum` | Analyzer. `style` is `bars`, `wave`, `dots` or `fan`. Without it, people choose by clicking. `color` draws it in one color instead of the skin's `spectrum` colors |
| `title`, `clock` | Song title and play time |
| `list` | Rows of the main window's playlist, the playlist or the library. `row` is the row height, `scrollbar` its width and `arrows: false` removes its arrows. The library's list includes its column headings |
| `sidebar`, `search`, `screen` | Library sections, library search field, and the video picture |
| `cover`, `stars` | Cover of the current song, and its rating, which people can click. YouTube, Apple Music and podcast songs have covers too |
| `video` | The playing video, in any window. It fills the part and cuts off what sticks out. Songs without a video, which includes most songs on YouTube, show their cover instead. A skin with this part no longer opens the separate video window by itself |
| `visualizer` | The skin's own Metal [visualizer](#visualizers), in any window. `shader` is the `name` of the one to show, or else the first |
| `resize` | A corner to drag. Without it, the lower right corner works |

Options for every part:

| Option | Meaning |
| --- | --- |
| `anchor` | Edges the part follows when the window changes size: `left`, `right`, `top`, `bottom` or `center`. Two opposite edges stretch it |
| `layer` | Drawing order from -100 to 100. Controls are 0 and pictures are -1 |
| `when` | Show only while a condition is true. `!` reverses it, and a list needs all of them |
| `opacity` | 0 to 1 |
| `radius`, `shape` | Cuts the part to rounded corners, to `"circle"`, or to the `d` of an SVG path measured from the part's upper left corner |
| `angle`, `spin` | Degrees it is turned, and degrees it turns per second |
| `follow` with `turn`, `move`, `grow` | Moves it with a value, as in [Motion](#motion) |
| `while` | `"playing"` stops `spin` when the music stops |
| `pivot` | `[x, y]` in the part that it turns and grows around. The middle without it |
| `reverse` | `true` makes a slider run from right to left, or from top to bottom |
| `color`, `font`, `size`, `align` | For text, titles and clocks. `font` is a name from [Fonts](#fonts) |

Conditions for `when` and `on`: `playing`, `paused`, `stopped`, `loading`, `stereo`, `mono`, `shuffle`, `repeat`, `repeatOne`, `muted`, `eq`, `autoEQ`, `drawer`, `video`, `playlist`, `library`, `remaining`, `onTop`, `active`, `appleMusic` (an Apple Music song is streaming), `hasVideo` (the song has a video to show), `lyrics` (lyrics are switched on), `hasLyrics` (this song has some).

Actions: `previous`, `play`, `pause`, `stop`, `playPause`, `next`, `back`, `forward`, `shuffle`, `repeat`, `mute`, `open`, `folder`, `url`, `savePlaylist`, `loadPlaylist`, `playlist`, `library`, `video`, `drawer`, `shade`, `minimize`, `close`, `quit`, `menu`, `menuFile`, `menuPlay`, `menuOptions`, `menuView`, `menuHelp`, `menuPlaylist`, `menuSort`, `playlistAdd`, `playlistRemove`, `playlistSelect`, `playlistMisc`, `playlistManage`, `time`, `onTop`, `eq`, `autoEQ`, `presets`, `stopAfter`, `jump`, `jumpTime`, `bookmark`, `info`, `about`, `search`, `searchAppleMusic`, `lyrics`, `lyricsEarlier`, `lyricsLater`, `visualization`, `nextScene`, `skins`, `none`.

`search` opens the library ready to search YouTube, and `searchAppleMusic` does the same for Apple Music. They work from a button of any shape in any window. For a ready-made one use `"key.search": [x, y, width, height]`. A script can search for certain words with `player.search`. Give a skin with a search button one of each:

```json
"button.youtube": { "frame": [20, 60, 60, 18], "action": "search", "label": "YouTube" },
"button.appleMusic": { "frame": [84, 60, 60, 18], "action": "searchAppleMusic", "label": "Apple Music" }
```

Apple Music songs play at the Mac's volume and without samples, so the volume, mute, balance and equalizer controls do nothing and the visualizers rest. Use the `appleMusic` condition to show something else in their place. `searchAppleMusic` and `appleMusic` need the Mac app. The web player can't open a layout that uses them.

### Lyrics

People switch lyrics on with the `lyrics` action or by clicking the song title, which then shows them. A skin that has its own place for them keeps the title in the title.

```json
"text.now": { "frame": [40, 200, 300, 18], "text": "{lyric}", "align": "center", "when": "hasLyrics" },
"text.next": { "frame": [40, 220, 300, 14], "text": "{nextLyric}", "align": "center", "opacity": 0.5, "when": "hasLyrics" },
"button.earlier": { "frame": [40, 240, 60, 16], "action": "lyricsEarlier", "label": "Earlier" }
```

`lyricsEarlier` and `lyricsLater` move the lyrics of this song by a quarter of a second, and the player remembers it. Scripts see every line ahead of time in `player.lyrics`, so they can scroll them, show several or bring the next one in early.

These options work on every part, so a record can turn with the video in its label and a tonearm can follow the song:

```json
"picture.record": { "frame": [20, 20, 280, 280], "spin": 200, "while": "playing", "layer": 1 },
"video": { "frame": [110, 110, 100, 100], "shape": "circle", "spin": 200, "while": "playing", "layer": 2 },
"picture.arm": { "frame": [285, 20, 60, 230], "pivot": [42, 24], "follow": "seek", "turn": [4, 24], "layer": 3 },
"visualizer": { "frame": [320, 30, 120, 80], "radius": 10 }
```

A turned control is clicked where it is drawn. Sliders and equalizer bands are dragged along their unturned direction, so make turned ones with a canvas and [pointer events](#pointer).

Draw the panels, screens and slider slots into the picture. Then set `groove.seek` and others to `"none"` if the picture already shows them. People can drag the window by anything that is not a control. Include a close button and a way to the menu.

## Song rows

`rows` turns each song into a small layout, with the same parts and options as a window. `playlist` is the playlist window, `library` the library and `player` the `list` part of the main window.

```json
"rows": {
  "playlist": {
    "size": [400, 44],
    "parts": {
      "cover": [6, 5, 34, 34],
      "text.title": { "frame": [50, 6, 280, 16], "text": "{title}", "size": 13, "anchor": "left right" },
      "text.artist": { "frame": [50, 23, 200, 14], "text": "{artist}", "size": 11, "opacity": 0.7 },
      "text.time": { "frame": [340, 14, 50, 16], "text": "{duration}", "align": "right", "anchor": "right" },
      "canvas.bars": { "frame": [300, 12, 30, 20], "anchor": "right", "when": "current" },
      "button.remove": { "frame": [372, 12, 20, 20], "anchor": "right", "action": "removeRow", "when": "hovered" }
    }
  }
}
```

For taller rows with the usual words and columns, write only `"library": { "height": 28 }`.

The height of `size` is the height of every row, from 14 to 200. A list shows whole rows only. The width only matters for `anchor`: rows stretch to the width of the list, so anchor what belongs on the right.

- **Parts:** `cover`, `stars`, `text.<name>`, `picture.<name>`, `button.<name>` and `canvas.<name>`.
- **Text:** `{title}`, `{artist}`, `{song}`, `{album}`, `{year}`, `{genre}`, `{number}`, `{duration}`, `{plays}` and `{location}` are about that song. Text without a `color` follows `listText`, `listPlayingText` and `selectionText`.
- **Conditions:** `selected`, `current` (the current song), `hovered` and `alternate`, as well as the usual ones.
- **Actions:** `playRow`, `enqueueRow`, `removeRow`, `bookmarkRow` and `infoRow`, as well as the usual ones.

The player still handles selecting, dragging, double-clicking and scrolling. `row.playlist` and the others draw the background behind these parts.

## Menus

```json
"menu": { "row": 28, "separator": 12, "edge": 8, "text": 34, "width": 180 }
```

`row` and `separator` are heights, `edge` is the margin around the items, `text` is where the words start and `width` is the smallest width. Make room for `menuIcon` pictures by keeping `text` above 20. The typeface is the `menu` [font](#fonts).

Without `menuRow` or `menuItem`, the items are plain words with a flat highlight. Give them the material of the skin's own buttons instead, such as keys, labels, tickets or lit glass. This turns every item into a raised key that lights up under the pointer:

```js
draw("menuRow", (g, s) => {
  const w = s.width - 4, h = s.height - 4;
  g.shadow("#000000", 2, 0, 1, 0.6);
  g.color(s.hover ? "selection" : "menu").round(2, 2, w, h, 5);
  g.shadow();
  g.gradient(["#FFFFFF", "#808080", "#000000"], 0, 2, 0, 2 + h).alpha(s.disabled ? 0.1 : 0.3).round(2, 2, w, h, 5);
  g.alpha(1);
  g.content();
});
```

`g.content()` keeps the words, shortcut, check mark, icon and submenu arrow. Leave it out to draw them yourself from `s.text`, `s.shortcut`, `s.on`, `s.command` and `s.submenu`. `s.index` counts the items from 0, for a different look on each one. With pictures instead of code, use `menuRow`, `menuRow:hover`, `menuRow:on` and `menuRow:disabled` with `slice`, since menus have different widths. On a checked item `:on` wins over `:hover`, so draw the highlight as `menuItem` if the skin has a `menuRow:on` picture.

`draw("menuIcon", …)` draws all of them, with the command in `s.id`. These are the commands:

- **Files:** `open`, `folder`, `url`, `load`, `save`, `saveWeb`, `addFiles`, `addFolder`, `addURL`, `close`, `quit`, `hide`
- **Playing:** `play`, `pause`, `stop`, `next`, `previous`, `back`, `forward`, `shuffle`, `all`, `one`, `mute`, `after`, `manual`, `jump`, `jumpTime`, `bookmarkCurrent`, `bookmarks`, `evenVolume`
- **Windows:** `playlist`, `library`, `video`, `config`, `shade`, `top`, `time`, `ticker`, `hotkeys`, `arrange`, `notifications`, `fullscreen`, `milkdrop`, `nextScene`, `skinScene`, `classic`, `vis0` to `vis2`, `analyzerColors`, `thinBands`, `peaks`, `barFall`, `peakFall`, `scopeStyle`, `scene`, `scale0` to `scale3`
- **Songs:** `enqueue`, `info`, `details`, `bookmark`, `edit`, `delete`, `crop`, `clear`, `selectAll`, `invert`, `none`, `reverse`, `random`, `sortTitle`, `sortFile`, `sortPath`, `copyURL`, `reveal`, `stars`, `addTo`
- **Library:** `newPlaylist`, `newSmart`, `newPodcast`, `watchFolder`, `rescan`, `updatePodcasts`, `browsing`, `column`, `navPlay`, `navEnqueue`, `navRename`, `navDelete`
- **Rest:** `skin`, `importSkin`, `pickPart`, `skinSounds`, `skinsFolder`, `preset`, `saveEQ`, `loadEQF`, `saveEQF`, `search`, `searchAppleMusic`, `help`, `guide`, `about`

Items that open a submenu use their title in lowercase without spaces, such as `skins`, `visualization`, `scaling`, `add`, `select`, `sort`, `manage` and `equalizerpresets`. Give the rest a plain mark or nothing.

## New song notification

The card that appears when a song starts while another app is in front. Restyle it with `window.notification`, `cover`, `label.title`, `label.artist` and `label.album`, or give it a layout:

```json
"windows": {
  "notification": {
    "size": [320, 90], "seconds": 5, "corner": "top right", "enter": "slide",
    "parts": {
      "cover": [10, 10, 70, 70],
      "text.title": { "frame": [92, 18, 180, 20], "text": "{title}", "size": 16, "scroll": true },
      "text.artist": { "frame": [92, 42, 180, 16], "text": "{artist}" },
      "button.next": { "frame": [284, 34, 24, 24], "action": "next" }
    }
  }
}
```

`seconds` is how long it stays, from 1 to 30. `corner` is `top` or `bottom` with `left`, `center` or `right`. `enter` is `fade`, or `slide` to move in from the nearest edge of the screen and back out. Transparent artwork shapes it. A click anywhere but a button brings the player forward. Scripts can use `player.on("notification", …)`.

## Motion

Any entry in `art` can move. GIF, animated PNG and animated WebP files play by themselves. The parts of a layout, such as `cover`, `video`, `text.<name>` and buttons, take `spin`, `follow`, `turn`, `move`, `grow` and `while` as [options](#parts) of their own.

```json
"picture.reel": { "image": "art/reel.svg", "spin": 90, "while": "playing" },
"picture.needle": { "image": "art/needle.svg", "follow": "level", "turn": [-45, 45] },
"groove.volume": { "image": "art/volume.webp", "frames": 28, "follow": "volume" }
```

| Option | Meaning |
| --- | --- |
| `frames` | The image holds this many equal frames, from top to bottom. `direction: "across"` reads them from left to right |
| `fps` | Frames per second, up to 40. The default is 12 |
| `loop` | `false` plays once |
| `spin` | Degrees per second. Negative numbers turn left |
| `follow` | Follow a value instead of time: `volume`, `seek`, `balance`, `offcenter`, `band`, `level`, `bass`, `mid` or `treble`. With `frames`, it chooses the frame |
| `turn`, `move`, `grow` | With `follow`. `turn` is `[degrees at 0, degrees at 1]`, `move` is the `[x, y]` distance at 1, and `grow` is `[size at 0, size at 1]` |
| `while` | `"playing"` stops the motion when the music stops |
| `smooth` | `false` keeps pixel art sharp |

## Fonts

```json
"fonts": {
  "text": "art/Body.ttf",
  "clock": { "file": "art/Digits.otf", "scale": 1.2 },
  "pixel": { "image": "art/letters.webp", "characters": ["ABCDEFGHIJ", "0123456789 :-"], "cell": [5, 6], "spacing": 1 }
}
```

The names `text`, `list`, `menu`, `buttons`, `title`, `clock` and `display` change that kind of text everywhere. `title` is the song title, `display` the small texts on displays, and `text` everything else, including fields. `list`, `menu` and `buttons` use `text` if they are left out. Any other name is for the `font` option of a part. A font is a TTF or OTF file, or a picture of letters in equal cells. `widths` gives single letters another width, `height` fixes the drawn height, and `tint: true` colors the picture like normal text. Picture fonts work for `title`, `clock`, `display` and `text.<name>` parts.

## Sounds

```json
"sounds": { "click": "art/click.wav", "transport.play": "art/clunk.wav", "start": "art/hello.mp3" }
```

Name a sound after any button, or `click`, `hover`, `menu`, `start` or `track`. Add `:hover` to a button name for the pointer. Use WAV, AIFF, MP3 or M4A. Sounds follow the volume and Mute. People can turn them off under **Options → Skins → Skin Sounds**.

## Scripts

`"script": "skin.js"` adds JavaScript that can move the skin's parts, draw its own visualizers and answer clicks.

```js
draw("canvas.bars", (g, width, height, time) => {
  g.gradient(["#FF6600", "#FFCC00"], 0, height, 0, 0);
  player.levels.forEach((v, i) => g.rect(i * width / 20, height - v * height, width / 20 - 1, v * height));
});
player.on("click", "button.party", () => part("picture.ball").show());
player.on("track", () => part("text.hello").text("Now: " + player.title));
every(2, () => part("picture.eye").frame(Math.round(Math.random())));
```

| Name | Use |
| --- | --- |
| `draw(part, function)` | Draws a part of the player. See [below](#draw-any-part) |
| `player` | Reads `status`, `title`, `artist`, `song`, `position`, `duration`, `volume`, `balance`, `muted`, `appleMusic` (an Apple Music song is streaming), `hasVideo`, `lyric` (the line being sung), `lyrics` (all of them as `{ time, text }`, with `time` in seconds like `position`), `lyricsOffset`, `shuffle`, `repeat` (0 off, 1 playlist, 2 one song), `eq`, `gains`, `index`, `count`, `tracks`, `levels` and `peaks` (20 bands from 0 to 1), `wave`, `bass`, `mid`, `treble` and `level` |
| `player.seek(s)`, `setVolume(0 to 100)`, `setBalance(-1 to 1)`, `setGain(band, dB)`, `playTrack(index)`, `setLyricsOffset(seconds)`, `message(text)` | Controls playback. Positive seconds show lyrics earlier |
| `player.search(text, where)` | Opens the library and searches `"youtube"`, or `"appleMusic"`. Without a text it waits for one. Only while answering a click |
| `player.do(action)` | Runs an action from the list above. Actions that open, save or close something only work while answering a click |
| `player.on(event, function)` | Events are `start`, `track`, `status`, `notification` and `tick`. For `click`, name the part: `player.on("click", "button.party", …)`. See also [Pointer](#pointer) |
| `part(name, window)` | Positions are in the window, not relative. `show()`, `hide()`, `move(x, y)`, `resize(w, h)`, `text(…)`, `opacity(…)`, `turn(degrees)`, `scale(n)`, `frame(n)`, or `set({…})`. The window is `"player"` unless named. `box` is where it is now: `x`, `y`, `width`, `height`, `opacity`, `turn` and `scale` |
| `part(name).animate({…}, seconds, easing, function)` | Moves any of `x`, `y`, `width`, `height`, `opacity`, `turn` and `scale` to new values, then calls the function. Easings are `linear`, `in`, `out`, `inOut`, `back`, `elastic` and `bounce`, or a function of 0 to 1 |
| `draw("canvas.<name>", function)` | Draws a canvas about 30 times a second. The function gets `(g, width, height, time, s)`. In a song row, `s` describes the song |
| `measure(text, size, font)` | Width of a text |
| `after(seconds, function)`, `every(seconds, function)`, `cancel(id)`, `sound(name)`, `log(…)` | Timers, sounds and messages for the preview command |

### Pointer

A canvas can be pressed, dragged and scrolled. Put an empty one over anything to make it a control.

```js
let start = 0;
player.on("press", "canvas.record", () => { start = player.position; });
player.on("drag", "canvas.record", (x, y, dx, dy) => { start += dx / 10; player.seek(start); });
player.on("click", "canvas.record", (name, x, y) => part("picture.arm").animate({ turn: 12 }, 0.4, "back"));
```

The events are `press`, `drag`, `release`, `move`, `leave` and `wheel`. The function gets `(x, y, dx, dy)` in the canvas, where `dx` and `dy` are how far it moved, or scrolled for `wheel`. `click` gets `(name, x, y)`. A canvas without `press`, `drag` or `release` still moves the window when dragged.

### Draw any part

`draw` also takes any name from [Names](#names), without a state, or a list of names. The function gets the pen `g` and the state `s`, and draws in a box from 0, 0 to `s.width`, `s.height`.

```js
draw("transport", (g, s) => {
  const r = s.width / 2 - 1;
  g.shadow("#000000", 3, 0, 1, 0.5);
  g.radial(s.pressed ? ["#333333", "#111111"] : ["#666666", "#222222"], r, r * 0.6, r * 1.4).circle(r + 1, r + 1, r);
  g.shadow();
  g.color(s.on ? "lamp" : "#FFFFFF");
  if (s.id === "play") g.shape("M8 5v14l11-7z", { x: r - 11, y: r - 11 });
  else g.content();
});
draw("row.playlist", (g, s) => {
  if (s.selected) g.color("selection").round(2, 1, s.width - 4, s.height - 2, 6);
  g.content();
});
draw("thumb.volume", (g, s) => g.color(s.value > 0.8 ? "#FF3300" : "#33FF66").round(0, 0, s.width, s.height, 3));
```

**The drawing replaces everything in the part, including its icon and words.** Call `g.content()` to keep the player's icon and words. They always go on top of the drawing, wherever you call it, and `clip`, `shadow` and the like do not change them. A full name wins over its family. `draw("*", …)` draws every part that has no artwork or function of its own.

| In `s` | Meaning |
| --- | --- |
| `width`, `height`, `name`, `id` | Size, full name such as `transport.play`, and the part after the dot |
| `pressed`, `on`, `disabled`, `hover`, `selected`, `playing`, `alternate` | True or false. An open `menuTitle` is `pressed` |
| `time` | Seconds since the skin was loaded, for motion. Reading it, or anything of `player`, redraws the part about 30 times a second. Parts that read neither are only redrawn when their state changes |
| `ink` | The color the player would use for the icon or words |
| `text` | The words in the part: buttons, labels, tabs, badges, headings, titles, clock, `miniDisplay.footer`, `.scaling` and `.fade`, and rows that are not songs |
| `title` | `scroll` is true when people want long titles to move |
| `value` | 0 to 1, for `groove` and `thumb` |
| Songs in `row.playlist`, `row.player`, `row.library` | `title`, `artist`, `song`, `album`, `year`, `genre`, `duration` (text), `seconds`, `rating`, `index`, and `cover`, which is true if there is one. `row.library` also has `columns`, a list of `{ name, text, x, width }` in the places of the headings |
| `row.sidebar`, `treeLine` | `child`, `level` (0 to 2), `folds`, `open`. `last` for the last line of a group |
| `row.dialog` | `detail`, and `kind`, which is `song`, `folder` or `file` |
| `row.suggestion` | `duration`, `added`, `video` |
| `menuRow` | `shortcut`, `command`, `submenu`, and `on` for a check mark |
| `headerCell` | `ascending`, `column` |
| `clock`, `badge` | `clock` has `seconds`, and `dim` while it blinks in pause. `badge.kbps` and `badge.khz` have `unit`, `badge.repeat` has `single` for one song |
| `row.browser`, `row.sidebar`, `cap`, `menu`, `label` | `pane` (`artist` or `album`). `section`. `menu`, true if it opens one. `title`. `size` and `align` |
| `spectrum` | `mode`: `bars` or `wave`, or `dots` or `fan` when a layout asks for them |
| `curve` | `gains`, ten numbers from -1 to 1 |

| Pen | Use |
| --- | --- |
| `color(color, alpha)`, `gradient(colors, x1, y1, x2, y2)`, `radial(colors, x, y, radius)` | What the next shapes are filled with. Colors are `"#RRGGBB"` or names from [Colors](#colors), such as `"lamp"` |
| `rect(x, y, w, h)`, `round(x, y, w, h, radius)`, `circle(x, y, radius)`, `path(points, { close, fill })` | Filled shapes. `path` is a line unless `fill` is true, and takes `[x, y, x, y, …]` |
| `shape(data, { x, y, scale, fill })` | The `d` of an SVG path. `fill: false` draws its outline |
| `width(n)`, `line(x1, y1, x2, y2)`, `box(x, y, w, h)`, `ring(x, y, radius)`, `arc(x, y, radius, from, to)` | Outlines in the last `color`. Degrees start at the top and run clockwise |
| `text(text, x, y, size, { align, font, width })` | `y` is the top of the line, which is about 1.15 times `size` tall. The typeface is Arial or the skin's `text` font. `align` is `left`, `center` or `right` of `x`. With `width`, the text stays between `x` and `x + width` and ends in … if it does not fit. `font` is a name from [Fonts](#fonts). `"bold"` is Arial Bold unless the skin has a font with that name |
| `cover(x, y, w, h, radius)` | Album cover of the song in that row, panel or dialog, or else of the current song. Draws nothing if there is none. A sixth number picks another song by its place in `player.tracks`, from 0: `g.cover(x, y, w, h, radius, player.index + 1)` |
| `video(x, y, w, h, radius)` | The playing video, or the cover for songs without one. Clip, turn and draw over it like anything else |
| `visualizer(x, y, w, h, radius, name)` | One of the skin's own Metal visualizers |
| `image(art name, x, y, w, h)` | A picture from `art` |
| `shadow(color, blur, x, y, alpha)` | Shadow or glow for the next shapes. `shadow()` ends it |
| `clip(x, y, w, h, radius)`, `alpha(n)`, `glow(on)`, `push()`, `pop()`, `move(x, y)`, `turn(degrees)`, `zoom(x, y)` | Change everything drawn after them. `pop` returns to the last `push`. `glow` adds light where shapes overlap |

Shadows and glows can reach 4 units outside the part, and a canvas is cut off at its edge. The player keeps handling clicks, dragging, the keyboard and VoiceOver.

### Limits

Scripts have no access to files, the internet or other apps, so a skin never tells anyone what someone plays. The player gets covers and videos for it. A script that runs too long is stopped, and mistakes appear in the song display with their line number.

## Visualizers

`draw("spectrum", …)` draws the small analyzer, and `draw("visualizer", …)` the large one in the visualizer window. `player.levels`, `player.peaks` and `player.wave` hold the sound.

For effects that fill the screen, write a Metal shader. It runs on the graphics processor in the visualizer window and in fullscreen, and people choose it under **Options → Visualization**.

```json
"visualizers": [{ "name": "Ember", "shader": "ember.metal" }]
```

```metal
float4 visual(float2 uv, constant Sound &sound, texture2d<float> last) {
    float2 p = (uv - 0.5) * float2(sound.aspect, 1);
    float2 back = (uv - 0.5) * (0.985 - 0.02 * sound.beat) + 0.5;
    float3 trail = last.sample(smooth, back).rgb * 0.96;
    float ring = smoothstep(0.02, 0.0, abs(length(p) - 0.2 - 0.15 * band(sound, abs(uv.x * 2 - 1))));
    return float4(max(trail, color(sound, uv.x) * ring), 1);
}
```

The picture is see-through: black shows the visualizer window behind it, and brighter colors cover more of it. In fullscreen the background is black. To keep dark parts solid, return an alpha of 2 from `finish`.

The file holds this function and any helpers it needs. `uv` runs from 0, 0 at the top left to 1, 1. `last` is the frame before, which makes trails and feedback. Read it with the sampler `smooth`.

| In `sound` | Meaning |
| --- | --- |
| `time`, `step` | Seconds since it started, and since the last frame |
| `width`, `height`, `aspect` | Size in pixels, and width divided by height |
| `bass`, `mid`, `treble`, `level` | 0 to 1 |
| `beat` | Jumps to 1 on a beat and falls to 0 |
| `position`, `duration` | Of the song, in seconds |
| `levels[20]`, `peaks[20]`, `wave[256]` | Bands from low to high, their peaks, and the waveform from -1 to 1 |

`band(sound, x)` and `wave(sound, x)` read the bands and the waveform smoothly for `x` from 0 to 1. `color(sound, x)` is the skin's `spectrum` color from top to bottom, and `hue(x)` runs through the rainbow. These names, `smooth` and `Sound` are taken. `#include`, `#import`, `#embed` and `#line` are not allowed, and neither are the words include, import, embed and module in comments. The preview shows each visualizer after a second and a half of a test song, and prints shader errors with their line.

### Go beyond trails

Bars, rings and glowing trails are only one kind of visualizer. Pick an idea that belongs to the skin first, such as a tape deck, a city at night, a weather map or a creature, and then the parts below that it needs. If a skin has several visualizers, make each one work in a different way.

| To make | Use |
| --- | --- |
| Voiceprints, tunnels of sound, landscapes that scroll with the song | `past` |
| Records, posters, broken or melting pictures | `from.cover` and `from.images` |
| Simulations, needles with weight, palettes that change over a still picture | `finish` |
| Sparks, crowds, solid 3D shapes, ribbons | `point` |

The player's own visualizers are written this way. Read them as examples in `/Applications/Winamp.app/Contents/Resources/Visualizers`, which is a skin folder of its own: `random-intelligent.metal` (palette and ribbon), `stereo-voiceprint.metal` (history), `dot-fountain.metal` (particles), `spectrum-3d.metal` (solid boxes), `vu-meters.metal` (needles with weight) and `trippy-picture.metal` (cover art).

### Pictures

Take `Pictures from` instead of `texture2d<float> last` to read more than the last frame. Everything from here on needs a file that uses `Pictures`.

```metal
float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float2 loud = past(sound, from, 1 - uv.y, (1 - uv.x) * 12);
    return float4(loud.x, 0.2 * loud.x, loud.y, 1);
}
```

| Name | Meaning |
| --- | --- |
| `from.last` | The frame before |
| `from.cover` | The cover of the song. `sound.hasCover` is 0 when there is none, and the picture is then the app's icon. |
| `from.images[0]` to `[3]` | Up to four of your own pictures, listed as `"images": ["paper.webp"]` in the visualizer's settings. PNG, JPEG or WebP, shrunk to 2048 pixels. Colors are already multiplied by the alpha. |
| `past(sound, from, x, seconds)` | How loud the pitch `x` was that many seconds ago, up to 12.6. `.x` is the left channel and `.y` the right. `x` runs from low to high in 256 steps, much finer than `band`. |
| `pastWave(sound, from, x, seconds)` | The waveform from -1 to 1, left and right |
| `random(n)` | The same number from 0 to 1 every time for the same `n` |

### A canvas that isn't the picture

With a second function named `finish`, what `visual` returns is no longer shown. It is kept as it is for the next frame, with all four channels and values from -60000 to 60000, and `finish` turns it into the picture. Use it for simulations, for smooth needles and for palettes.

```metal
float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float heat = from.last.sample(smooth, uv + float2(0, 0.006)).x * 0.985;
    return float4(uv.y > 0.98 ? past(sound, from, uv.x, 0).x : heat, 0, 0, 1);
}
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float heat = from.last.sample(smooth, uv).x;
    return float4(smoothstep(0.1, 0.5, heat), smoothstep(0.35, 0.8, heat), smoothstep(0.7, 1.0, heat), 1);
}
```

### Points, lines and solid shapes

```json
{ "name": "Swarm", "shader": "swarm.metal", "points": 4000, "shape": "points", "blend": "add" }
```

```metal
float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    return float4(from.last.sample(smooth, uv).rgb * 0.9, 1);
}
Dot point(uint i, constant Sound &sound, Pictures from) {
    float x = random(i), angle = random(i + 0.5) * 6.2831853 + sound.time * (0.2 + x);
    float loud = past(sound, from, x, 0).x;
    Dot dot;
    dot.place = camera(sound, float3(cos(angle), loud - 0.3, sin(angle)) * (0.4 + x), float3(0, 1, -2.5), float3(0));
    dot.color = float4(hue(x), loud);
    dot.size = sound.height * 0.03 * loud / dot.place.w;
    return dot;
}
```

`point` runs once for each `i` from 0 to `points` - 1, up to 200000, and returns where that corner goes. Nothing is remembered between frames, so work out each place from `i`, `sound.time` and `past`.

| Setting | Values |
| --- | --- |
| `shape` | `points` are round. `lines` joins every two corners with a thin line, and `triangles` fills every three. Build ribbons and thick lines from triangles. |
| `blend` | `add` for light, `over` for paint, `solid` for 3D shapes where the nearest one hides the rest |
| `layer` | `canvas` draws after `visual`, so `last` sees it and it can leave trails. `screen` draws on top of the finished picture. |

In a `Dot`, `place` goes from -1, -1 at the bottom left to 1, 1 at the top right. `camera(sound, at, eye, target)` works it out for a point in space, with y up, and leaves the distance in `place.w`. `color` has its alpha last, `size` is the width of a round point in pixels, up to 200, and a `size` of 0 leaves the corner out. `uv` is free for your own use.

To color each pixel of a shape, add `float4 paint(Dot dot, constant Sound &sound, Pictures from)`. In it, `dot.uv` is your `uv` blended across the triangle or line, and for points the place inside the square around it, from 0 to 1. Inside `point`, write `.sample(smooth, at, level(0))` to read a picture, and `metal::dot` for the dot product when a variable is named `dot`.

## Old Winamp skins

Double-click a `.wsz` or `.wal` file or drop it on the player. It becomes a normal skin folder that you can edit.

Its pictures are redrawn four times larger while it installs, so they stay sharp on Retina displays. A neural network inside the app does this, trained on the skins of the [Winamp Skin Museum](https://skins.webamp.org). Small blurred labels such as PLAY or 170 are read and set again in a matching typeface, and the little bolts in the corners of metal skins are drawn again. A label that can't be read with confidence stays as it is. Nothing leaves your Mac. Very large pictures are enlarged less. To enhance an old skin you installed before, install it again.

- **Classic skins (`.wsz`)** bring their main window, equalizer, playlist, windowshade, library and video frames, letters, digits, colors and window shape. Custom pointers are left out.
- **Modern skins (`.wal`)** bring their pictures, buttons, sliders, text, fonts, menus and window shapes. Their compiled scripts only run in Winamp, so drawers and animations made by scripts stay still. The skin’s default color theme is applied and the others are left out. A separate equalizer window becomes the drawer under the player. When the equalizer was inside a scripted drawer, the player adds a plain one. A skin that builds its whole main window with scripts cannot be installed, and neither can ClassicPro (cPro) skins, which only hold artwork for that add-on.

## Share a skin

Zip the contents of the folder and use the `wampskin` extension:

```sh
cd "<skin folder>" && zip -r "../My Skin.wampskin" . -x "AGENTS.md" -x ".*"
```

To install it, double-click the file or drop it on the player. It appears under **Options → Skins** and at the top of the color themes list. Installing a skin with the same name moves the earlier one to the Trash. To remove a skin, choose **Options → Skins → Open Skins Folder** and delete its folder.

Only `skin.json` and the files it names are installed. A skin someone makes for themselves can use any picture, logo, lettering or font they like. What goes into one they publish is their own call.
