# Public distribution and network additions

V1 is published without Developer ID or notarization because the creator has no paid Apple Developer membership. The explicit unsigned packaging mode produces ad hoc code and omits the inactive privileged helper/daemon. It is not a verified publisher identity and is not claimed to pass third-party Gatekeeper checks. No Gatekeeper setting or quarantine attribute is changed by the release scripts.

Ad hoc code has no Team ID. A launch test established that macOS rejects the bundled Sparkle framework under the default hardened library validation rule in this mode. The unsigned main executable therefore uses Apple's `com.apple.security.cs.disable-library-validation` entitlement, permitting libraries without a matching publisher team. This reduces protection against loading foreign libraries in this executable; other hardened runtime restrictions remain enabled. The exception is restricted to `--unsigned` and the main app, recorded by the release validator, and forbidden in Developer ID/local signed modes. The unsigned package must not be described as equivalent to Developer ID distribution. See [Apple's entitlement documentation](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.cs.disable-library-validation).

macOS also refuses App Intents connections from code without a Team ID. The unsigned package therefore omits `Metadata.appintents`, and the validator requires it in team-signed packages only.

The user-initiated GitHub check contacts only `api.github.com/repos/Squamifer/SquamiferUpdate/releases/latest`, without credentials or an application inventory. It bounds responses to 1 MB, rejects drafts/prereleases/malformed versions, and verifies that the returned release page belongs to the fixed repository and tag. It never executes release assets or installs itself.

When Homebrew is absent, only a selected outdated catalogue app can request an optional Apple lookup. The query uses its exact bundle identifier and the desktop software entity. Shared positive/negative caches, a size limit and timeouts reduce repeated requests; no approximate name matching or alternate installer is introduced. The store edition remains a separate external viewing action and can require a separate purchase.

The release-notes cache is bounded and keyed by immutable scan snapshot identity, preventing stale notes from replacing newer metadata for the same installed app version.

# Security design and status

This is modified software based on Latest. A successful build alone does not establish publisher authentication or authorize privileged installation.

## Trust boundaries

Application bundles, remote feeds, Homebrew metadata, package paths and XPC requests are untrusted inputs. A filename is not an identity. TLS is transport security, not proof that an executable belongs to the expected publisher.

The upstream package/target/receipt API has been removed. The helper exposes only a read-only status callback and registration is disabled. FDA cannot establish a package's publisher or bind it to the installed application. Official App Store external updates avoid this requirement in Squamifer Update. The private Apple frameworks are no longer linked.

The shared caller requirement builder accepts exactly a ten-character uppercase alphanumeric Team ID read from the helper signature, an Apple certificate anchor and the fixed fork bundle ID. Tests compile this requirement, verify that it accepts this Mac's signed app and rejects another team, and reject injected/missing team strings. This is a static code-signature policy test, not an end-to-end registered launchd/XPC trial. No privileged daemon is registered by tests or the application.

App Store lookup results must match the exact scanned bundle ID uniquely. Page links must be HTTPS on Apple's App Store hosts; the external scheme URL is constructed from a positive numeric store ID. Release notes are escaped plain text. Missing/invalid release dates remain unknown. No account, receipt modification, private framework, Full Disk Access or root installer is involved in this path.

For a future privileged installer, require an Apple-anchored exact app signing identifier and the actual signed helper's team; authenticate the helper symmetrically; validate a bounded request; reject symlinks and traversal; pin file identity across verification/use; stage into root-owned storage; verify package origin, payload bundle ID, version and team; never accept an arbitrary receipt destination or delete a caller-selected directory. Production use requires adversarial tests of the entire protocol, not only path string checks.

## Network and self update

Global ATS exceptions are removed. Latest's self-update feed and public keys are not used. V1.1 Release builds use only the fixed Squamifer GitHub feed and dedicated Ed25519 public key, with explicit activation, signed-feed verification and verification before extraction. Signed-feed failure expiration is zero, so unsigned-feed fallback is disabled. The private key stays in the publisher's login Keychain; it is never bundled or committed. Debug builds keep this updater disabled and use the manual GitHub release checker.

Sparkle handles user-requested self-update installation after authenticating both feed and archive. It does not install silently. Ad hoc distribution still has no Developer ID trust for the first installation. This self-update path is distinct from the stricter publisher-team requirements used when updating third-party apps.

Persistent scan results are bounded, display-only and matched against path, installed version, bundle identifier, source and modification time. No action closure, download URL or trust decision is restored from disk; fresh verification is required before installation. Scheduled checks, notifications and menu bar mode are opt-in. Snoozes apply to an exact remote version. Inventory, cache, notification ledger and preferences stay on the Mac.

Sparkle 2.9.6 performs its official cryptographic verification and installation. In-app eligibility additionally requires an HTTPS archive, a valid 32-byte Ed25519 public key, a verified installed publisher team and a non-major update. The original bundle/version/team are verified before the updater starts; the newly fetched appcast must still match the selected version and build. Success checks the installed signature (including nested code), identity, version and team again. Other Sparkle applications expose an external action. Checks time out after 60 seconds. A failure already recorded before an operation starts prevents execution even when main-thread completion is deferred.

Third-party remote release notes use an ephemeral, cancellable HTTPS request with bounded response size and timeouts. They render as inert plain text, without WebKit, JavaScript, HTML image loading or external resources. Rich HTML layout and pages requiring JavaScript are deliberately unsupported.

## Homebrew and direct download

Optional Homebrew setup is a separate, fixed-source installer path, not a generic PKG downloader. It requires the exact stable Homebrew/brew asset URL, a security version floor of 7.0.4, bounded HTTPS streaming and the official SHA-256. pkgutil must independently report a valid Apple Developer ID Installer chain and trusted notarization. Active Gatekeeper additionally requires normal spctl installer acceptance without an override. The creator explicitly requested support for disabled Gatekeeper/All Sources; in that configuration the independent package checks remain mandatory and the local override is not used as proof. Unknown policy states are refused. No Gatekeeper or quarantine protections are changed by the application.

Package paths are application-generated in a private UUID cache. Regular file, owner, permissions, link count, digest and file identity are checked again around the system verification, including immediately before the explicit Installer.app handoff. Cancelled or stale attempts cannot open a package; the macOS handoff is not reported as success. Success requires a trusted local Homebrew executable and a successful version probe. Only the user authenticates the system installation, and existing managed-cask admission rules remain unchanged.

Homebrew commands run as the logged-in user with a validated executable and token, separate arguments, controlled environment and captured status/output. Require local ownership proof and revalidate immediately before execution. Ambiguous or multi-app/package casks remain limited. A cask can execute upstream-maintained code: only explicitly requested updates of proven managed casks are permitted.

Direct download installation is disabled. `DirectUpdateMetadata` and `DirectDownloadPolicy` define a future extension boundary: HTTPS, required SHA-256, ZIP/DMG magic, bundle ID, newer expected version, existing publisher Team ID, valid nested signature and explicit Gatekeeper notarization evidence. PKG is not an accepted metadata type; security-disabled overrides are not notarization evidence. Tests exercise policy with temporary files. No catalog, archive extractor, race-safe staging/replacement transaction or executable download UI is implemented. The policy functions alone do not establish safe installation; these missing components require further implementation and adversarial validation before activation.

## Diagnostics and release

Unified Logging subsystem: `fr.squamifer.Update`; categories scanner, updater, sparkle, appstore, homebrew, installer, network, security. Avoid passwords, tokens, authorization headers, raw feed URLs with credentials and unfiltered command output in exported diagnostics.

Trusted, notarized distribution requires Developer ID Application, hardened runtime, explicit inside-out nested-code signing, notarization and stapling of app/DMG, signature verification and source/notices. V1 is an explicitly non-notarized public package as described above. Local Apple Development signing is not notarization or publisher authentication for public distribution.
