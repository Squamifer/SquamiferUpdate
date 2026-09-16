# Changelog

## 1.0.0 — 2026-09-16

First public release of **Squamifer Update**, created by Squamifer, based on Latest by Max Langer.

- Native two-pane interface for macOS 27 and Apple Silicon, with Liquid Glass controls and a layered original icon.
- Optional 220 ms list transition; respects Reduce Motion and Low Power Mode.
- Explicit Mac App Store update handoff, plus an exact-match store alternative for outdated Homebrew catalogue apps when Homebrew is absent.
- Shared, bounded App Store lookup caching and corrected release-note caching across scans.
- Manual checks for new Squamifer Update versions using the official GitHub releases API.
- Controlled Sparkle/Homebrew updates, progress, retry, cancellation, local history and post-install scans from the foundation milestones.
- Designed Finder installation window, source/license bundle, public release documentation and issue templates.
- 145 automated tests pass on macOS 27 / Apple Silicon. Installation tests use fixtures.

Distribution: ad hoc signed, without Developer ID or Apple notarization. Manual installation; no automatic self-installation. The public unsigned package omits the inactive privileged helper. See [installation](docs/INSTALLATION.txt) and [V1 validation](docs/V1.md).

## Earlier local milestones

The 0.1 and 0.2 development milestones were local builds. See [MILESTONES](docs/MILESTONES.md), [MACOS27](docs/MACOS27.md) and [VALIDATION](docs/VALIDATION.md) for their historical evidence. They are not public releases of this repository.

The original Latest changelog is retained in [UPSTREAM_CHANGELOG](docs/UPSTREAM_CHANGELOG.md).
