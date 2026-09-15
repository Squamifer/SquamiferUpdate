# Roadmap and validation ledger

1. **Foundation v0.1.0-dev — validated locally.** Verified upstream baseline; rebrand app/tests/helper; remove old update feed and keys; original icon; legal/security/architecture audit; reproducible build/run and Codex action; 25 existing tests passed; real launch and logs. See [VALIDATION](VALIDATION.md).
2. **Scanner and engine reliability — validated locally (`026ef27`).** Public fresh bundle metadata; consistent identity/hash; lifecycle/cancellation; repository parsing/network errors; exact post-install rescan; capabilities and regressions.
3. **Homebrew installable — fixture-validated locally.** Discover executable; local installed cask/artifact ownership; safe Process invocation; capture output/status/cancellation; validate rescan. Test only fixtures/fake executables.
4. **Mac App Store/helper — external path and static security policy validated locally.** Controlled external App Store path; retire unsafe package RPC; authenticated minimal helper. Re-enable privileged install only with verifiable package provenance and full adversarial validation.
5. **UX/history — tested and inspected locally.** Updates / All Apps / History / Ignored / Settings; counts, accurate support/action labels, real progress, useful errors, ignore version, multi-selection, Update All; French and accessibility.
6. **Security/release engineering — implemented and locally validated; Apple distribution validation pending.** Sparkle trust gates, inert notes, disabled direct-download policy, own-feed gate, complete third-party notices, Release Universal 2 archive and signed Development DMG. Developer ID/notarization scripts are prepared but not executed against Apple. No remote publication.

7. **macOS 27 / interface 0.2.0 — implemented and validated locally.** Simple two-pane AppKit window, system glass controls, explicit App Store handoff, layered Icon Composer asset, Xcode 27 / Swift 6.4 compiler, and deterministic retry-race regression. See [MACOS27](MACOS27.md). Human aesthetic acceptance remains separate.

Every milestone records final SHA, exact test counts, build configuration/artifact, real launch/log result, known limitations and next work. Automated checks and human review are separate. No test may update a real application.
