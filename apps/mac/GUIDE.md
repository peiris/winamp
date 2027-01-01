# Winamp guide

[Download and installation](../../README.md#how-to-install) · [Controls](#controls) · [Build and test](#build-and-test)

An independent macOS player based on the silver and blue Winamp Modern interface. Built in Swift with AppKit and AVFoundation. The minimum deployment target is macOS 14.

[Stacked player and playlist](Docs/stacked.pdf) · [Player](Docs/player.pdf) · [Song ticker and menus](Docs/ticker.pdf) · [Equalizer](Docs/eq.pdf) · [Visualization](Docs/visualization.pdf) · [Video controls](Docs/video-frame.pdf) · [Playlist](Docs/playlist.pdf)

The default 100% size is 354 × 164 points with the drawer closed. Saved settings keep their percentage. Drag the lower-right grip to extend the seek bar and display. The EQ panel stays centered. Open **Options → Scaling** for 100%, 125%, 150% or 200%. Scaling applies to the player, EQ drawer, playlist, library, video, visualization, popups and app dialogs. The playlist docks below the player and follows its width until detached or resized separately. The in-window menus use the skin, with mouse, arrow keys, Return and Escape support.

[Resized player and EQ](Docs/wide.pdf) · [Windowshade](Docs/shade.pdf) · [Wide Windowshade](Docs/shade-wide.pdf) · [Library](Docs/library.pdf) · [YouTube results](Docs/music-search.pdf) · [Options](Docs/options.pdf) · [Themes](Docs/themes.pdf)

[Playback icons](Docs/icons-150.pdf) · [Eject, PL and ML](Docs/panel-keys.pdf) · [Repeat track, shuffle and mute](Docs/icons-active.pdf) · [Active EQ and crossfade](Docs/eq-active.pdf)

## 3D controls

The silver controls, glass rims, lights, slider caps and recessed channels use 3D profiles swept into triangle meshes. The renderer computes lighting from surface normals and projects each part into the original front view. Pressing a key lowers the cap in its socket. Quartz draws the shaded triangles at the window's current backing scale. The main song ticker, compact Windowshade ticker and menu headings use vector strokes on the original logical grid. The main ticker advances nine units per character. Other scripts use native text shaping so international titles remain readable. Meter marks and control symbols use paths. The skin has no bitmap assets. [All 38 themes](Docs/palettes.pdf) use the same vector geometry.

### Color themes

Open **CONFIG → Color Themes** and click a name once to apply it immediately. The small left and right buttons cycle through themes. Use **↑** and **↓** to move one row, **Page Up** and **Page Down** to move one page, or **Home** and **End** to jump to the first or last theme. Each selection applies immediately and is saved automatically. [See the Grapes drawer](Docs/grapes.pdf).

The gallery follows the order of the four Winamp 5 Modern reference posts from Never Obsolete. Its final page shows Winamp Modern and the five additional Winamp palettes.

- [Part 1](https://never-obsolete.tumblr.com/post/190811661767/winamp-5-modern-skin-color-themes-part-1) includes Arctica, City Night, Blueberry, Amethyst, Rain Forest, MonoDark, Qwayke and NightVision.
- [Part 2](https://never-obsolete.tumblr.com/post/611224640699891712/winamp-5-modern-skin-color-themes-part-2) includes Bloods, Baby Jeans, Citrus, Blueberry and Cream, Clover, Toxic, MonoLite and HaXb0x.
- [Part 3](https://never-obsolete.tumblr.com/post/612673506240610304/winamp-5-modern-skin-color-themes-part-3) includes Bitter Lemon, Blue Martini, Dymunds, Sunflower, Rosemary, BubbleGum, Grapes and Good Ol' Winamp.
- [Part 4](https://never-obsolete.tumblr.com/post/613780191226003456/winamp-5-modern-skin-color-themes-part-4) includes Grapefruit, Powerpuff, Love Machine, Bullfrog, Blues, Halloween, Jeans and Coagulated.

The 32 Winamp 5 Modern themes use [Winamp Modern++ color presets](https://github.com/WACUP/Winamp-Modern-Skin/blob/14771ed2fa4960055a478f924d0a22d74dd966a8/xml/color-presets.xml) under the [MIT license](Assets/Modern-License.txt). The renderer applies the presets separately to the surface lighting, keys, title bar, display, ticker, meters and lists. The app adjusts low-contrast control text for readability.

### Skins

Skins are folders with a `skin.json` file and optional artwork, shared as `.wampskin` files. Double-click a skin or drop it on the player to install it, then switch between skins under **Options → Skins** or in the color themes list. **Import Skin…** installs any `.wampskin`, `.wsz` or `.wal` file you downloaded. **Pick a Part** copies the skin name of anything you click. The player redraws as skin files are saved. Skins can reshape every window and add buttons, motion, fonts, sounds and scripts. Classic `.wsz` skins convert when opened, and modern `.wal` skins convert without their compiled scripts. The [skin guide](SKINS.md) lists every color and part.

## Play music

Press **Command–F** to focus the Media Library search display. Choose **Songs** or **Videos** and type a query. Winamp requests suggestions from YouTube after a short pause and includes matching recently played YouTube titles. Pasted links bypass suggestions.

Click a suggestion to search immediately. With the keyboard, highlight a suggestion using **↑** or **↓** and press **Return** or **Tab** to search. **Tab** with no selection searches the first suggestion. **Escape** dismisses the [suggestions dropdown](Docs/suggestions.pdf) without changing your text. Press **Return** with no suggestion selected or click the magnifier to search for exactly what you typed. Click **×** to clear the search.

Double-click a result or press **Return** to play from that row. Winamp puts the displayed results in the playlist, preserving their sort and filter order. **Previous**, **Next**, automatic advance, shuffle and repeat use that playlist. A new search leaves the current playlist playing until you start a result. Playing multiple selected rows queues just those rows. Use **Shift–Return** or **Enqueue** to append only the selection.

Paste a YouTube or YouTube Music URL in the same field and press **Return** to play it. A link with a video ID plays that item, including its start time. A public `/playlist?list=…` URL expands into the queue. Winamp saves watch URLs and resolves fresh playback URLs when you play each item. YouTube Music access is anonymous. Account-only or restricted items may be unavailable. The app has no account synchronization or offline download.

**Online Media → NetEase Music** searches the catalog of NetEase Cloud Music. Open it to see its Hot, New, Rising and Original charts, which play like any playlist. A song, album or playlist link from `music.163.com` works in the search field and in **File → Play URL**, and a playlist or album link expands into the queue. Songs play as 320 kbps MP3 through the equalizer.

Many songs there need a NetEase VIP membership. Choose **Sign In…** under the charts, or **File → NetEase Cloud Music → Sign In…**, and sign in on NetEase’s own page. Your playlists then appear below the charts, and the songs in your membership play. Winamp keeps only the sign-in cookie, in WebKit’s storage on this Mac, and sends it to NetEase alone. **Sign Out** deletes it. Without an account, **Show Playlists of a Profile…** lists the public playlists of a profile number or link. When a playlist reaches a song that NetEase won’t play for you, Winamp goes on to the next one. Free songs are saved for playing offline, like those from YouTube. Previews and paid songs are not.

Drop audio files onto the player to start them or onto the playlist to enqueue them. Open an M3U, M3U8, PLS, XSPF or CUE file from **File → Open Playlist**. A CUE sheet lists the songs inside one long recording. The app saves playlists as UTF-8 M3U8. Control-click or right-click the eject button to enter a URL. Shift-click it to open a directory.

Winamp plays these files:

| Kind | Extensions |
| --- | --- |
| Sound | mp3, mp2, mp1, m4a, aac, alac, flac, wav, aif, aiff, aifc, caf, au, snd, ogg, oga, opus, wma, ape, wv, tta, ac3, dts, mka, amr, dsf, dff |
| Tracker music | mod, xm, s3m, it, mptm, mtm, 669, stm, ult, med, okt, far, amf, dmf, psm, umx |
| Game music | nsf, nsfe, spc, gbs, vgm, vgz, gym, hes, kss, ay, sap |
| MIDI | mid, midi, rmi, kar |
| Video | nsv, mp4, m4v, mov, mkv, webm, avi, wmv, asf, flv, mpg, mpeg, vob, ts, m2ts, mts, 3gp, ogv |

A game music file with several songs adds each one. Files with copy protection don’t play.

The file dialogs use the Media Library skin. Double-click a folder to enter it, use **Up** to go back a level, or type a folder path and press **Go**. Shift-click selects a range and Command-click toggles single items. In the folder dialog, select folders and click **Open** or **Add**. With no selection the button uses the current folder. The save dialog asks before replacing an existing playlist.

Double-click a bookmark or radio station to play it. Use **File → Play Bookmark → Add current as bookmark** to save the current item. The app starts with 18 editable station bookmarks. **Online Media → Radio Browser** fetches the most popular stations, and its search field finds others by name. Pick a country in the pane above the list to see that country’s stations, and search within it. A country name typed in the search field works too, so “sri lanka” lists that country’s stations and “jazz france” finds French stations with jazz in their name. The search field searches the section you have selected: only **YouTube** searches YouTube, and a local section such as **Audio** or **Bookmarks** narrows its own list. **Online Media → SHOUTcast** lists the most popular SHOUTcast stations, and its search field finds others. Pick a genre and a subgenre in the panes above the list to browse that genre, and type in the search field to narrow it. Stations marked TV send NSV video, which opens in the video window. **Online Media → Internet TV** lists free live channels from the iptv-org directory, with those SHOUTcast TV stations. Pick a country or a category in the panes above the list, or type in the search field to find a channel by name, country or category. A channel plays in the video window. The player shows the song a station announces. Live station availability varies.

The app remembers the queue, selected item, bookmarks, local library, recent history, volume, EQ presets and window frames in `~/Library/Application Support/winamp/Library.json`. Playback starts stopped on launch. User audio stays at its original path.

## Controls

Open **Help → Keyboard Shortcuts** or press **F1** for the playback, window, playlist and equalizer keys. On a Mac, use **Option** for Winamp’s Alt and **Control** for Ctrl. If the top row controls brightness, use **Fn–F1**. The bindings follow the [Winamp keyboard reference](https://git.chrischro.me/ChrisChrome/winamp/src/branch/community/Src/Winamp/resource/TIPS.TXT). The Modern drawer hosts the classic equalizer keys. Visualization and skin commands use the built-in visualizer and color themes. A second player opened with Control–Option–N uses temporary settings and leaves the first player's library and global shortcuts alone.

Use **Option–G** or click inside the EQ to focus it. The number row raises each band and Q through P lower the corresponding bands. Grave accent and Tab adjust the preamp. N toggles EQ, A toggles Auto and S opens presets. Click back in the main player to restore S for shuffle and R for repeat.

In the playlist, L, Shift–L and Control–L append files, folders and URLs. Use Option–Up or Option–Down to move a selection. Control–Delete keeps only the selected rows. Option–Delete removes unavailable local entries from the queue. Control–E changes playlist locations without renaming files on disk. Control–W toggles the active playlist's Windowshade independently of the player.

| Control | Behavior |
| --- | --- |
| Mac media keys | Previous, play or pause, next when macOS routes playback to Winamp |
| F7, F8, F9 | Previous, play or pause, next in Winamp, including during search entry |
| F10, F11, F12 | Mute, lower or raise Winamp volume when delivered as regular function keys |
| Z, X, C, V, B | Previous, play or restart, pause or resume, stop, next |
| Left / Right | Seek five seconds |
| Up / Down | Adjust volume in the player, move selection in a list |
| Control–Option–Up / Down | Adjust volume across macOS when global hotkeys are available |
| S, R | Shuffle and cycle repeat through off, playlist and track |
| J, Control–J | Jump to a file or time |
| Shift–V, Control–V | Fade to stop or stop after this track |
| Option–E, Option–L, Option–G | Toggle playlist, library and CONFIG |
| Command–L, Command–O, Command–S | Open a URL, open files, save the queue |
| Double-click the title bar | Toggle the main player's windowshade |
| Click the clock | Switch elapsed and remaining time |
| Click the analyzer | Cycle spectrum, waveform and off |
| Drag a title bar | Move a window. Drag the player to move attached windows. Shift suppresses snapping. |
| CONFIG | Equalizer, balance, local crossfade, saved presets, scale and theme |
| PL | Playlist editor with selection, reordering, sort, add, remove and playlist management |
| ML | Media Library with search, bookmarks, radio, library and playback history |

Winamp registers with [macOS Now Playing](https://developer.apple.com/documentation/mediaplayer/mpremotecommandcenter) for background playback controls and seeking. The [Mac keyboard settings](https://support.apple.com/en-la/102439) determine whether to hold **Fn** for standard function keys. The speaker keys control system volume. A system shortcut assigned to a function key takes precedence.

[Player and equalizer during playback](Docs/playing.pdf)

### Equalizer and playback sources

Click **ON** or the LCD's **EQ** indicator to toggle the equalizer. Drag the preamp or individual bands, scroll over a slider to adjust it, or double-click to reset. Click the +12, 0 or −12 dB label to set all ten bands while leaving the preamp unchanged. Double-click balance to center it. The crossfade arrows adjust the duration when crossfade is on.

| Source | EQ and balance | AUTO and crossfade | Visualization |
| --- | --- | --- | --- |
| Local file | Ten bands, preamp and stereo balance | AUTO recalls gains by file. Crossfade overlaps adjacent local tracks. With crossfade off, the next local song follows without a gap. | Live FFT or waveform |
| Radio and TV | Ten bands, preamp and balance, except on the few stations whose samples macOS doesn’t supply. | Unavailable | Live when sample data is available |
| YouTube Music | Ten bands, preamp and balance with compatible AAC audio | Unavailable | Live FFT or waveform when samples are available |
| NetEase Cloud Music | Ten bands, preamp and balance | Unavailable while streaming. Saved songs crossfade. | Live FFT or waveform |

Audio continues when you hide or minimize the app. Video files and TV stations open the native video window. Close it to keep only the sound. Use **VIDEO/VIS** to open it again, or when YouTube supplies a video stream. The video footer has Play and Pause, an elapsed or remaining time display, 1× and 2× window sizes, a seek bar for timed tracks, and **Open on YouTube** for YouTube tracks. For a track with separate AAC audio, the video runs muted and follows the existing audio clock. This keeps the EQ and analyzer active when you open or close the video window. When no video is available the button opens the visualization. The analyzer reads both channels after equalization. It matches buffered audio to the playback time and uses the sample rate to locate frequency bands. The oscilloscope shows the stronger channel. If a stream supplies no audio samples, the bars stay empty. Right-click the analyzer to check its mode. Live streams may lack seeking.

### Visualizations

Choose them under **Options → Visualization**, or right-click the picture in the visualization window. Double-click it for fullscreen. The window opens with Milkdrop. Click it, or the small display in the player, to go through Spectrum Analyzer, Oscilloscope, the skin’s own visualizations, Winamp Classics and the Milkdrop scenes. While the window is closed or shows a video, clicking the small display only switches between Spectrum Analyzer and Oscilloscope. **Off** is only in the menu. In fullscreen, press **N** for the next scene.

- **Analyzer Options** colors the bars Normal, Fire or Line, switches to thin bands, hides the peaks, and sets how fast bars and peaks fall.
- **Oscilloscope Options** draws the waveform as lines, dots or solid.
- **Winamp Classics** has eleven visualizations modeled on the ones that came with Winamp: Random Intelligent Visualization, Scrolling Voiceprint, Spectrum and Voiceprint, Spectrum and Oscilloscope, Stereo Voiceprint, Dot Fountain, Dot Plane, 3D Spectrum, VU Meters, Trippy Picture and Superscope. They are new versions, and AVS or MilkDrop preset files don't load.
- **Milkdrop** has its own scenes, and a skin can bring more visualizations.
- **MilkDrop Presets** plays real `.milk` presets through projectM. Choose **Open Presets Folder** and put a preset pack there, such as [Cream of the Crop](https://github.com/projectM-visualizer/presets-cream-of-the-crop). With no presets it shows projectM's own picture.
- **AVS Presets** plays Advanced Visualization Studio `.avs` presets, starting with the ones from the Winamp release. Presets that use Convolution, Texer II or Render/Text lack those effects.

Both kinds move to another preset every 30 seconds while music plays. **Next Scene** steps through them by hand.

### Output, fading and CDs

**Options → Audio Output** sends the sound to one device while the Mac keeps using another. **System Default** follows the Mac again. If the device is unplugged, the player uses the system default until it returns.

AirPlay speakers such as a Sonos or HomePod are chosen on the Mac, not in the player. **AirPlay Speakers…** sets the player to **System Default** and opens the Mac's Sound settings, where you pick the speaker. Sound over AirPlay arrives about two seconds late.

**Options → Fading** fades the sound in on start, on pause and stop, after seeking and at the end of a song, each on its own switch and all with the one length chosen below them. **Remove Silence Around Songs** skips silence quieter than −60 dB in the first and last ten seconds of a local file.

An audio CD appears in the Media Library under **Audio CD**. Play it from there, or choose **File → Audio CD** to rip it to FLAC, Apple Lossless, AAC, WAV or AIFF in `~/Music/Winamp`. Track names come from the disc as macOS shows it.

### Minibrowser

**View → Minibrowser** or **Option–T** opens a small browser. Type an address or a search in its field. A clicked link to a song, a station or a playlist plays in Winamp. It keeps no history or cookies after you quit.

### Plug-ins

**Options → Plug-ins** lists the plug-ins in `~/Library/Application Support/winamp/Plugins`. Each one is off until you turn it on, and the confirmation names the web addresses it may reach. Three come with the app: Sleep Timer, Effects and ListenBrainz. See the [plug-in guide](PLUGINS.md) to write one.

## Build and test

Run these from `apps/mac` on macOS with Xcode 26 or newer installed.

```sh
scripts/build.sh
open dist/Winamp.app
scripts/test-model.sh
scripts/check.sh
scripts/check.sh --online
```

The first build takes several minutes, because `scripts/codecs.sh` downloads and compiles the decoders into `.build/codecs`. It needs `cmake`. `scripts/sparkle.sh` downloads [Sparkle](https://sparkle-project.org/) into `.build/sparkle`. Later builds reuse them. The build script compiles the Icon Composer document into Assets.car and an ICNS fallback and signs the app. The output is a universal app for Apple silicon and Intel. The check script builds a separate bundle in .build, uses isolated settings and writes window captures there. The online check plays a muted non-music clip and reads station metadata. Tests do not change the host pointer or register global shortcuts.

`python3 scripts/check_netease.py` plays NetEase Cloud Music for real in the bundle that the check script built. It is muted and has a temporary home folder, so the settings of an installed Winamp stay as they are.

To regenerate the zoomable previews, run `scripts/check.sh --previews` and then `python3 scripts/previews.py` with pypdf 7 installed. The second step preserves the original triangle meshes during PDF export. Building and running the app requires no Python packages.

### Public download page

[Winamp](https://winampformac.com/) is a Next.js site in `apps/web`. Switch between the player, playlist and YouTube library, and choose a theme to preview it.

To work on the page, install Node.js and [pnpm](https://pnpm.io/), then run `pnpm install` and `pnpm dev` from the repository root.

To add a fresh build to the page, install [pipx](https://pipx.pypa.io/) and run these commands from `apps/mac`. `scripts/dmg.py` lays out the disk image window.

```sh
scripts/build.sh
pipx run dmgbuild==2.0.0 -s scripts/dmg.py Winamp dist/Winamp.dmg
scripts/notarize.sh
scripts/site.sh
```

`scripts/build.sh` signs with the Developer ID certificate of team 2DRA3464QW when it is in the keychain, and ad hoc otherwise. `scripts/notarize.sh` needs that certificate and an app-specific password, stored once with `xcrun notarytool store-credentials Winamp --team-id 2DRA3464QW`.

`scripts/site.sh` checks the signature, version, build number and architectures of the app in the disk image and copies it to `apps/web/public`. It also writes `appcast.xml` there, the feed that installed copies read once an hour and on **Check for Updates…**. A new build downloads in the background and installs when the app quits, unless the person turned that off in the update window. Build 21 is ad hoc signed, has no Apple notarization and can’t update itself. Copies built since then can.

When releasing a new build by hand, raise `CFBundleVersion` in `Info.plist` first, because an update is only offered when that number is higher than the installed one. When `CFBundleShortVersionString` changes too, so does the name of the disk image, so update the download details in `README.md`, `apps/web/lib/site.ts` and `apps/web/next.config.ts`. The disk image, feed and app stay out of Git.

Then deploy the site from `apps/web`:

```sh
pnpm run deploy
```

It builds the site, uploads new and changed assets to the Cloudflare R2 bucket `winamp`, which is public at `assets.winampformac.com`, and deploys the pages to the Vercel project `peiris/winamp`. The assets are the skins, pictures, fonts, disk image, update feed and everything in the web player except its code. It needs the Cloudflare CLI, `cf`, signed in with `cf auth login`, and Vercel signed in with `npx vercel login`. The old addresses of the assets on `winampformac.com` lead to the new ones. DNS for the domain is on Cloudflare too.

### Automatic releases

Pushing a commit to `main` that changes anything in `apps/mac` starts [the release workflow](../../.github/workflows/release.yml). It numbers the build one above the build in the live update feed, or keeps `CFBundleVersion` from `Info.plist` when that is already higher, without committing the number back. It first runs `scripts/test-model.sh` and `scripts/check.sh` and stops without releasing when either fails. Then it builds, notarizes and checks the disk image on a GitHub Mac and uploads it and the update feed to the R2 bucket, without deploying the site. Then it makes a GitHub release tagged with the version and build such as `v1.0.29` and updates the cask in the [Homebrew tap](https://github.com/peiris/homebrew-winamp-tap).

The workflow reads these repository secrets:

- `DEVELOPER_ID_P12` and `DEVELOPER_ID_P12_PASSWORD`, the Developer ID certificate and its key exported from Keychain Access as a `.p12` file, in Base64, and the password of that file.
- `NOTARY_APPLE_ID` and `NOTARY_PASSWORD`, the Apple Account and an app-specific password for it.
- `SPARKLE_PRIVATE_KEY`, the output of `.build/sparkle/bin/generate_keys -x <file>`.
- `CLOUDFLARE_API_TOKEN`, with Workers R2 Storage Write on the account and Cache Purge on the zone.
- `TAP_DEPLOY_KEY`, the private half of a deploy key with write access to the tap.
- `CARGO_REGISTRY_TOKEN`, a crates.io API token.

PyPI needs no secret. It trusts the workflow through a [trusted publisher](https://docs.pypi.org/trusted-publishers/) for the repository `peiris/winamp` and the workflow `release.yml`.

The skins on the site also come in a light version at half the resolution, which `apps/web/scripts/skins.ts` makes. The web player downloads those first and gets the full ones when someone makes it larger on a Retina screen.

### App icon

<img src="../web/public/assets/icon.png" width="128" alt="Winamp app icon">

The [Icon Composer document](Assets/AppIcon.icon) uses the same midnight background in the default and dark icon styles.

## Reference and scope

- The [linked WinAmp guide](https://www.ux1.eiu.edu/~bbeakley/howto/winamp/winamp1.htm) establishes the two-window arrangement, bookmarks workflow, global volume shortcuts and stopped startup.
- The [Winamp Desktop manual](https://support.winamp.com/winamp-desktop-player-for-windows) and [Winamp shortcut reference](https://git.chrischro.me/ChrisChrome/winamp/src/branch/community/Src/Winamp/resource/TIPS.TXT) informed the queue, shortcuts and window behavior.
- The [Winamp Modern EQ script](https://github.com/WACUP/Winamp-Modern-Skin/blob/14771ed2fa4960055a478f924d0a22d74dd966a8/scripts/eq.m) defines the three gain labels and original band centers.
- Layout and proportions follow [WACUP Winamp Modern++](https://github.com/WACUP/Winamp-Modern-Skin/tree/14771ed2fa4960055a478f924d0a22d74dd966a8). The upstream [license](Assets/Modern-License.txt) is included. The [app icon](Assets/AppIcon.icon) adapts the [Winamp SVG](https://commons.wikimedia.org/wiki/File:Winamp-logo.svg) with a white frame and a midnight background. See the [icon credits and license](Assets/Icon-Credits.txt). Winamp and YouTube belong to their respective owners.
- Native YouTube Music search, playlists and stream selection adapt [ytms and YTMKit](https://github.com/kasvith/ytms/tree/798fdf0766fc1d0ad86166fef9269726a9a2c3aa/Sources/YTMKit) by Kasun Vithanage. The [MIT license](Assets/ytms-License.txt) is included. These endpoints are unofficial and can change. The player uses AVFoundation with the AAC or HLS URLs supplied by YouTube.
- The NetEase Cloud Music requests adapt [provider-netease](https://github.com/cliamp/provider-netease) and the lyrics search of [cliamp](https://github.com/bjarneo/cliamp) by Bjarne Øverli. The [MIT license](Assets/cliamp-License.txt) is included. These endpoints are unofficial and can change too.
- Old skins are enlarged with the `realesr-animevideov3` model, and a version trained further on generated player artwork, from [Real-ESRGAN](https://github.com/xinntao/Real-ESRGAN) by Xintao Wang and others. The [BSD 3-Clause license](Assets/Real-ESRGAN-License.txt) is included.
- The [Radio Browser API](https://docs.radio-browser.info/) and the [SHOUTcast directory](https://directory.shoutcast.com/) supply station listings, and the [iptv-org directory](https://github.com/iptv-org/iptv) supplies the TV channel listings. No station audio or video is bundled.
- Formats that macOS can’t read, and NSV video, play through [FFmpeg](https://ffmpeg.org/) (LGPL 2.1 or later), [libopenmpt](https://lib.openmpt.org/) (BSD) and [Game_Music_Emu](https://github.com/libgme/game-music-emu) (LGPL 2.1 or later). They live in one replaceable library, `Contents/Frameworks/libcodecs.dylib`, and the app carries their licenses in `Codecs-License.txt`.
- MilkDrop presets play through [projectM](https://github.com/projectM-visualizer/projectm) 4.1.8 (LGPL 2.1), a separate replaceable library at `Contents/Frameworks/libprojectm.dylib`. AVS presets play through Nullsoft's Advanced Visualization Studio 2.81d (BSD), built from the copy that [MacAmp](https://github.com/alexrel/macamp) (MIT) patched for macOS. The analyzer's band table and the AVS presets also come from MacAmp. The app carries the licenses in `projectM-License.txt` and `AVS-License.txt`.
- Updates arrive through [Sparkle](https://sparkle-project.org/) (MIT). They are signed with the private key that Sparkle’s `generate_keys` keeps in the login keychain, and the app refuses any other. Without that key, installed copies can’t be updated, so back it up with `.build/sparkle/bin/generate_keys -x <file>`.

This implements the main player and common library workflows. It does not load Windows plug-in files, synchronize devices, or implement the original online services, every Windows preference, or every legacy menu and skin variation.
