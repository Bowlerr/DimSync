# Releasing

Releases are built by GitHub Actions and always start as a **draft**, so nothing is public
until you publish it.

## Steps

1. Set `MARKETING_VERSION` in the Xcode project and add a dated section for that version
   to `CHANGELOG.md`. Commit to `main`.
2. Tag the commit and push the tag:

   ```bash
   git tag v1.2.3 && git push origin v1.2.3
   ```

   The **Release** workflow runs the tests, builds `DimSync-1.2.3.dmg`, and creates a draft
   release with the disk image, its SHA-256 checksum and the changelog section as notes.
   The tag must match the project version or the workflow fails.
3. Download the disk image from the draft, install it and check it works.
4. Publish the draft. The **Update Homebrew cask** workflow then points the cask in
   `Bowlerr/homebrew-tap` at the new version.

To build a draft without tagging, run the Release workflow by hand from the Actions tab.

## Secrets

None are required. Without them the release is ad-hoc signed and not notarised, and the
Homebrew cask has to be updated by hand.

| Secret | Used for |
|---|---|
| `HOMEBREW_TAP_TOKEN` | A fine-grained token with write access to the contents of `Bowlerr/homebrew-tap`, so the cask can be updated automatically. |
| `DEVELOPER_ID_P12_BASE64` | The "Developer ID Application" certificate and private key, exported as `.p12` and base64-encoded. Turns on Developer ID signing and notarisation. |
| `DEVELOPER_ID_P12_PASSWORD` | Password for that `.p12`. |
| `APPLE_TEAM_ID` | The ten-character Apple Developer team ID. |
| `APPLE_ID` | Apple ID used to submit for notarisation. |
| `APPLE_APP_PASSWORD` | App-specific password for that Apple ID. |

The signing and notarisation steps run only when `DEVELOPER_ID_P12_BASE64` is set. They
have not been exercised yet, because the project has no Developer ID; expect to debug them
the first time. Once notarisation works, remove the "First launch" section from the README
and the caveat from the cask.

## Updating the cask by hand

In `Bowlerr/homebrew-tap`, edit `Casks/dimsync.rb`: set `version`, and set `sha256` to the
value in the release's `.sha256` file.
