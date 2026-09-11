# Security design and status

This is a development fork. No production distribution or privileged installation is approved by a build alone.

## Trust boundaries

Application bundles, remote feeds, Homebrew metadata, package paths and XPC requests are untrusted inputs. A filename is not an identity. TLS is transport security, not proof that an executable belongs to the expected publisher.

The upstream package/target/receipt API has been removed. The helper exposes only a read-only status callback and registration is disabled. FDA cannot establish a package's publisher or bind it to the installed application. Official App Store external updates avoid this requirement in Squamifer Update. The private Apple frameworks are no longer linked.

The shared caller requirement builder accepts exactly a ten-character uppercase alphanumeric Team ID read from the helper signature, an Apple certificate anchor and the fixed fork bundle ID. Tests compile this requirement, verify that it accepts this Mac's signed app and rejects another team, and reject injected/missing team strings. This is a static code-signature policy test, not an end-to-end registered launchd/XPC trial. No privileged daemon is registered by tests or the application.

App Store lookup results must match the exact scanned bundle ID uniquely. Page links must be HTTPS on Apple's App Store hosts; the external scheme URL is constructed from a positive numeric store ID. Release notes are escaped plain text. Missing/invalid release dates remain unknown. No account, receipt modification, private framework, Full Disk Access or root installer is involved in this path.

For a future privileged installer, require an Apple-anchored exact app signing identifier and the actual signed helper's team; authenticate the helper symmetrically; validate a bounded request; reject symlinks and traversal; pin file identity across verification/use; stage into root-owned storage; verify package origin, payload bundle ID, version and team; never accept an arbitrary receipt destination or delete a caller-selected directory. Production use requires adversarial tests of the entire protocol, not only path string checks.

## Network and self update

Remove global ATS exceptions. Refuse insecure executable sources. Latest's self-update feed and public keys must not ship or instantiate an updater. Future Squamifer feed/key configuration is explicit and disabled until configured; do not generate or store a private signing key in the repository. Upstream copyright/source links may remain as attribution, never as an operational update source.

## Homebrew and direct download

Homebrew commands run as the logged-in user with a validated executable and token, separate arguments, controlled environment and captured status/output. Require local ownership proof and revalidate immediately before execution. Ambiguous or multi-app/package casks remain limited. A cask can execute upstream-maintained code: only explicitly requested updates of proven managed casks are permitted.

Direct download installation is disabled until source HTTPS, integrity, bundle ID, expected version, existing publisher Team ID, valid signature and Gatekeeper/notarization are checked. Mismatches fail closed. No fallback to arbitrary shell/pkg execution.

## Diagnostics and release

Unified Logging subsystem: `fr.squamifer.Update`; categories scanner, updater, sparkle, appstore, homebrew, installer, network, security. Avoid passwords, tokens, authorization headers, raw feed URLs with credentials and unfiltered command output in exported diagnostics.

Release requires Developer ID Application, hardened runtime, explicit inside-out nested-code signing, notarization and stapling of app/DMG, verification of signatures and packaging of source/notices. Local Apple Development signing is not distribution approval.
