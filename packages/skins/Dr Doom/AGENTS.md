# Make a skin for Winamp for Mac

This guide is written for AI agents and for people working by hand. A skin is a folder with a `skin.json` file and any other files it uses. A skin sets the colors of every surface, can replace any part with artwork, and can give every window its own shape and [layout](#layout). It can also bring [motion](#motion), [fonts](#fonts), [sounds](#sounds) and [scripts](#scripts).

## Work on a skin

1. In the player, choose **Options → Skins → New Skin…**. It creates `~/Library/Application Support/WinAmp-mac/Skins/<name>/` with a starter `skin.json` and a copy of this guide named `AGENTS.md`, and selects the skin.
2. Edit the files in that folder. The player redraws each time a file is saved. If there is a mistake, it keeps the last working version and shows the problem in the song display.
3. To look at the result, render every window to one image and open it:

   ```sh
   "/Users/khpeiris/Projects/WinAmp-mac/dist/winamp-mac.app/Contents/MacOS/winamp-mac" --skin-preview "<skin folder>" /tmp/skin-preview.png
   ```

   The command prints errors and unknown names, and exits with status 1 if the skin cannot load. Run it after each round of changes and check the picture for unreadable text, stretched artwork and parts that no longer match.

**Options → Skins → Pick a Part** lets someone click anything in the player to copy its art name, color names, size and position. When a request includes that text, change the named part.

Start with colors, since four or five of them restyle the whole player. Then add artwork where the skin needs its own shapes or materials. Prefer SVG, which stays sharp at every size.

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
| `colors` | Optional. See [Colors](#colors) |
| `art` | Optional. See [Artwork](#artwork) |
| `layout`, `windows` | Optional. See [Layout](#layout) |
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

| Option | Meaning |
| --- | --- |
| `image` | Path to the file |
| `slice` | `[top, right, bottom, left]` in image pixels. These edges keep their size while the middle stretches. Use it for frames and for anything that changes width |
| `tile` | `true` repeats the image. Use it for textures |
| `whole` | `true` keeps a scroll handle at the proportions of its image. Otherwise its length shows how much of the list is visible |
| `scale` | Image pixels per player unit for `slice` and `tile`. Use `2` for artwork drawn at double size. The default is `1` |

[Motion](#motion) lists the options for animation. Without `slice` or `tile`, the image stretches to fill the part, so draw it with the same proportions as the part.

### Names

Every button can have its own design. A family name such as `transport` covers every part of that kind, and the player draws its own icon or label on top. A full name such as `transport.play` covers one part and replaces its icon as well. The full name wins if both are set.

Add a state to either: `:pressed` while held down, `:on` while active, or `:hover` under the pointer. They apply in that order. A part without a pressed image moves down slightly when clicked.

Sizes below are width x height in player units at the smallest player width, which is 425. The origin is the top left of the window. `W` and `H` are the window's width and height. People can widen every window.

#### Windows

| Name | Size | Position and notes |
| --- | --- | --- |
| `player` | W x 194.5 | 0, 0. The whole main window. Also removes the `shelf`, `hood`, `casing` and grip. The title bar and menu are drawn over the top 42 units |
| `drawer` | W-20.5 x 154 | 10, 180. Configuration drawer. The top 14.5 units are behind the player. Also removes the inner panel |
| `drawerPanel` | 391 x 132 | Centered, y 180. Panel behind the drawer controls |
| `tab` | 79 to 115 x 17 | y 312. Drawer tabs. `:on` is the open tab |
| `window` | W x H | `window.playlist`, `window.library`, `window.video`, `window.visualizer`, `window.dialog`. Background of the other windows. Use `slice` or `tile` |
| `windowshade` | W x 30 | `windowshade.player`, `windowshade.playlist` |
| `titlebar` | W x 21.5 | 0, 0. `titlebar.player`, `titlebar.playlist`, `titlebar.library`, `titlebar.video`, `titlebar.dialog`. A full name also removes the title text |
| `menubar` | W x 20.5 | 0, 21.5 |
| `list` | varies | Rows area of the playlist, library and dialogs. Use `tile` or a plain gradient |
| `casing` | window | Rounded shading around window edges |

#### Main display and sliders

| Name | Size | Position and notes |
| --- | --- | --- |
| `display` | W-61 x 77 | 7, 47. Frame and glass. The clock, badges, analyzer and title are drawn on top. The title strip starts at y 97 |
| `miniDisplay` | varies x 20.5 to 26.5 | Search and text fields, footer displays and the windowshade display. Use `slice` |
| `groove` | varies | `groove.seek` W-124 x 9.1 at 10, 134.2. `groove.volume` 97.6 x 8.15 at 221.8, 175.7. `groove.balance` 80.5 x 7. `groove.band` 12.5 x 93.5, upright. A full name also removes the `progress` fill |
| `thumb` | varies | `thumb.seek` 39.5 x 12. `thumb.volume` 20.5 x 10.1. `thumb.balance` 20.5 x 11.5. `thumb.band` 11.15 x 22.55, upright |
| `dimple` | 3.5 to 11, square | Seven dots above the volume slider |

#### Buttons

| Name | Size | Position and notes |
| --- | --- | --- |
| `transport` | 35 x 35 | `transport.play`, `transport.pause`, `transport.stop` centered at x 59, 95, 131, y 170. `transport.previous` and `transport.next` are 31 x 31, centered at 23.7 and 166.3, y 168. Family artwork on those two leans inward. `:on` is the current state. In windowshade mode they are 19 to 24 units |
| `key` | varies | `key.mute` 21.5 x 21.5 at 195, 165. `key.video` and `key.config` 31.9 x 11.5. `key.eq` 30 x 16.7. `key.autoEQ` 44.5 x 16.7. `key.presets` 65 x 16.7. `key.crossfade` 26.5 x 18. `key.fadeDown` and `key.fadeUp` 12 x 17.65. `key` also covers the switches on the Options tab |
| `flap` | 44.5 x 15 to 18 | `flap.video`, `flap.config`. Bumps behind those two keys |
| `panelKey` | 26.5 x 20.5 | `panelKey.repeat` at W-49, 67. `panelKey.shuffle` at W-49, 94.5 |
| `hood` | 42 x 17 | Ridge around Repeat and Shuffle |
| `cap` | 23 to 26.5 x 15.5 | `cap.open` at W-103.5, 130.5. `cap.playlist` at W-72, 130.5. `cap.library` at W-41, 130.5. `cap` also covers the wide footer buttons, so use `slice` |
| Footer buttons | 37 to 128.5 x 16.4 | Playlist: `cap.add`, `cap.remove`, `cap.select`, `cap.misc`, `cap.manage`. Library: `cap.libraryMenu`, `cap.play`, `cap.enqueue`, `cap.bookmark`, `cap.edit`, `cap.reload`, `cap.remove`, `cap.filter`. Dialogs: `cap.accept`, `cap.cancel`, `cap.go`, `cap.parent`, `cap.home`, `cap.newFolder`. Video: `cap.play`, `cap.pause`, `cap.normalVideo`, `cap.doubleVideo`, `cap.external`. These replace the words too, so draw them as paths |
| Options switches | 39.5 x 19 | `key.top`, `key.ticker`, `key.hotkeys`, `key.time`, each with `:on`. `cap.scale0` to `cap.scale3` are the size buttons, 68.5 x 16.4 |
| `windowKey` | 13 x 13 | `windowKey.menu`, `windowKey.minimize`, `windowKey.shade`, `windowKey.close` |
| `scrollKey` | 17 x 17 | `scrollKey.up`, `scrollKey.down`, `scrollKey.left`, `scrollKey.right`, and `scrollKey.thumb`, which changes length in both directions. `scrollKey.thumbAcross` is the sideways one. `scrollTrack` is the strip behind them |
| Color Themes tab | 15 x 18 and 62.5 x 18 | `key.themePrevious`, `key.themeNext` and `panelKey.themeSwitch` |
| `lamp` | 8.65 x 8.65 | `lamp` is unlit and `lamp:on` is lit |
| `logo` | 18.7 x 20.05 | W-36, 164.9. Lightning bolt |

#### Menus

| Name | Notes |
| --- | --- |
| `menu` | Panel of an open menu. Transparent areas shape it. Use `slice` |
| `menuItem` | The row under the pointer |
| `menuTitle` | An open heading in the menu strip |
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
| `size` | Width and height in player units, from 60 x 14 to 1600 x 1200. Draw the artwork with the same proportions, at 4 times the size for a PNG |
| `scale` | Multiplies every number in the layout. Use it to place parts in the pixels of your picture |
| `resize` | `"both"`, `"width"` or `"height"`. `min` and `max` are `[width, height]`. The player remembers the size people choose |
| `drawer` | Main window only. Extra height that opens and closes with `key.config` or the `drawer` action. Place its parts below `size` |
| `parts` | Up to 800. Each is `[x, y, width, height]`, or an object with that as `frame` plus options |

The windows are `playlist`, `library`, `video`, `visualizer`, `windowshade` and `dialog`. Their backgrounds are the art names `window.playlist` and so on, `player` for the main window and `windowshade.player` for the windowshade. To keep a standard window and put your own shape around it, give it only `"frame": [top, right, bottom, left]` and draw `frame.playlist`, `frame.player` and so on, or `frame` for all. Dialogs hold a different number of fields each time, so they take a frame and not a layout.

### Parts

| Part | Options and notes |
| --- | --- |
| `transport.*`, `key.*`, `panelKey.*`, `cap.*`, `windowKey.*`, `logo` | Buttons, named as in [Buttons](#buttons), except the crossfade keys and the Options switches. They work in every window. `key.back` and `key.forward` move 5 seconds. The playlist, library and video windows also take their own footer buttons |
| `button.<name>` | Your own button. `action`, `label`, and `on`, a condition that lights it. Draw it as `button.<name>` with `:pressed`, `:on` and `:hover`. Without artwork it is an invisible button over the picture |
| `picture.<name>` | Your own picture, drawn as `picture.<name>`. It sits behind the controls unless `layer` says otherwise |
| `text.<name>` | `text` with any of `{title}`, `{artist}`, `{song}`, `{elapsed}`, `{remaining}`, `{duration}`, `{kbps}`, `{khz}`, `{volume}`, `{index}`, `{count}`, `{items}`, `{selected}`, `{total}`, `{status}` and `{message}`. `scroll: true` moves a line that is too long |
| `canvas.<name>` | An area that the skin's [script](#scripts) draws |
| `seek`, `volume`, `balance` | Sliders. `thumb` is `[width, height]`, `track` is the thickness of the groove, `vertical: true` stands them up, and `style: "knob"` makes a round knob |
| `equalizer`, `preamp`, `band.0` to `band.10` | All ten sliders side by side, the preamp, or one slider at a time. `band.0` is the preamp. `labels: true` adds frequencies in the 8 units below `equalizer` |
| `curve` | Line through the equalizer settings |
| `spectrum` | Analyzer. `style` is `bars`, `wave`, `dots` or `fan`. Without it, people choose by clicking |
| `title`, `clock` | Song title and play time |
| `list` | Rows of the main window's playlist, the playlist or the library. `row` is the row height, `scrollbar` its width and `arrows: false` removes its arrows. The library's list includes its column headings |
| `sidebar`, `search`, `screen` | Library sections, library search field, and the video picture |
| `resize` | A corner to drag. Without it, the lower right corner works |

Options for every part:

| Option | Meaning |
| --- | --- |
| `anchor` | Edges the part follows when the window changes size: `left`, `right`, `top`, `bottom` or `center`. Two opposite edges stretch it |
| `layer` | Drawing order from -100 to 100. Controls are 0 and pictures are -1 |
| `when` | Show only while a condition is true. `!` reverses it, and a list needs all of them |
| `opacity` | 0 to 1 |
| `color`, `font`, `size`, `align` | For text, titles and clocks. `font` is a name from [Fonts](#fonts) |

Conditions for `when` and `on`: `playing`, `paused`, `stopped`, `loading`, `stereo`, `mono`, `shuffle`, `repeat`, `repeatOne`, `muted`, `eq`, `autoEQ`, `drawer`, `video`, `playlist`, `library`, `remaining`, `onTop`, `active`.

Actions: `previous`, `play`, `pause`, `stop`, `next`, `back`, `forward`, `shuffle`, `repeat`, `mute`, `open`, `folder`, `url`, `savePlaylist`, `loadPlaylist`, `playlist`, `library`, `video`, `drawer`, `shade`, `minimize`, `close`, `quit`, `menu`, `menuFile`, `menuPlay`, `menuOptions`, `menuView`, `menuHelp`, `menuPlaylist`, `menuSort`, `playlistAdd`, `playlistRemove`, `playlistSelect`, `playlistMisc`, `playlistManage`, `time`, `onTop`, `eq`, `autoEQ`, `presets`, `stopAfter`, `jump`, `jumpTime`, `bookmark`, `info`, `about`, `search`, `visualization`, `skins`, `none`.

Draw the panels, screens and slider slots into the picture. Then set `groove.seek` and others to `"none"` if the picture already shows them. People can drag the window by anything that is not a control. Include a close button and a way to the menu.

## Motion

Any entry in `art` can move. GIF, animated PNG and animated WebP files play by themselves.

```json
"picture.reel": { "image": "art/reel.svg", "spin": 90, "while": "playing" },
"picture.needle": { "image": "art/needle.svg", "follow": "level", "turn": [-45, 45] },
"groove.volume": { "image": "art/volume.png", "frames": 28, "follow": "volume" }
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
  "pixel": { "image": "art/letters.png", "characters": ["ABCDEFGHIJ", "0123456789 :-"], "cell": [5, 6], "spacing": 1 }
}
```

The names `text`, `list`, `menu`, `buttons`, `title`, `clock` and `display` change that kind of text everywhere. `list`, `menu` and `buttons` use `text` if they are left out. Any other name is for the `font` option of a part. A font is a TTF or OTF file, or a picture of letters in equal cells. `widths` gives single letters another width, `height` fixes the drawn height, and `tint: true` colors the picture like normal text. Picture fonts work for `title`, `clock`, `display` and `text.<name>` parts. Only include fonts you may share.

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
| `player` | Reads `status`, `title`, `artist`, `song`, `position`, `duration`, `volume`, `balance`, `muted`, `shuffle`, `repeat`, `eq`, `gains`, `index`, `count`, `tracks`, `levels` and `peaks` (20 bands from 0 to 1), `wave`, `bass`, `mid`, `treble` and `level` |
| `player.seek(s)`, `setVolume(0 to 100)`, `setBalance(-1 to 1)`, `setGain(band, dB)`, `playTrack(index)`, `message(text)` | Controls playback |
| `player.do(action)` | Runs an action from the list above. Actions that open, save or close something only work while answering a click |
| `player.on(event, function)` | Events are `start`, `track`, `status` and `tick`. For `click`, name the part: `player.on("click", "button.party", …)` |
| `part(name, window)` | `show()`, `hide()`, `move(x, y)`, `resize(w, h)`, `text(…)`, `opacity(…)`, `turn(degrees)`, `frame(n)`, or `set({…})`. The window is `"player"` unless named |
| `draw(canvas, function)` | Runs about 30 times a second. `g` has `color(hex, alpha)`, `gradient(colors, x1, y1, x2, y2)`, `width`, `rect`, `box`, `circle`, `ring`, `line`, `path(points, { close, fill })`, `text(text, x, y, size, align)`, `image(art name, x, y, w, h)`, `glow(on)`, `alpha`, `push`, `pop`, `move`, `turn` and `zoom` |
| `after(seconds, function)`, `every(seconds, function)`, `cancel(id)`, `sound(name)`, `log(…)` | Timers, sounds and messages for the preview command |

Scripts have no access to files, the internet or other apps. A script that runs too long is stopped, and mistakes appear in the song display with their line number.

## Old Winamp skins

Double-click a `.wsz`, `.msz` or `.wal` file or drop it on the player. It becomes a normal skin folder that you can edit.

Its pictures are redrawn four times larger while it installs, so they stay sharp on Retina displays. A neural network inside the app does this, trained on the skins of the [Winamp Skin Museum](https://skins.webamp.org). Small blurred labels such as PLAY or 170 are read and set again in a matching typeface, and the little bolts in the corners of metal skins are drawn again. A label that can't be read with confidence stays as it is. Nothing leaves your Mac. Very large pictures are enlarged less. To enhance an old skin you installed before, install it again.

- **Classic skins (`.wsz`)** bring their main window, equalizer, playlist, windowshade, library and video frames, letters, digits, colors and window shape. Custom pointers are left out.
- **MacAmp HD skins (`.msz`)** are classic skins drawn by hand at four times the size. They bring the same parts, and their pictures are kept as they are.
- **Modern skins (`.wal`)** bring their pictures, buttons, sliders, text, fonts, menus and window shapes. Their compiled scripts only run in Winamp, so drawers and animations made by scripts stay still. The skin’s default color theme is applied and the others are left out. A separate equalizer window becomes the drawer under the player. When the equalizer was inside a scripted drawer, the player adds a plain one. A skin that builds its whole main window with scripts cannot be installed, and neither can ClassicPro (cPro) skins, which only hold artwork for that add-on.

## Share a skin

Zip the contents of the folder and use the `wampskin` extension:

```sh
cd "<skin folder>" && zip -r "../My Skin.wampskin" . -x "AGENTS.md" -x ".*"
```

To install it, double-click the file or drop it on the player. It appears under **Options → Skins** and at the top of the color themes list. Installing a skin with the same name moves the earlier one to the Trash. To remove a skin, choose **Options → Skins → Open Skins Folder** and delete its folder.

Only `skin.json` and the files it names are installed. Use only artwork, fonts and sounds you have the right to share.
