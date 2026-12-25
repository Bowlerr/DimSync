<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Assets/Brand/lockup-on-dark.svg">
    <img src="Assets/Brand/lockup-on-light.svg" alt="DimSync" width="360">
  </picture>
</p>

<h1 align="center">Sync your keyboard backlight with your screen</h1>

<p align="center">
  DimSync is a free, open-source macOS menu bar app. It automatically turns off your
  MacBook’s keyboard backlight when screen brightness reaches zero. Brighten the screen
  and the keys fade back to their previous level.
</p>

<p align="center">
  <a href="https://github.com/Bowlerr/DimSync/releases/latest">Download DimSync for Mac</a> ·
  <a href="#homebrew">Install with Homebrew</a> ·
  <a href="#requirements">macOS 26 or later</a>
</p>

<p align="center">
  <a href="https://github.com/Bowlerr/DimSync/actions/workflows/ci.yml"><img src="https://github.com/Bowlerr/DimSync/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
</p>

## Install

### Homebrew

```bash
brew install --cask bowlerr/tap/dimsync
```

### Download

Get `DimSync-x.y.z.dmg` from the [latest release](https://github.com/Bowlerr/DimSync/releases/latest),
open it, and drag DimSync to Applications.

### First launch

DimSync is not yet notarised by Apple, so macOS blocks it the first time you open it,
whichever way you installed it. To allow it:

1. Open DimSync. macOS refuses to open it. Dismiss the message; don't move the app to
   the Trash.
2. Open **System Settings › Privacy & Security** and scroll to **Security**.
3. Next to the message about DimSync, click **Open Anyway** and confirm.

You only do this once. If you prefer Terminal, this does the same thing for this one app:

```bash
xattr -dr com.apple.quarantine /Applications/DimSync.app
```

DimSync then appears in the menu bar. Tick **Launch at Login** in its menu if you want it
to start with your Mac. This is off by default.

The menu-bar icon is solid while DimSync is watching, faded while it is holding the
keyboard light off or paused, and a warning triangle if your Mac isn't supported.

## What it does

### Why does my MacBook keyboard stay lit when the screen goes black?

macOS lets you adjust screen brightness and keyboard brightness separately. If you turn
the display all the way down to listen to music in the dark, the keys can stay lit.

To try DimSync, make sure **Enabled** is ticked in its menu and the keyboard backlight
is on.

1. Hold down the key that lowers screen brightness until the display goes black. The
   keyboard light fades out and stays off, even if you press a keyboard brightness key.
2. Raise the screen brightness one step. The keyboard backlight returns to the level
   it was at before the screen went dark.

### Does keyboard brightness follow every change in screen brightness?

No. If you dim the screen from 100% to 25%, macOS still controls the keyboard light.
DimSync only takes over at zero. If you pause or quit DimSync while the screen is dark,
it restores the previous keyboard brightness.

## Requirements

- macOS 26 or later
- A MacBook with a built-in backlit keyboard

Tested on a MacBook Pro 16-inch (M4 Pro) running macOS 27.2. The app is a universal
binary, but other models, and Intel Macs in particular, are unverified. If you try it on
another Mac, please [open an issue](https://github.com/Bowlerr/DimSync/issues/new/choose)
and say whether it worked.

## How it works

macOS tells DimSync whenever the built-in display's brightness changes. DimSync compares
the new value with zero and, when it crosses that line, asks macOS to fade the keyboard
backlight off or back to the level it remembered. There is no polling and no key
interception, so it uses no measurable CPU while idle.

More detail is in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Privacy

- **No permissions.** DimSync does not ask for Accessibility, Input Monitoring or anything
  else, and does not read your keystrokes.
- **No network.** It makes no connections of any kind. There is no update checker, no
  analytics and no crash reporting.
- **No data.** It stores two settings on your Mac: whether it is enabled, and the keyboard
  level to restore.

## Limitations

- **It relies on private Apple APIs.** macOS has no public way to read display brightness
  changes or set the keyboard backlight, so DimSync uses two undocumented system
  frameworks. A macOS update can break it. If that happens it shows "Not supported on this
  Mac" and does nothing, rather than misbehaving. For the same reason it cannot be
  distributed on the Mac App Store.
- **Built-in display and keyboard only.** External monitors and external keyboards are
  ignored. With the lid closed, DimSync does nothing.
- **In a bright room nothing visible happens.** macOS already keeps the keyboard light off
  in bright surroundings, so there is nothing for DimSync to turn off or restore.

## Troubleshooting

**The keyboard light doesn't change when I turn the screen off.**
Check that **Enabled** is ticked in the menu, and that the screen is at zero rather than
its dimmest lit step. If the keyboard light was already off, for example in a bright room,
there is nothing to change.

**The keyboard light came back at a different level.**
DimSync restores the level the light was at when the screen went dark. If macOS's own
auto-brightness then adjusts it for the room, that is macOS, not DimSync.

**The keyboard light is stuck off.**
Quit DimSync from its menu; it restores the light as it exits. Then press the keyboard
brightness key. If this happens, please report it.

**The menu says "Not supported on this Mac".**
The line underneath says why. On a Mac with a backlit keyboard this usually means a macOS
update changed something; please open an issue with your Mac model and macOS version.

## Uninstall

1. Untick **Launch at Login** in the DimSync menu, then choose **Quit DimSync**.
2. Delete DimSync from Applications, or run `brew uninstall --cask dimsync`.
3. Remove its two saved settings:

   ```bash
   defaults delete io.github.bowlerr.DimSync
   ```

## Building from source

You need Xcode 26 or later. Nothing else.

```bash
git clone https://github.com/Bowlerr/DimSync.git && cd DimSync
```

```bash
make install
```

That builds a release copy signed to run on your Mac, copies it to `/Applications` and
opens it. `make test` runs the unit tests. You can also open `DimSync.xcodeproj` in Xcode
and press Run.

## Contributing

Bug reports and compatibility reports from other Mac models are the most useful
contribution. See [CONTRIBUTING.md](CONTRIBUTING.md). To report a security problem, see
[SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
