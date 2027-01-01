# Squamifer Update

A native application update manager for **macOS 27 and Apple Silicon**, created by **[Squamifer](https://squamifer.fr)**. A simple app list on the left, version details and release notes on the right.

[Download](https://github.com/Squamifer/SquamiferUpdate/releases/latest) · [Français](../README.md) · [Report an issue](https://github.com/Squamifer/SquamiferUpdate/issues)

## Features

- Native Liquid Glass controls and a redesigned app icon with a green glass lens on a deep blue background.
- Sparkle updates with explicit eligibility, progress, cancellation, retry and post-install verification.
- Mac App Store updates open the app's official store page for manual installation.
- Controlled Homebrew updates for verified locally managed casks. Homebrew is optional.
- A dismissible banner and Homebrew settings prepare the verified official installer when it is missing. macOS handles administrator authentication; availability is confirmed before managed-app capabilities are refreshed. No automatic adoption or new-app catalogue.
- When Homebrew is absent, an exact bundle-ID match can offer a separate Mac App Store edition. That edition may require a separate purchase and does not update the copy installed outside the store.
- Search, multi-selection, ignored apps/versions, local history and diagnostics.
- Searchable operation history with an attention filter, readable error details and stable selection.
- Local diagnostic preview before copying or saving; app inventory and history details are optional and off by default.
- Optional list transitions that respect Reduce Motion and Low Power Mode.
- Clear update stages, percentages and last-check dates; “Remind me tomorrow” for individual versions.
- Display-only persistent results, targeted checks after external updates and coalesced scan requests.
- Optional daily/weekly checking, deduplicated notifications, menu bar mode and quiet opening at login. Updates marked critical by their publisher stand out, and so do applications signed by another publisher than before. Shortcuts and Spotlight can check for updates or show the list in team-signed builds; macOS refuses these actions from ad hoc code, so the public package leaves them out. Checks run while the app is open. No silent installations.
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

263 tests pass on macOS 27 / Apple Silicon. The signed-caller test requires a local Apple Development identity. A separate real Sparkle installation exercise uses a disposable app and covers successful replacement, modified feed/archive signatures, download interruption and cancellation. The public Squamifer Update 1.1.0 to 1.2.0 update was also installed and relaunched through Sparkle on the creator’s Mac. The official Homebrew package was verified and opened in Installer, and working Homebrew was subsequently detected by the application. No real third-party application was upgraded. A second Mac, a real managed-cask upgrade and VoiceOver listening remain untested. See [V1.2 evidence](V1.2.md), [Homebrew](HOMEBREW_SETUP_VALIDATION.md), [history](HISTORY_REFINEMENT.md) and [diagnostics](DIAGNOSTIC_PREVIEW.md).

[Contributing](../CONTRIBUTING.md) · [Security](../SECURITY.md) · [Release process](RELEASE.md) · [V1 evidence](V1.md)

## Attribution

Copyright © 2026 Squamifer — [squamifer.fr](https://squamifer.fr).

Modified software based on **Latest by Max Langer**, exactly `0.12-beta2` / `4c1e11181a32ef97827213bebd00e185e983a359`. Original notices, history and third-party licenses are retained. Distributed under **GNU GPL v3**, without warranty. See [LICENSE](../LICENSE.md) and [LEGAL](LEGAL.md).
