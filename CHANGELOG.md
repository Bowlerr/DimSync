# Changelog

All notable changes to DimSync are recorded here. Versions follow
[Semantic Versioning](https://semver.org).

## [1.0.0] - 2026-12-17

First public release.

- Fades the keyboard backlight off when the built-in display's brightness reaches zero,
  and restores its previous level when the display comes back.
- Keeps the keyboard light off for as long as the display is at zero.
- Restores the keyboard light on quit, on pause, and on the next launch after a crash.
- Menu-bar controls: Enabled, Launch at Login (off by default), About, Quit.
- Reports "Not supported on this Mac", with the reason, on Macs without a built-in
  backlit keyboard or where macOS no longer provides the brightness controls it needs.
