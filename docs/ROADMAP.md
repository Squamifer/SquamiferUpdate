# Roadmap and validation ledger

## Published foundation

V1.0.0 established the public macOS 27 / Apple Silicon fork, native two-pane UI, controlled provider actions, history, GPL source packaging and designed DMG. Its immutable tag and artifact evidence are recorded in [V1](V1.md). Earlier local milestones remain in [MILESTONES](MILESTONES.md).

## V1.1

Implemented: clearer update state/progress, last-check dates, persistent display-only results, coalesced checks, targeted external-return refresh, per-version snooze, optional scheduled checks/notifications/menu bar, and signed GitHub/Sparkle self-update. The real isolated Sparkle exercise also corrected the application termination/relaunch target. See [V1.1](V1.1.md).

## Small next phase — history refinement (local, unreleased)

Implemented on 2026-09-22: search, an attention filter, scrollable error details, stable selection/reading position and immediate retention after operations finish. The change adds no installation source or historical retry action. The public V1.1.0 tag and artifacts remain unchanged. Validation evidence: [history refinement](HISTORY_REFINEMENT.md).

## Small next phase — diagnostic preview (local, unreleased)

Implemented on 2026-09-22: a local preview before copying or saving a diagnostic, optional inventory/history details, and explicit cached/check/snooze states. Every output uses the same snapshot. Validation evidence: [diagnostic preview](DIAGNOSTIC_PREVIEW.md).

## Small next phase — Homebrew setup (local, unreleased)

Implemented on 2026-10-14: functional local detection, dismissible banner, Homebrew settings, official package preparation, cancellation, independent Apple signature/notarization checks and native Installer handoff. Gatekeeper disabled/All Sources is supported by explicit user request, without changing OS settings. Only already managed compatible applications are eligible for subsequent updates.

199 tests pass after independent review and a regression fix for provider refresh during an active scan. The official 7.0.9 package was downloaded, verified and opened in macOS Installer on this Mac. The production application subsequently detected working Homebrew7.0.9 and removed its banner; the real installed-cask inventory is empty. Administrator screens, external Installer interruption and a real managed-cask upgrade remain separate human trials. See [Homebrew setup validation](HOMEBREW_SETUP_VALIDATION.md).

## Remaining validation and future work

- Developer ID and notarization require the creator's future paid Apple Developer membership. No such identity is currently available.
- Validate the public download on a second Mac with its normal Gatekeeper settings.
- Exercise real Homebrew installation in a dedicated disposable Homebrew environment; current provider tests use controlled executable/receipt fixtures.
- Listen to VoiceOver navigation, test OS notification delivery with permission enabled, and run a prolonged sleep/wake session. Accessible labels and scheduling policy have automated coverage, which is separate from these human/runtime checks.
- Consider more update sources only when identity, publisher, installation ownership and post-install validation can all be established.

No validation may update an unrelated installed application. Visual inspection by the assistant and the creator's aesthetic acceptance remain separate evidence.
