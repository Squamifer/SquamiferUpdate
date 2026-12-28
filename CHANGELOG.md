# Changelog

## 1.4.1 — local release candidate

- Fix the Shortcuts and Spotlight actions, which waited in vain and ended with an error. macOS starts the application but refuses App Intents connections from ad hoc code, which has no team. The local installation is now signed with a team.
- Leave these actions out of `--unsigned` packages, where they cannot work, and make the validator enforce it.
- Answer in under a second instead of 25: a check requested during launch lost the results of applications not listed yet, and the action waited for them until its time limit.

## 1.4.0 — local release candidate

- Redraw the application icon for Liquid Glass: two fine update arrows on a green disc, inside a glass lens over a plain deep blue background. It adapts to the default, dark, clear and tinted appearances.
- Point out applications signed by another publisher than before: a section at the top of the list, an explanation in the details and one notification. They stay out of “Update All” until you confirm that you checked. The first publisher seen is accepted silently; the signature is described, not fully verified.
- Add two actions to Shortcuts, Spotlight and Siri: check for updates in the background and get the names of the applications concerned, or show the list. Neither installs anything.

## 1.3.1 — local release candidate

- Keep the window closed when macOS opens the application at login. The first check still runs, and the Dock or menu bar icon opens the window. Opening the application yourself is unchanged.
- Point out updates that their publisher marks as critical for the installed version: a red shield in the list, a clear status in the details and a separate line in notifications. Only Sparkle feeds carry this information; nothing is installed automatically.

## 1.3.0 — local release candidate

- Search application folders down to six levels. Development tools such as Unity keep tens of thousands of support files further down, and every launch used to list them all.
- Watch subfolders of the application folders too, so an application added, updated or removed inside one is noticed at once. Changes that cannot affect the list no longer trigger a scan or a notification.
- Read only the declared publisher during a check. The complete signature check now runs off the main thread, only when an integrated update is about to be offered, and still runs right before and after installation.
- Keep the release notes and the reading position when a check returns the same notes; download them again only if they changed or failed to load.
- Wake up at the time of the next automatic check or reminder instead of every minute. Sleep, wake and clock changes recompute it.
- Offer an optional “Open at login” setting, off by default. macOS keeps the setting; the application shows its real state and explains when approval is needed in System Settings.
- Update Sparkle to 2.11.1, which hardens delta updates and signature decoding.
- Build with Xcode 27.3 and Swift 6.4.4, without warnings in the application code.

## 1.2.2 — local release candidate

- Fix Homebrew catalogue checks: the published file passed the 20 MB limit in December 2026 and was rejected as a whole, leaving apps known only to the catalogue unverified. The catalogue now has its own 64 MB limit; other responses keep theirs.
- Keep a 1 MB copy holding only the fields used for matching instead of the full 20 MB file, and remove the full copy left by earlier versions.
- Revalidate an expired copy with its entity tag, so an unchanged catalogue is not downloaded again. A failed check still reports an error rather than presenting expired data as current.
- Build with the macOS 27.3 SDK.

## 1.2.1 — local release candidate

- Update Sparkle to 2.10.1 for Unicode installation paths and release notes parsing.

## 1.2.0 — 2026-10-21

- Detect functional, missing and unusable Homebrew installations; offer a dismissible native banner and a dedicated settings tab.
- Prepare the official Homebrew installer on request, with bounded streaming, SHA-256, Apple installer signature and notarization verification, cancellation and pre-open revalidation.
- Support verified setup with Gatekeeper disabled or All Sources, without changing system security settings; active Gatekeeper additionally requires its normal approval.
- Hand off to macOS Installer for administrator authentication; refresh existing managed-app capabilities only after Homebrew actually works. No new-application catalogue or automatic adoption is added.

- Search local operations by application, identifier, provider, version or result, with case/accent-insensitive matching.
- “Needs attention” isolates failed and interrupted operations; intentional cancellation and external handoffs remain distinct.
- Scrollable, selectable operation details put errors first and redact legacy diagnostic text again before display.
- Preserve the selected operation and reading position during unrelated history changes; clear stale details when filtering or deselecting.
- Enforce terminal history retention immediately when an operation finishes.
- Preview a local diagnostic before copying or saving; application inventory and history details are optional and off by default.
- Diagnostics distinguish checked, failed, unknown and cached results, including check dates and snoozed updates.
- Preview, clipboard and saved file share one immutable snapshot; legacy errors are redacted and long reports remain complete.
- Re-evaluate provider capabilities after an active scan when Homebrew becomes ready; repeated requests share one follow-up batch.
- 199 automated tests pass on macOS 27 / Apple Silicon. Public packages retain the signed Sparkle feed, GNU GPL v3 source and ad hoc, unnotarized distribution mode.

## 1.1.0 — 2026-09-21

- Clearer application update details: freshness, status, percentage, three installation stages, safe cancellation and retry.
- Persistent display-only results; cached metadata cannot authorize installations. Changed bundles lose stale installation actions.
- Targeted rechecks after external update handoffs, coalesced check requests and oldest-result-first scheduling.
- Per-version “Remind me tomorrow”, optional daily/weekly checks, version-deduplicated notifications and menu bar mode.
- Native Sparkle self-update from the fixed Squamifer GitHub release feed; Ed25519 signatures on both feed and update archive, validated before extraction. No automatic installation.
- Correct Sparkle termination/relaunch target for third-party applications; do not relaunch apps that were closed.
- 160 unit/regression tests and five isolated Sparkle installation/failure scenarios pass on macOS 27 / Apple Silicon.

Distribution remains ad hoc signed and unnotarized. Existing V1.0 users install this DMG once; V1.1 can install later signed releases in-app. Creator: Squamifer — https://squamifer.fr. Latest attribution and GNU GPL v3 are preserved.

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
