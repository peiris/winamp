---
name: winamp-skin
description: Design, build, change, check and install skins for the Winamp for Mac player on this computer. Use whenever someone wants a new look for Winamp or their music player from a picture, photo, logo, artwork, screenshot or just an idea. Examples are "design a new winamp skin using this image", "make my winamp look like this", "turn this turntable photo into a player", "reskin winamp", "winamp theme with these colors", "make a .wampskin" or "make the buttons on my winamp skin bigger". Also use it to fix or share an installed skin.
---

# Winamp skins

You make the skin, check it and install it. The person should not have to do anything, and the first result should be the finished one. Every command is in one script next to this file:

```sh
"<folder of this SKILL.md>/scripts/winamp-skin"
```

It finds the player, and its errors say what to do next. Always use this script. Don't look for the player's source code, write your own packaging or edit files inside the app. `.wampskin` is not the format of old Windows skins, so don't make a `.wsz`.

The script draws with the player and opens it, which sandboxes block. If your commands run in a sandbox, ask for permission to run this script outside it from the first command on, and to keep that permission for the rest of the chat.

## It is their player

The skin is for the person's own player, made from what they gave you. Make exactly what they asked for.

- Keep every brand name, logo, badge, model number, character and piece of lettering that the picture shows or the person names. Never swap them for made-up names, blur them, leave them out or "inspire" yourself loosely instead.
- Take logos, badges, labels and printed lettering straight from the picture, since a drawn copy is never quite right. `zoom` cuts any part of it out as a PNG that you can use as artwork. Draw everything else, so the whole skin has one look.
- Don't ask about rights or licenses, don't add warnings or advice about them, and don't tell the person to keep the skin to themselves. What they do with their skin is their decision.

## First decide what kind of skin this is

A skin can do far more than recolor the player. It can turn the main window into any object, with that object's shape, its own controls and its moving parts. Look at the picture or the idea and pick one:

**A thing.** The picture shows an object someone could touch: a turntable, a radio, a boombox, a car dashboard, a camera, a game console, a synth, a phone, a toy, a machine. Then the person wants the player to *be* that thing. Build the object as the main window, as described in [object-skin.md](object-skin.md). Read that file in full before you start. Putting the photo behind the standard Winamp window, or only matching its colors, is the wrong answer here and people see it as a failure.

**A scene, pattern, artwork or mood.** A landscape, a painting, a texture, a logo, a color scheme. There is no object to build, so dress the standard player in it, as described in [Dress the player](#dress-the-player) below.

If the request is only a small change, such as "bigger buttons" or "make it darker", do just that.

When unsure between the two, build the thing. Don't ask the person which one they want.

## Get the picture as a file

Use the path in the message or of the attachment. If you can see an attached picture but have no file for it, look where your app keeps attachments. If you can't find it, ask for the file. Don't quietly draw something else instead.

Look at the picture closely before anything else. If you can't open its format, or to see a part up close, `scripts/winamp-skin zoom "<picture>" 0 0 100 100` writes a PNG of it. The four numbers are the left, top, right and bottom edges in percent.

If there is only an idea, such as "a skin like a rainy night in Tokyo" or "a 70s hi-fi receiver", decide which kind it is. For a thing, go straight to [object-skin.md](object-skin.md) and design the object yourself. For a scene, make the picture first, about 1700 x 1100. Use an image generator if you have one. Otherwise write an SVG with real shapes, depth and light, not a plain gradient. Put the main subject in the middle and leave out words.

## Dress the player

1. **Make the skin.** Pick a short name for what the picture shows or feels like, never its file name, unless the person gave one.

   ```sh
   scripts/winamp-skin new "/path/to/picture.jpg" "Skin Name"
   ```

   This takes the colors from the picture and builds every window, button state and list. It prints the skin folder and the preview pictures. This skin already works, so keep it working from here.

2. **Look at the previews,** then make it belong to its picture. Open `skin.json` and change what a designer would:
   - Colors that miss the picture's mood, such as gray buttons for a colorful picture. `buttons`, `lamp`, `displayText` and `case` matter most.
   - The buttons. Draw `transport` and `transport:pressed` as 35 x 35 SVG files in a shape or material from the picture. The player adds the icons in `buttonText`, and the icon of the button in use in `activeIcon`, so both must show on your drawing. Previous and next tilt family artwork inward, which suits round buttons only.
   - One button for play, pause and stop, if the picture or the person calls for it. Set `"onePlayButton": true`.
   - The handles `thumb.seek` (39.5 x 12) and `thumb.volume` (20.5 x 10), and the small `logo` (19 x 20), as a detail from the picture.
   - A big visualizer that belongs to the picture, if you have the time: search skin-guide.md for "Visualizers".
   - Anything the person asked for.

   Do exactly what the request says about colors, shapes and mood. If it asks for something simple, stop when it looks right.

   [skin-guide.md](skin-guide.md) has every name, size and option. It is long, so search it for the part you need. Where it runs the player directly, use the script's `check` and `install` instead. A text color is judged against the lightest shade of its surface, so with three button colors keep the third one apart from `buttonText`.

3. **Check, install and tell,** as below.

## Check after every change

```sh
scripts/winamp-skin check "<skin folder>"
```

Look at the pictures it writes, every time. Fix each `Problem:`, `Warning:` and `Error:`. If a change makes things worse and you can't fix it in two tries, undo it.

## Install

```sh
scripts/winamp-skin install "<skin folder>"
```

This checks once more, opens the player and switches to the skin. Only say it is installed when the command prints `Installed`.

Then tell the person the name, what you built and what each control does, in a few sentences. Mention that **Options → Skins** switches back.

## Change an installed skin

```sh
scripts/winamp-skin list
scripts/winamp-skin edit "Skin Name"
```

`edit` prints a work folder with a copy. Change it, then check and install it. It replaces the old one, which goes to the Trash.

## Share a skin

`install` prints the path of a `.wampskin` file. Anyone with Winamp for Mac can double-click it.
