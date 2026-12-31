# Winamp plug-ins

A plug-in is a folder whose name ends in `.wampplugin`, kept in `~/Library/Application Support/winamp/Plugins`. Choose **Options → Plug-ins → Open Plug-ins Folder** to find it, and **Reload Plug-ins** after you change a file.

```text
Hello.wampplugin/
  plugin.json
  plugin.js
```

`plugin.json` describes the plug-in. Only `name` is required.

```json
{
  "name": "Hello",
  "version": "1.0",
  "author": "You",
  "about": "Shows the name of each song.",
  "hosts": ["api.example.com"]
}
```

`plugin.js` runs inside the player in a bare JavaScript engine. It has no files, windows or network of its own. Everything goes through the `winamp` object. A call that runs longer than a quarter of a second is stopped.

```js
winamp.on("track", () => winamp.flash("Now: " + winamp.track.title));
winamp.menu("Skip This One", () => winamp.next());
```

## What a plug-in can read

| Value | Meaning |
| --- | --- |
| `winamp.status` | `"playing"`, `"paused"`, `"loading"` or `"stopped"` |
| `winamp.track` | `null` when stopped, or `title`, `artist`, `name`, `album`, `url` and `duration` in seconds |
| `winamp.position` | Seconds into the song |
| `winamp.volume` | 0 to 100 |
| `winamp.station` | The song a radio station announces, or an empty string |

## Events

`winamp.on(event, handler)` listens for one of these.

| Event | When |
| --- | --- |
| `start` | The plug-in was turned on or reloaded |
| `track` | A new song began |
| `play`, `pause`, `stop` | Playback changed |
| `station` | A station announced a new song, passed as the argument |
| `tick` | Once a second |

## What a plug-in can do

| Call | Effect |
| --- | --- |
| `play()`, `pause()`, `stop()`, `fadeStop()`, `next()`, `previous()` | The transport buttons |
| `seek(seconds)`, `setVolume(percent)` | Move in the song, set the volume |
| `enqueue(address)` | Add an `http` or `https` address to the playlist |
| `flash(text)` | Show a line in the player's display |
| `menu(title, handler)` | Add an item under the plug-in's name in **Options → Plug-ins**, up to 40 |
| `ask(title, placeholder)` | Ask for a line of text. Returns it, or `null` when cancelled |
| `store.get(key)`, `store.set(key, value)` | Keep small values between launches |
| `setTimeout(handler, milliseconds)`, `clearTimeout(id)` | Run something later |
| `fetch(address, options, done)` | Call an `https` address whose host is listed under `hosts` |
| `effect(settings)` | Change the sound. Pass `null` to remove the effect |

`fetch` takes `method`, `headers` and `body` in `options` and calls `done(status, text)`. The status is 0 when the request could not be made. Answers are cut off at 1 MB.

`effect` takes any of `reverb` (0 to 100), `distortion` (0 to 100) and `delay` with `time` in seconds, `feedback` and `mix` (0 to 100). Effects apply to songs and stations that play through the equalizer, not to YouTube, Apple Music or streams the system player handles.

```js
winamp.effect({ reverb: 40, delay: { time: 0.3, feedback: 30, mix: 20 } });
```
