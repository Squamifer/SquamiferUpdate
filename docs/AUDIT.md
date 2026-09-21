# Audit — living record

Inspected base: Latest `0.12-beta2`, commit `4c1e11181a32ef97827213bebd00e185e983a359`. Review date: 2026-09-11. Baseline evidence: [BASELINE.md](BASELINE.md). Findings below describe the upstream code; remediation status is tracked as implementation proceeds.

| Area | Evidence and finding | Priority / treatment |
| --- | --- | --- |
| UI | AppKit storyboard, split view, table, release notes, preferences, keyboard menus, many translations | Preserve and evolve; no wholesale SwiftUI rewrite |
| Self update | `Info.plist` contains Latest feed, DSA/EdDSA keys; storyboard creates `SPUStandardUpdaterController` | Remove automatic controller and all upstream credentials before first launch |
| Identity | Original app/test identifiers, team, helper label, spawn constraint, menus and localized names | Isolate all runtime identities; retain copyright headers |
| Helper | `UpdateInstaller.performInstallation` interpolates XPC paths into bash, writes arbitrary receipt path, deletes package parent | Critical: deny installation until an independently verifiable package/target contract exists; no root service activation during tests |
| XPC | Only hard-coded caller requirement; mutable continuation can resume twice; no symmetric server authentication | Derive team from actual signature, require Apple anchor + exact identifier; minimize protocol |
| App Store | CommerceKit/StoreFoundation private headers; package hard-link failures swallowed; fabricated extraction percentages; force-unwrapped purchase | External App Store action until safe documented mechanism exists; FDA is not a package trust guarantee |
| Sparkle | `Bundle(identifier:)` searches loaded bundles; updater assigned after start; catch falls through; progress sleeps on worker; cancellation off-main | Resolve exact scanned URL; lifecycle on main; invalidate progress; terminal state at most once |
| Operation | StatefulOperation calls `super.start()` for asynchronous work, does not declare `isAsynchronous`; state/error lifecycle insufficiently serialized | Correct lifecycle and regression tests before extending engine |
| Queue | Handler installed after enqueue, transient error lost when operation leaves queue, observer dictionary confinement unclear | Serialize queue mutations, retain terminal state, history and rescan |
| Scanner | Requires both version fields, private CF cache flush, substring directory exclusion; directory observer shared state | Read Info.plist afresh; canonical paths, valid bundles, serial ownership, fixture tests |
| Store | App.Bundle equality ignores version but hash includes it; encoding writes URL as bundle ID; stale Update retains old bundle after refresh | Fix identity contract, coding and rebind update to fresh bundle |
| Repository | Force-casts remote plist; whole catalog decoding fails on one bad item; shared mutable results, ignored HTTP failures | Tolerant parsing, serial ownership, descriptive errors, safe local exclusion list |
| Homebrew | Global catalog matches by filename alone when unique; guessed IDs from zap metadata; no installed ownership proof | Detection is check-only until exact installed cask artifact path is verified |
| Network | Global ATS arbitrary loads; external feed/release-note content | Enforce HTTPS; no blanket exception; limit remote content privileges |
| Tests | Four XCTest files, version/OS parsing only | Retain and extend using temporary bundles, injected commands/network; never update real installed apps in automation |
| Distribution | Original signing team; hardened runtime already enabled; Sparkle pinned 2.5.1 | Local detected identity only; explicit future Developer ID/notarization workflow |

## Upstream issue review

Public issue reports are signals, not proof of reproduction on this Mac. Reviewed directly on GitHub:

- [#601](https://github.com/mangerlahn/Latest/issues/601): blocking Sparkle progress and lifecycle races, explicitly reports this base commit. Code inspection corroborates the core defects.
- [#514](https://github.com/mangerlahn/Latest/issues/514): App Store update failures after OS changes. Private API integration cannot be treated as stable.
- [#297](https://github.com/mangerlahn/Latest/issues/297): cask/bundle version mismatches. Name matches do not establish ownership or version equivalence.
- [#591](https://github.com/mangerlahn/Latest/issues/591): incorrect dates. Preserve missing release dates as unknown; distinguish file modification from release date.
- [#600](https://github.com/mangerlahn/Latest/issues/600), [#594](https://github.com/mangerlahn/Latest/issues/594), [#592](https://github.com/mangerlahn/Latest/issues/592), [#588](https://github.com/mangerlahn/Latest/issues/588): crash reports requiring targeted regression coverage; no assertion that every crash has the same cause.
- [#593](https://github.com/mangerlahn/Latest/issues/593): App Store operation without visible result.
- [#589](https://github.com/mangerlahn/Latest/issues/589): missing actionable download errors.
- [#587](https://github.com/mangerlahn/Latest/issues/587), [#19](https://github.com/mangerlahn/Latest/issues/19): misleading/absent support. Model capabilities separately from version information.

## Validation boundaries

Read-only scanning is allowed. Builds and tests must not register a daemon, acquire privileges, install packages, modify real applications, publish, or access remote credentials. Successful Debug execution is not proof of Developer ID distribution, notarization, App Store private API compatibility, or human visual acceptance.

## Remediation — scanner and engine milestone

The broad helper RPC and its shell/pkg/receipt writes have been removed. Only `serviceStatus` remains. Registration is disabled; App Store actions are explicitly external. CommerceKit and StoreFoundation are no longer linked by the app; historical headers remain available for the audit.

Sparkle is pinned to **2.9.6**, verified against the [official release](https://github.com/sparkle-project/Sparkle/releases/tag/2.9.6), which includes installer security fixes. Fresh target URLs, main-thread lifecycle, at-most-once cancellation callbacks and invalidated delayed progress replace the upstream races. Major upgrades or missing publisher EdDSA configuration use an external action. Successful operations validate the exact installed bundle/version and publisher team when provided, then explicitly refresh the store.

Fresh public plist reads replace private CFBundle flushing; scanner directory state is serialized, callbacks coalesced without sleeps, file descriptors closed, and paths deduplicated. App/bundle equality and hashing use consistent installed identity/version. The retained Version type compares incomplete provider metadata and is no longer Hashable; ordering delegates normalized numerals to Sparkle's comparator. UI row reuse and the unsafe CVDisplayLink allocation path were replaced.

Catalog loading is serialized, parses entries independently, preserves HTTP errors, requires name plus identifier for a catalog association and uses a local exclusion list. This still provides check-only metadata, not Homebrew ownership proof. 62 tests passed; see VALIDATION.

## Remediation — completed local implementation

- Homebrew ownership now checks installed cask receipts, canonical artifact paths, version/build, official tap, signature/team and a restricted single-app artifact policy; it rechecks the plan immediately before a separate-argument Process invocation. Ambiguity stays check-only. Output, status, timeout/cancellation, serialization and post-install validation are fixture-tested; see HOMEBREW.
- App Store metadata is uniquely bound to the scanned bundle and official Apple destinations. Package execution, private frameworks and receipt writes are removed. The helper is read-only, unregistered, caller-authenticated and embedded as signed nested code in Library/HelperTools.
- Durable history records start before execution, prevents installation on journal failure, preserves terminal errors and recovers interrupted operations. Ignored versions are distinct from ignored applications. Native navigation, honest summaries, bulk/selection eligibility and diagnostic export are implemented and inspected.
- Sparkle eligibility pins HTTPS/key/team, rejects a changed selected version/build, verifies nested signatures and bounds checks with a timeout. Release notes are inert bounded text. A pre-start failure cannot execute while asynchronous completion is pending. Check batches use a serial worker so refresh/scanner/post-install progress lifecycles do not overlap.
- The Release build has numeric version/build, all seven Mach-O binaries are Universal 2 and signed with the same detected team and Hardened Runtime. Scripts validate actual nested code, licences, source archives and DMG integrity. A gated own-feed controller and disabled unbundled template prepare Squamifer self-update without contacting Latest's self-update service.

Remaining boundaries: direct download has policy only, no installer; real publisher/Homebrew installation and privileged XPC registration have not been exercised; cancellation cannot promise rollback after an installer starts or terminate every Homebrew descendant; arbitrary rapid manual refreshes may queue repeated checks; large-library/long-duration stress and human visual/VoiceOver review remain outstanding. Developer ID, notarization, a deployed own feed and external-Mac acceptance are future account/product validation, not results inferred from local builds. See VALIDATION and RELEASE for evidence.


## V1.1 follow-up — 2026-09-21

The earlier local-only distribution and disabled-feed notes above describe their historical milestones. V1.0.0 is public; V1.1 adds the fork's signed GitHub/Sparkle channel. Current evidence and limits are in [V1.1](V1.1.md).

A real installation on a disposable app demonstrated that the inherited Sparkle `applicationBundle: Bundle.main` could terminate/relaunch the manager when updating a third-party app. The operation now passes the target bundle and only relaunches a previously running target at the exact selected path. Five isolated Sparkle success/failure cases pass, including modified feed/archive and interrupted download. This does not imply that real Homebrew or a second Mac was tested.

The serial blocking check worker was replaced with a pending/active scheduler that coalesces duplicates. Persistent display-only cache never restores installer authority, and changed bundle metadata drops stale closures. The interface exposes freshness and explicit rechecks; optional checks/notifications and snooze remain distinct from installation consent.
