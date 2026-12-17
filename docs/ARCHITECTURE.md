# Architecture

DimSync is a SwiftUI menu-bar app wrapped around one small state machine.

```
App/                      SwiftUI menu-bar shell
Packages/DimSyncCore/     logic, hardware adapters, unit tests
```

## The pieces

| Piece | File | Job |
|---|---|---|
| `LinkController` | `LinkController.swift` | All policy. Decides when the keyboard goes off and what level comes back. |
| `SystemDisplay` | `SystemDisplay.swift` | Reads the built-in display's brightness and reports changes. |
| `SystemKeyboard` | `SystemKeyboard.swift` | Reads and sets the built-in keyboard backlight and reports changes. |
| `UserDefaultsLinkStore` | `Hardware.swift` | Persists the enabled flag and the level to restore. |
| `AppModel`, `AppDelegate` | `App/AppModel.swift` | Wires the pieces together, handles launch at login, wake and quit. |

`LinkController` only knows the hardware through the `DisplayBrightnessSource`,
`KeyboardBacklight` and `LinkStore` protocols, which is what lets the tests drive it with
fakes and a fake clock.

## The private APIs

macOS has no public API for either job, so both adapters use private frameworks:

- **DisplayServices** — `DisplayServicesGetBrightness` and
  `DisplayServicesRegisterForBrightnessChangeNotifications`.
- **CoreBrightness** — the `KeyboardBrightnessClient` class: `brightnessForKeyboard:`,
  `setBrightness:forKeyboard:` and `registerNotificationForKeys:keyboardID:block:`.

Both are loaded at runtime with `dlopen`, and every symbol and selector is checked before
use. If anything is missing the adapter reports `.missingAPI` and the app shows "Not
supported on this Mac" instead of crashing. Nothing links against the private frameworks
at build time.

`setBrightness:forKeyboard:` already fades with the system's own timing (500 ms to zero,
350 ms to any other level), so DimSync does no animation of its own.

## The rules

`LinkController` is level-triggered: every event makes it look at the current state and
act on that, never on the event's payload. Duplicate, late or out-of-order notifications
are therefore harmless.

- **Display at zero, keyboard lit:** remember the level, fade the keyboard off.
- **Display at zero, keyboard already off:** remember nothing. In a bright room macOS
  suppresses the backlight and it reads zero; saving that would restore "off" later.
- **Keyboard relit while the display is at zero:** that level becomes the one to restore,
  and the keyboard is put out again.
- **Display above zero, or DimSync paused or quitting:** restore the remembered level, if
  there is one, and forget it.

Two details keep this honest:

- **Settle window.** For 1.2 s after DimSync sets the keyboard, it trusts its own target
  rather than the reading, because the backlight may still be mid-fade. One check is
  scheduled for when the window closes, so a relight that landed inside it is still
  caught. These checks are capped so a keyboard that refuses to turn off cannot cause an
  endless timer loop.
- **Crash recovery.** The remembered level is written to `UserDefaults` for as long as the
  keyboard is being held off. A level found at launch means the last run ended without
  restoring it, so it is restored then.

The app also re-reads everything after wake and after a display reconfiguration, since
brightness can change during sleep with no notification.

## Concurrency

Everything runs on the main actor. The two system callbacks may arrive on other threads
and hop to the main actor before touching state. The project builds in Swift 6 language
mode with warnings treated as errors.

## Tests

`Packages/DimSyncCore/Tests` covers the controller's rules with fake hardware. The
adapters are thin and are exercised by running the app on a real MacBook; there is no way
to test the private APIs in CI.

```bash
make test
```
