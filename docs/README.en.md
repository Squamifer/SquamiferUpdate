# Squamifer Update

A native application update manager for **macOS 27 and Apple Silicon**, created by **[Squamifer](https://squamifer.fr)**. A simple app list on the left, version details and release notes on the right.

[Download](https://github.com/Squamifer/SquamiferUpdate/releases/latest) · [Français](../README.md) · [Report an issue](https://github.com/Squamifer/SquamiferUpdate/issues)

## Features

- Native Liquid Glass controls and an original layered app icon.
- Sparkle updates with explicit eligibility, progress, cancellation, retry and post-install verification.
- Mac App Store updates open the app's official store page for manual installation.
- Controlled Homebrew updates for verified locally managed casks. Homebrew is optional.
- When Homebrew is absent, an exact bundle-ID match can offer a separate Mac App Store edition. That edition may require a separate purchase and does not update the copy installed outside the store.
- Search, multi-selection, ignored apps/versions, local history and diagnostics.
- Optional list transitions that respect Reduce Motion and Low Power Mode.
- Clear update stages, percentages and last-check dates; “Remind me tomorrow” for individual versions.
- Display-only persistent results, targeted checks after external updates and coalesced scan requests.
- Optional daily/weekly checking, deduplicated notifications and menu bar mode, while the app is running. No silent installations or login item.
- User-initiated Sparkle self-updates from GitHub with a dedicated Ed25519 key, signed feeds and archives. V1.0 users first install V1.1 using the DMG.

## Installation and signing

Download the DMG, drag Squamifer Update to Applications, eject the disk and open the app.

**This release is ad hoc signed and is not Developer ID signed or notarized by Apple.** macOS may block the first launch. Read [Apple's official guidance](https://support.apple.com/en-us/102445). Do not disable your Mac's protections globally. The release includes SHA-256 checksums; the DMG includes exact corresponding source and licenses in Documentation.

Requires macOS 27 and Apple Silicon. No Squamifer account, ads or added analytics. Checks contact Apple, Homebrew, app publishers and GitHub as needed. History stays on your Mac.

## Build and validation

Use Xcode 27 / Swift 6.4. The code currently uses Swift 5 language mode.

```sh
./script/build_and_run.sh --verify
./script/build_and_run.sh --test
```

160 tests pass on macOS 27 / Apple Silicon. The signed-caller test requires a local Apple Development identity. A separate real Sparkle installation exercise uses a disposable app and covers successful replacement, modified feed/archive signatures, download interruption and cancellation. No real installed app is changed. A second Mac, real Homebrew installations and VoiceOver listening remain untested here. See [V1.1 evidence](V1.1.md).

[Contributing](../CONTRIBUTING.md) · [Security](../SECURITY.md) · [Release process](RELEASE.md) · [V1 evidence](V1.md)

## Attribution

Copyright © 2026 Squamifer — [squamifer.fr](https://squamifer.fr).

Modified software based on **Latest by Max Langer**, exactly `0.12-beta2` / `4c1e11181a32ef97827213bebd00e185e983a359`. Original notices, history and third-party licenses are retained. Distributed under **GNU GPL v3**, without warranty. See [LICENSE](../LICENSE.md) and [LEGAL](LEGAL.md).
