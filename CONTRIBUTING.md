# Contributing

Thanks for helping. DimSync is deliberately small: it links one thing to one other thing.
Changes that keep it that way are the easiest to accept.

## Most useful: compatibility reports

DimSync has been tested on one Mac model. If you run it on another, open an issue with
the bug-report template and say what happened, even if the answer is "it works".

## Code changes

1. Open an issue first for anything beyond a small fix, so we can agree on the approach.
2. Build and test with Xcode 26 or later:

   ```bash
   make test
   ```

3. Keep the build warning-free; warnings are treated as errors.
4. Behaviour lives in `LinkController` and is covered by unit tests. A change to the rules
   needs a test that would have failed before it.
5. No third-party dependencies, no network access, and no new permissions.

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) explains how the pieces fit together.

Hardware behaviour can't be tested in CI. If your change touches `SystemDisplay` or
`SystemKeyboard`, say in the pull request which Mac and macOS version you ran it on and
what you checked.
