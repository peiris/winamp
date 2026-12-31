# Build the thing in the picture

The goal: the main window *is* the object. Someone who sees it without being told says "that's a turntable" (or radio, or camera), and then finds that everything on it works. The record turns while a song plays, the arm travels across it as the song goes on, the start button starts the music.

You draw the object yourself, in layers, and place the player's controls on it with a layout. The picture is your reference for shape, proportions, materials, colors and light. Don't paste the picture in as the background: its parts could not move, press or light up.

Only flat print comes out of the picture as it is: logos, badges, labels and lettering. Every solid part is drawn, including arms, knobs, faders, buttons and the body. A photographed part next to drawn ones looks pasted on, turns wrongly and leaves a hole behind it.

Work in this order. Each step has a check, and the skin isn't finished until the last one passes.

## 1. Study the picture and plan

Write down, for yourself:

1. **The silhouette.** The outline of the object and its proportions, measured from the picture. This becomes the window shape. Everything outside it is transparent.
2. **Every visible part**, from back to front: body, panels, recesses, discs, arms, knobs, sliders, buttons, lights, screens, labels, screws, cables, feet. Note where each sits as a fraction of the object's width and height, its material and its color.
3. **The light.** Where it comes from in the picture, how hard the shadows are, how shiny each material is.
4. **The angle.** A picture taken straight on is built straight on. For one taken at an angle, keep the angle if the controls stay large enough to use, since it then looks like their picture. Turn it to face the viewer if the important side would end up squeezed.
5. **What each part does.** Give every control and moving part on the object a real job from the table below, choosing the job a person would guess. Then find a home on the object for every job in the "must have" column that is still left over.

| Job | Must have | Typical homes on an object |
| --- | --- | --- |
| Play and pause | yes | The object's own start, power or play control |
| Previous, next | yes | A pair of buttons, a rocker, a jog wheel's sides |
| Seek | yes | Whatever shows progress on the real thing: a tonearm, a tape counter, a dial pointer, a needle. People must be able to drag it |
| Volume | yes | A knob or a fader |
| Song title | yes | A screen, a label, a strip of tape, an engraved plate |
| Time | yes | A screen or counter |
| Close, minimize | yes | Small, in the object's own style, near a top corner |
| Menu | yes | A logo or badge on the object |
| Open playlist, open library | yes | Secondary buttons, a lid, a slot, a drawer |
| Shuffle, repeat, mute | good to have | Switches with a light |
| Search for music | good to have | A magnifier, a tuning knob, a slot. A `button.<name>` with the action `search` (YouTube) or `searchAppleMusic` |
| Lyrics | good to have | A second line on the screen or label: a `text.<name>` with `"text": "{lyric}"` and `"when": "hasLyrics"` |
| Something that moves with the music | yes | A disc, reels, a meter needle, a speaker cone, lights |
| Small visualizer | yes | A screen, a row of lights, a meter. Or let a part of the object pulse. A `visualizer` part shows the skin's own shader anywhere |
| Equalizer | optional | A row of small faders, or a drawer under the object. Place `band.1` to `band.10` one by one over slots you drew. They are upright already |
| Album cover | optional | A record label, a screen, a photo slot |

**With only an idea and no picture,** first decide on one specific real model of the thing, the most recognizable one, and write its description as precisely as a picture would show it: proportions, every part and where it sits, materials, colors, lettering, light from the top left. That description is your reference from here on, wherever these steps say "the picture".

Parts of the object that have no job stay as drawing. Jobs that the object has no natural part for still need a control: add a small one in the object's own material, placed where a manufacturer would have put it. Find the room on surfaces the object already has. Enlarge a plate or screen that is there, use a blank stretch of panel, a label, a hole or a recess. Don't attach an extra panel or box that changes the object's outline. Never fall back to a standard Winamp button, title bar or menu strip in the main window.

## 2. Set up the folder and the layout

```sh
scripts/winamp-skin start "Skin Name"
```

This prints an empty work folder with an `art` folder in it. Write `skin.json` and `skin.js` there.

Choose the layout size in player units with the proportions of the object plus a margin of about 12 units on each side for its shadow. Make the longer side 420 to 620 units. A unit is about one point on screen, so this is the size people see by default.

With this many drawings and states, it is fine to write them with a small script of your own, kept outside the skin folder.

**Use one coordinate system for everything.** Give the body drawing a `viewBox` of `0 0 <layout width> <layout height>`. Then a part at `[x, y, w, h]` in the layout sits on the same numbers in the drawing. Give each separate part's SVG a `viewBox` of `0 0 w h` of its own frame. Set the `width` and `height` attributes of every SVG to 4 times its viewBox so it stays sharp.

A complete small example, a pocket radio. Yours will have more parts.

```json
{
  "format": 1,
  "name": "Pocket Radio",
  "author": "Made with an AI agent",
  "colors": {
    "case": "#2B2D30", "buttons": ["#101113", "#3A3D42", "#8A8F98"], "buttonText": "#E8E4D8",
    "display": "#1A1408", "displayText": "#FFB347", "lamp": "#FF7A2F",
    "list": "#17181A", "listText": "#E8E4D8", "selection": "#FF7A2F", "selectionText": "#17181A",
    "titlebar": "#1D1E21", "titlebarText": "#E8E4D8", "menu": "#2B2D30", "menuText": "#E8E4D8",
    "spectrum": ["#FF3B1F", "#FFB347", "#FFE08A"]
  },
  "art": {
    "player": "art/body.svg",
    "picture.cone": "art/cone.svg",
    "picture.pointer": "art/pointer.svg",
    "groove.seek": "none", "thumb.seek": "none",
    "thumb.volume": "art/knob.svg",
    "button.power": "art/power.svg", "button.power:pressed": "art/power-down.svg", "button.power:on": "art/power-on.svg",
    "button.back": "art/key-back.svg", "button.back:pressed": "art/key-back-down.svg",
    "button.skip": "art/key-skip.svg", "button.skip:pressed": "art/key-skip-down.svg",
    "button.close": "art/screw.svg", "button.shade": "art/screw.svg"
  },
  "layout": {
    "size": [460, 260],
    "parts": {
      "picture.cone": { "frame": [40, 60, 150, 150], "follow": "bass", "grow": [1, 1.06] },
      "title": { "frame": [226, 52, 196, 16], "size": 11 },
      "clock": { "frame": [226, 70, 60, 20], "size": 14 },
      "spectrum": { "frame": [330, 72, 92, 18], "style": "bars" },
      "picture.pointer": { "frame": [224, 104, 6, 26], "follow": "seek", "move": [194, 0], "layer": 1 },
      "seek": { "frame": [224, 104, 200, 26], "thumb": [6, 26] },
      "volume": { "frame": [364, 160, 60, 60], "style": "knob" },
      "button.power": { "frame": [226, 168, 44, 44], "action": "playPause", "on": "playing" },
      "button.back": { "frame": [278, 176, 34, 28], "action": "previous" },
      "button.skip": { "frame": [316, 176, 34, 28], "action": "next" },
      "button.list": { "frame": [226, 222, 60, 14], "action": "playlist", "on": "playlist" },
      "button.library": { "frame": [290, 222, 60, 14], "action": "library", "on": "library" },
      "button.badge": { "frame": [40, 28, 70, 18], "action": "menu" },
      "button.close": { "frame": [434, 22, 10, 10], "action": "close" },
      "button.shade": { "frame": [420, 22, 10, 10], "action": "minimize" }
    }
  },
  "script": "skin.js"
}
```

Things in it to copy:

- **`colors` is filled in even though the main window is all artwork.** The playlist, library, dialogs and menus are still drawn by the player and take their look from these. Without them those windows stay silver and blue. Take the colors from the object's materials: `case` from its body, `display` and `list` from its screen or its darkest surface, `lamp` and `selection` from its accent color.
- **Controls drawn into the body use `button.<name>` with an `action`.** A `button.<name>` without artwork is an invisible hot spot over the drawing, so `button.badge`, `button.list` and `button.library` above press whatever the body shows there. The player's own names such as `transport.play` or `windowKey.close` draw a standard Winamp button unless you give them artwork, so prefer `button.<name>`.
- **A control that should move when pressed or light up has its own artwork** with `:pressed` and `:on`. Draw the hole or well it sits in into the body, and the control itself only in its own file.
- **The seek slider is invisible** (`groove.seek` and `thumb.seek` are `"none"`) and lies where the pointer travels. `picture.pointer` follows the same value. People drag the pointer and it works. To make the two line up, give the slider a `thumb` as wide as the pointer, start the picture at the slider's left end, and set `move` to the slider's width minus the thumb's width: here 200 - 6 = 194.

## 3. Draw the body

`art/body.svg` holds everything that never moves or changes: the cast shadow, the body, panels, recesses, wells for the buttons, dial faces and scales, screws, vents, printed markings, and the dark empty places under the moving parts.

**Read [materials.md](materials.md) before you draw anything.** It has tested drawings for panels, wells, buttons, chrome, lamps, glass, knobs, records and screws, and the few rules that make the difference between a flat cartoon and something that looks rendered in 3D. The short version:

- No outlines and no flat fills. Every surface is a gradient, every raised edge has a light line on the lit side and a dark one on the other, every sunk edge the reverse.
- Every solid piece has a blurred shadow under it, shifted away from the light. Use the light direction of the picture for the whole skin.
- Blur goes on single shapes, never on a `<g>`.
- Fine grain on large surfaces, and small real details from the picture: screws with slots, seams between panels, a red dot, a cable, printed marks. Ten of these do more for realism than any big shape.

Draw the body the way the object is built, from back to front: shadow on the desk, body, panels, wells, then fixed fittings.

Before you start, use `zoom` to look at each quarter of the reference picture up close. You will find parts you had not seen.

```sh
scripts/winamp-skin zoom "/path/to/picture.jpg" 50 0 100 50
```

The four numbers are the left, top, right and bottom edges in percent of the picture. It prints the path of an enlarged cut.

**Logos, badges and special lettering come straight from the picture.** A drawn copy of a logo is never quite right, so cut it out with `zoom`, copy the PNG into `art`, and place it as a `picture.<name>` on the spot where it sits. Do the same for a printed label or a dial face with fine print that you can't redraw exactly. Stop there: don't cut out parts of the object itself. A cut is a rectangle that still has the surface behind the logo in it. Either cut the whole plate, badge or panel that the logo sits on, up to its real edges, or make the body around it exactly the color at the cut's border. These small cut-outs can stay PNG. If the logo is too small, blurred or seen at too steep an angle in the picture to use, draw it as faithfully as you can, with its real name, letter shapes and colors.

Plain words on the object are `text.<name>` parts in the layout, since `<text>` in an SVG comes out in the wrong typeface. Art files can't hold scripts, links or outside files.

**Check:** place one play button in the layout first (`check` reports a problem without one, and `"button.start": { "frame": […], "action": "playPause" }` is enough). Then run `scripts/winamp-skin check` and open the player preview. Put it next to the reference picture. The silhouette and the placement of every part must match before you go on. If the body alone doesn't already look like the object, fix it now. Details added later won't save wrong proportions.

## 4. Add the parts that move

Each moving part is its own drawing, listed in `art` as `picture.<name>` and placed in the layout, where it gets its motion:

```json
"picture.disc":   { "frame": [30, 60, 300, 300], "spin": 200, "while": "playing", "layer": -10 },
"picture.needle": { "frame": [400, 80, 8, 40], "pivot": [4, 36], "follow": "level", "turn": [-45, 45] },
"picture.fader":  { "frame": [452, 300, 24, 12], "follow": "volume", "move": [0, -80] },
"picture.cone":   { "frame": [40, 60, 150, 150], "follow": "bass", "grow": [1, 1.06] }
```

`follow` takes `seek`, `volume`, `balance`, `level`, `bass`, `mid` or `treble`. `turn` is degrees at 0 and at 1, clockwise. `move` is the distance at 1. `grow` is the size at 0 and at 1. These options work on every kind of part, so a `cover`, a `text.<name>` or a button can spin or follow too.

- **A part turns around the middle of its frame, or around `pivot`,** which is `[x, y]` inside the part. A frame may reach past the edge of the window.
- **33⅓ rpm is `"spin": 200`.** Things that spin need something off-center to show it: a label with text marks, a spindle hole pattern, a scratch.
- **Light does not turn with the part.** Put the sheen and reflections of a spinning disc in a second, still picture on top of it, with a higher `layer`.
- **A part that hangs over another one casts a shadow on it.** Draw a blurred dark copy of the part into its own file and give it the same motion, with its frame shifted a few units away from the light.
- **Order.** Pictures are on layer -1 and controls on 0. Give each a `layer` from -100 to 100 when the order matters.
- **The song's cover belongs on the object.** `"cover": { "frame": […], "shape": "circle", "spin": 200, "while": "playing" }` puts it on a record label and turns it with the record. On a screen or a photo slot, use `"radius"` for round corners. If a round cover shows dark slivers at its edge, add `draw("cover", (g, s) => g.cover(0, 0, s.width, s.height, s.width / 2));` to the script. Keep it to the inner half of a record label, so the label's own print shows around it. Draw your own label or screen content underneath, for songs without a cover. The preview always has a cover. A `video` part does the same with the playing video and falls back to the cover.
- **Text can turn too.** A `text.<name>` with `"angle"` sits at a slant, such as handwriting on a tape label.

### Make moving parts real controls

For a part that slides in a straight line, lay an invisible slider (`seek`, `volume` or `balance`, with its groove and thumb set to `"none"`) along the path, and let the picture `follow` the same value. A slider is at 0 on the left and full on the right. With `"vertical": true` it is at 0 at the bottom and full at the top. `"reverse": true` turns either around. Make the frame generous so it is easy to grab.

For a volume knob: `"volume": { "frame": […], "style": "knob" }` with `thumb.volume` drawn as the knob, which the player turns through 270 degrees as people drag around it. Draw a mark on it.

For anything that moves along an arc or is grabbed in an unusual way, put an empty canvas over the area and answer the pointer in the script. The events are `press`, `drag` and `release`, each with `(x, y)` inside the canvas.

### An arm that pivots at one end

A tonearm, a meter needle, a lever. Draw the arm in its own SVG at the angle it has in the picture at the start of a song. Place it with `pivot` on its pivot point, and let it follow the song. Its shadow is a second picture with the same pivot and motion. A canvas over the area the head travels through lets people drag the arm.

```json
"picture.armShadow": { "frame": [318, 32, 80, 300], "pivot": [56, 30], "follow": "seek", "turn": [0, 11], "layer": 3 },
"picture.arm":       { "frame": [310, 20, 80, 300], "pivot": [56, 30], "follow": "seek", "turn": [0, 11], "layer": 4 },
"canvas.grab":       { "frame": [60, 60, 330, 330], "layer": 5 }
```

```js
const grab = [60, 60];
const pivot = [366, 50];
const needle = [322, 300];
const turn = [0, 11];
const angle = (x, y) => Math.atan2(y - pivot[1], x - pivot[0]) * 180 / Math.PI;
function seekTo(x, y) {
  if (!(player.duration > 0)) return;
  const turned = angle(grab[0] + x, grab[1] + y) - angle(needle[0], needle[1]);
  const along = Math.min(1, Math.max(0, (turned - turn[0]) / (turn[1] - turn[0])));
  player.seek(along * player.duration);
}
player.on("press", "canvas.grab", seekTo);
player.on("drag", "canvas.grab", seekTo);
```

All four constants are in window coordinates: `grab` is the canvas's corner, `pivot` is the frame's corner plus its `pivot` (310 + 56, 20 + 30), `needle` is where the needle tip is in the arm's drawing as placed, and `turn` is the same pair as in the layout.

Calculate the end of `turn`, don't guess it. It is `angle(where the needle should stop) - angle(needle)`, and on a turntable it is usually 8 to 14 degrees. Then look at the end of the song with `check "<skin folder>" 1` and lower the angle until the whole head is off the label. At the end of the song the whole head of the arm, not only the needle tip, must stay clear of the label and of any text on it. The arm also sweeps over whatever lies between its start and end, so keep buttons out of its way, and draw a counterweight or base that would swing over a control into the body instead.

Look at both ends of the travel. A number from 0 to 1 after the folder shows that place in the song:

```sh
scripts/winamp-skin check "<skin folder>" 0
scripts/winamp-skin check "<skin folder>" 1
```

Each `check` replaces the pictures of the one before.

### Anything else

For anything `art` options can't express, use the script. This draws a row of lights that follow the music and writes the title on a canvas:

```js
draw("canvas.lights", (g, w, h) => {
  const n = 12;
  for (let i = 0; i < n; i++) {
    const lit = player.levels[Math.floor(i * 20 / n)] > 0.35;
    g.shadow(lit ? "#FF7A2F" : "#000000", lit ? 3 : 0, 0, 0, 0.9);
    g.color(lit ? "#FFB347" : "#3A2A1A").circle(w / n * (i + 0.5), h / 2, 2);
  }
  g.shadow();
});
player.on("status", () => part("picture.lamp").opacity(player.status === "playing" ? 1 : 0.15));
```

Search [skin-guide.md](skin-guide.md) for "Scripts" and "Draw any part" for the whole pen and everything `player` knows. Only a `canvas` function gets `(g, width, height, time)`. Every other `draw`, such as `draw("clock", …)`, `draw("spectrum", …)` or `draw("visualizer", …)`, gets `(g, s)` and reads `s.width` and `s.height`. With the wrong ones nothing is drawn and no error is shown.

**Check:** the preview shows the main window twice. On the left a song is playing, on the right it is paused, and some switches are on so their `:on` drawings show. The parts sheet shows every state of every button side by side. The song is at about a third unless you give `check` another place, and scripts see `player.status` as `"playing"` in both. Motion is frozen in it, and anything a script eases or animates shows its first frame, so check that each moving part sits exactly on its place in the body, that pivots are on their pivots, and that the two states differ where they should.

## 5. Make every control look and feel real

- Each button has at least a normal and a `:pressed` drawing. Pressed means the cap sits lower: shift it 1 unit down, darken it, shrink its shadow. Toggles also get `:on`, usually with a lit lamp or a lit legend.
- Text on the object goes in `text.<name>` parts, which is also the way to do lettering without turning it into paths. Their `font` must be a name from the skin's `fonts`, and `"bold"` only works inside a script's `g.text`: `"text.brand": { "frame": […], "text": "STEREO", "size": 7, "color": "#C8C8C8", "align": "center" }`. Song text uses `{title}` (the song's name), `{artist}`, `{song}` (artist and name in one line), `{elapsed}` and the others. Add `"scroll": true` where a long name won't fit. The ready-made `title`, `clock` and `spectrum` parts work too, with a `color` and `size`, but they keep the standard Winamp lettering unless you draw them with `draw("clock", (g, s) => …)`. The ready-made bars are thin and low in a small frame. For bars that fill it, draw them yourself from `Math.sqrt(player.levels[i])`. Whatever you use, it must look printed or lit on the object's own screen or label.
- The small visualizer is the `spectrum` part or a `canvas` of your own. Size and style it to belong to the object: a slit of bars behind smoked glass, lights around a dial, a needle.
- Add `sounds` if you have fitting ones. Don't generate noise for it.

## 6. Dress the other windows

The playlist, library, video, dialogs and menus keep their standard arrangement, and that is fine. They must look like they came in the same box:

- The `colors` from step 2, checked in the full preview. Every window should read as the object's material, with text you can read.
- `"corners"` to match the object, sharp or round.
- A `window` background if the object's body has a texture or panel look: a small SVG with `tile` for grain and patterns, or with `slice` for a panel with a rim. Grain in a sliced picture stretches into streaks. `window` also goes behind the notification and the visualizer, so with a light background give `window.notification` and `window.visualizer` dark art of their own. Set `casing`, `trim`, `tray`, `capSocket` and `grip` to `"none"` if their silver shading fights it.
- `transport`-like families that still appear there (`cap`, `scrollKey`, `windowKey`) follow `buttons`. Draw `cap` and `cap:pressed` in the object's button style if the defaults look out of place.

Then add a big visualizer that shows the object or something it makes, moving with the music. People see it in the visualizer window and in fullscreen. `draw("visualizer", (g, s) => …)` in the script is the quick way. A Metal shader listed in `visualizers` looks better and is what people get first when the skin has one (search skin-guide.md for "Visualizers"). In the picture of every window, a shader is shown as a separate black tile at the bottom right. The Visualization window there shows what `draw("visualizer", …)` draws, or without one the small analyzer enlarged. Don't use `half` or other Metal type names for variables.

## 7. Compare up close and refine

A first pass always looks flatter and emptier than the picture. This step is where the skin becomes good, so don't skip it.

`zoom` into the same region of the reference picture and of your player preview, one region at a time: each corner, each group of controls, each moving part. For each pair, write down what the picture has that your drawing lacks. Typical findings: a shadow that is missing or too weak, a surface that is still flat, a highlight in the wrong place, a part that is too big, too small or in the wrong spot, a detail left out, a color that is too saturated or too gray, lines that are too thick.

Without a reference picture, zoom into your preview alone and judge each region against the real thing as you know it: would this pass as a product photo, or does it look like a diagram?

Fix everything you found, check, and compare again. Do at least two rounds. Stop when the two cuts look like the same object under the same light.

## 8. The final check

Run `check` and look at all three pictures: the player close-up, every window, and the parts sheet. `check` also prints `Standard look in your layout:` with the parts you placed that the player still draws its own way. Give each one artwork or a `draw`, or replace it with a `button.<name>` or `text.<name>`.

Compare the player close-up with the reference picture one last time and go through this list honestly. Fix what fails, then check again.

1. Would a stranger name the object from the main window alone?
2. Is the window the object's shape, with nothing rectangular around it that the object doesn't have?
3. Is there any standard Winamp button, title bar, menu strip or blue display left in the main window?
4. Does every part have a gradient, a light edge, a dark edge and a shadow, all from the same light?
5. Does every control on the object do something, and is every "must have" job from step 1 on the object?
6. Does something move while music plays, and does the seek part show how far the song is?
7. Are the title and time readable where they sit?
8. Do the playlist and library look like they belong to it?
9. Does `check` end with `The skin works.`?

Then install it, as SKILL.md says, and tell the person which part of the object does what.
