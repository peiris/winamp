---
name: winamp-skin
description: Design, change, check and install skins for the Winamp for Mac player on this computer. Use whenever someone wants a new look for Winamp or their music player from a picture, photo, logo, artwork, screenshot or just an idea. Examples are "design a new winamp skin using this image", "make my winamp look like this", "turn this photo into a player theme", "reskin winamp", "winamp theme with these colors", "make a .wampskin" or "make the buttons on my winamp skin bigger". Also use it to fix or share an installed skin.
---

# Winamp skins

You make the skin, check it and install it. The person should not have to do anything. Every command is in one script next to this file:

```sh
"<folder of this SKILL.md>/scripts/winamp-skin"
```

It finds the player, and its errors say what to do next. Always use this script. Don't look for the player's source code, write your own packaging or edit files inside the app. `.wampskin` is not the format of old Windows skins, so don't make a `.wsz`.

The script draws with the player and opens it, which sandboxes block. If your commands run in a sandbox, ask for permission to run this script outside it from the first command on, and to keep that permission for the rest of the chat.

## Make a skin

1. **Get the picture as a file.** Use the path in the message or of the attachment. If you can see an attached picture but have no file for it, look where your app keeps attachments. If you can't find it, ask for the file. Don't quietly draw something similar instead.

   If there is only an idea, such as "a skin like a rainy night in Tokyo", make the picture first, about 1700 x 1100. Use an image generator if you have one. Otherwise write an SVG with real shapes, depth and light, not a plain gradient. Put the main subject in the middle and leave out words.

2. **Make the skin.** Pick a short name for what the picture shows or feels like, never its file name, unless the person gave one.

   ```sh
   scripts/winamp-skin new "/path/to/picture.jpg" "Skin Name"
   ```

   This takes the colors from the picture and builds every window, button state and list. It prints the skin folder and two preview pictures. This skin already works, so keep it working from here.

3. **Look at both previews,** then make it belong to its picture. Open `skin.json` and change what a designer would, usually two to five things:
   - Colors that miss the picture's mood, such as gray buttons for a colorful picture. `buttons`, `lamp`, `displayText` and `case` matter most.
   - The buttons. Draw `transport` and `transport:pressed` as 35 x 35 SVG files in a shape or material from the picture. The player adds the icons in `buttonText`.
   - One button for play, pause and stop, if the picture or the person calls for it. Set `"onePlayButton": true`, or place `transport.playPause` in a layout.
   - The handles `thumb.seek` (39.5 x 12) and `thumb.volume` (20.5 x 10), and the small `logo` (19 x 20), as a detail from the picture.
   - Anything the person asked for.

   Do exactly what the request says about colors, shapes and mood. If it asks for something simple, stop when it looks right.

   [skin-guide.md](skin-guide.md) has every name, size and option. It is long, so search it for the part you need. Read "Layout" there only if the person wants a different window shape or arrangement.

4. **Check after every change** and look at the previews again.

   ```sh
   scripts/winamp-skin check "<skin folder>"
   ```

   Fix each `Problem:`, `Warning:` and `Error:`. If a change makes things worse and you can't fix it in two tries, undo it.

5. **Install it.** This checks once more, opens the player and switches to the skin.

   ```sh
   scripts/winamp-skin install "<skin folder>"
   ```

   Only say it is installed when the command prints `Installed`.

6. **Tell the person** the name and what you took from the picture, in two or three sentences. Mention that **Options → Skins** switches back.

## Change an installed skin

```sh
scripts/winamp-skin list
scripts/winamp-skin edit "Skin Name"
```

`edit` prints a work folder with a copy. Change it, then check and install it. It replaces the old one, which goes to the Trash.

## Share a skin

`install` prints the path of a `.wampskin` file. Anyone with Winamp for Mac can double-click it.
