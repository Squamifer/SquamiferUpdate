# Validation ledger

## Foundation v0.1.0-dev — 2026-09-11

- Source baseline: `4c1e11181a32ef97827213bebd00e185e983a359`; baseline build succeeded unchanged, see BASELINE.
- Identity/workflow commit: `4a239fddfac8d1afaaf9695f1de005beb45488fb`.
- `./script/build_and_run.sh --test`: **25 passed / 0 failed / 0 skipped**, confirmed by xcresulttool `totalTestCount = 25`.
- Result bundle: `.build/Test-20260911-042212.xcresult`; full log `.build/logs/test-20260911-042212.log`.
- Initial run of existing tests: 24 passed, one failed (`VersionParserTest.testEmptyVersionParsing`). Upstream comparison returned undefined for two empty values. Fixed reflexive equality in production code; test unchanged.
- Debug arm64 build with Xcode 26.6 / SDK 26.5; local Apple Development signature, hardened runtime. No remote provisioning used.
- Artifact: `~/Library/Caches/fr.squamifer.Update/DerivedData/Build/Products/Debug/Squamifer Update.app`.
- Real launch via `--verify`: process exists; native UI inspected with accessibility, title Squamifer Update, application rows and French menu; Unified Logging confirms `app.launch selfUpdate=disabled`.
- Self-updater absent from storyboard; original self feed, EdDSA/DSA configuration and DSA resource removed. Publisher feeds remain provider inputs for other applications; this is not a packet-capture assertion about every scanned application's network traffic.
- LaunchDaemon label, Mach service, BundleProgram, actual team constraint and main app signing identifier inspected. No service registered or privileged installation attempted.
- `git diff --check`: passed.

Workflow fixes found during validation: tests need private module include paths; build products in Documents acquired FinderInfo attributes that prevented codesign. Products now live under Library/Caches. No stripping of source files or system security changes required.

Known remaining work: helper's broad package API must be disabled/replaced before installation use; Sparkle lifecycle/scanner/hash/repository defects listed in AUDIT; capabilities/history/Homebrew installation not implemented yet; visual design not human approved; no Developer ID/notarization/distribution validation. The foundation build is not a claim that those later milestones are complete.

## Scanner/engine milestone — 2026-09-11

- `./script/build_and_run.sh --test`: **62 passed / 0 failed / 0 skipped**, result `.build/Test-20260911-043925.xcresult`, confirmed by xcresulttool.
- All 25 original tests retained; 37 additional tests cover temporary-bundle scanning, symlink deduplication, version refresh, equality/hash, late network results, capabilities, external bulk exclusion, metadata/publisher validation rejection, HTTP failures, malformed/ambiguous catalog data, Unicode/long versions, async lifecycle, cancellation, persistent terminal errors and Sparkle progress/cancellation regressions.
- Sparkle 2.9.6 requires a clean precompiled-module cache after replacing 2.5.1. Previous generated caches were moved aside; source and user applications untouched.
- Real Debug launch verified; native accessibility/screenshot inspection shows the completed scan. No actual application update was initiated.
- Build warns only about skipped AppIntents metadata in the incremental validation run. No test skips or suppressed failures.
- Capability policy limits App Store to its official external updater and catalog associations to check-only. Installation helper cannot write files or execute packages.
- Integration limitation: installation on real third-party applications, privileged XPC registration, power/sleep stress and human visual review remain untested. Version/signature tests use controlled fixtures; they do not prove every publisher's feed works.
# Homebrew milestone — 2026-09-11

- `script/build_and_run.sh --test`: **83/83 passed**, no failures/skips, `.build/Test-20260911-045634.xcresult`.
- `script/build_and_run.sh --verify`: Debug Apple Development signed build succeeded, strict deep signature check passed, app launched as PID 7845 from the cache DerivedData products. Build log `.build/logs/build-20260911-045713.log`.
- Unified Logging verified `app.launch selfUpdate=disabled`; test-only Homebrew `fixture` operation emitted start/exit 0. `git diff --check` passed.
- Initial fixture integration failed because directory URL equality distinguished a trailing slash. Production matching now compares resolved standardized paths. No assertion was removed to mask the failure.
- Engine follow-up `f95554d`: repeated completion cannot skip validation; old progress cannot overwrite a retry; Homebrew operations serialize.
- Scope and limitations: [HOMEBREW](HOMEBREW.md). No installed Homebrew or real application update was used. UI modernization, history, diagnostics and release tooling are next.
# App Store/helper milestone — 2026-09-11

- **93/93 passed**, no failures/skips: `.build/Test-20260911-050118.xcresult` via the build script. New tests cover exact/ambiguous App Store identity, URLs, dates, HTML escaping, disabled registration and the caller signature requirement against the actual Apple Development signed host and a mismatched team.
- Debug build and real launch passed: `.build/logs/build-20260911-050208.log`, PID 8389; strict deep signature verification and `app.launch selfUpdate=disabled` log confirmed. `git diff --check` passed.
- The App Store action is external and explicitly described in Settings. The helper remains read-only and unregistered; CommerceKit/StoreFoundation installation is unavailable. No FDA requirement or arbitrary package/receipt RPC remains.
- Static signature policy is tested; no launchd registration or live privileged XPC installation was attempted. This is an intentional product boundary, documented in SECURITY.
- Next: native navigation, local history, accurate summaries, selection, ignored versions and diagnostics.
# UX/history milestone — 2026-09-11

- **106/106 tests passed**, no failures/skips: `.build/Test-20260911-052645.xcresult`. Includes durable history/outcomes, interrupted recovery, corrupt-file preservation, write-failure prevention of installer execution, version-specific ignoring, summary counts, scopes/bounds and redaction.
- Debug build/signature/real launch: `.build/logs/build-20260911-052659.log`, PID 10395. Unified Logging launch confirmed; no constraint/exception messages in the inspected run. `git diff --check` passed.
- CUA accessibility and screenshots inspected Updates, All Apps, History, Settings, light and dark appearances. Settings now show French labels and the official App Store explanation. Keyboard Shift-Down selected two applications; bulk/selection buttons remained disabled for these check-only updates. No installed application was updated.
- Current local scan during review: 22 apps, 10 verified current, 4 check-only updates, 8 unverified, 0 check errors. Those figures are a snapshot, not a claim about future catalog state. Window subtitle now refreshes with the applied list snapshot.
- Real Save panel diagnostic export produced `.build/Squamifer-Update-diagnostic-ui-test.txt` (3174 bytes), read back and checked for inventory/history sections, disabled self-update and absence of the full home-directory path. It remains local and ignored by Git.
- History and ignored-version persistence were tested with UUID temporary files and isolated UserDefaults suites. No fabricated history was inserted into the user's journal. Human aesthetic/VoiceOver listening review and a real managed-app installation trial remain separate from these automated/UI inspections.
- Next: final Sparkle trust checks, direct-download policy boundaries, third-party notice packaging and local release engineering.

## Runtime trust hardening — 2026-09-11

- **118/118 tests passed**, no failures/skips: `.build/Test-20260911-054057.xcresult`. Added Sparkle publisher/key/version preflight, deferred-operation failure, inert release-note rendering, direct metadata/archive rejection and Gatekeeper override regressions.
- Debug build and real launch: `.build/logs/build-20260911-054119.log`, PID 11592; strict deep signature verification passed; Unified Logging confirms disabled self-update. `git diff --check` passed.
- Direct download remains a disabled policy boundary; no extractor, catalog or replacement is enabled. Rich release-note HTML now renders as bounded plain text. See SECURITY for the exact limits.

## Release preparation validation — 2026-09-11

- Added an explicitly gated own-app Sparkle controller and an unbundled disabled template. The current build never constructs that updater; old domains, credentials, malformed keys and missing activation are rejected by tests.
- **120/120 tests passed**, no failures/skips: `.build/Test-20260911-055131.xcresult`, after the final check-batch serialization and displayed GPL notice corrections. The build script now rejects an empty suite or skipped tests as incomplete validation.
- Debug build and real launch: `.build/logs/build-20260911-055209.log`, PID 13176. The previous release-preparation Debug run was `.build/logs/build-20260911-054821.log`, PID 12198. Launch logging confirms `selfUpdate=disabled`.
- First full `script/release.sh --local 0.1.0 1` completed from `37634ec91245a97bdc64965574af15898316d374`: optimized Release Universal 2 archive, all seven nested/app binaries signed Apple Development with the detected team, Hardened Runtime and no debug entitlement. `.build/logs/release-20260911-054842-WZfufM.log` contains ARCHIVE SUCCEEDED. Only the benign AppIntents metadata warning was emitted.
- DMG mounted read-only, mounted app revalidated, fork and Sparkle source ZIP CRCs verified (498 and 753 entries), Applications alias checked, volume detached. Release app launched from its payload and native UI/About were inspected. The About review prompted the final displayed GPL attribution correction; original localized attributions remain in source comments.
- `spctl` returned accepted with `override=security disabled`; this is **not notarization or third-party Gatekeeper proof**. The system setting was not changed. `--distribution` correctly exited with status 1 because no Developer ID Application identity exists, without contacting provisioning/notary services.
- `bash -n`, relevant plist linting and `git diff --check` passed. No notarization submission, daemon registration, package execution, real-app update or remote publication occurred.

## Final local security/release milestone — 2026-09-11

- Packaged source: **`a84e68c07f2ea3bb40bbd0a6094cdf2f26e6e546`**. Subsequent validation documentation does not change the executable sources. Runtime trust commit `98ff0ec`; release preparation `37634ec`; ordered check batches `dc1238e`; displayed GPL notice `cd15b3f`.
- Final Release archive: `~/Library/Caches/fr.squamifer.Update/Release.weUgcb/Squamifer Update.xcarchive`.
- Final app, actually launched and left running as **PID 13693**: `~/Library/Caches/fr.squamifer.Update/Release.weUgcb/Payload/Squamifer Update.app`.
- Final DMG: `dist/0.1.0-1-Development-20260911-055342-weUgcb/Squamifer-Update-0.1.0-1-Development.dmg`.
- SHA-256: **`beabbdd2e56a3f8225d3496a1195d7625ca7b7973ac659722ec9ab409b64e032`**.
- Archive log: `.build/logs/release-20260911-055342-weUgcb.log`, ARCHIVE SUCCEEDED. Only the AppIntents metadata extraction warning remains; no AppIntents functionality is declared.
- Final `validation.json`, `archive-validation.json`, `mounted-validation.json`, `release.json` and `SHA256SUMS.txt` are beside the DMG. All seven Mach-O binaries passed strict signatures, same-team validation, Hardened Runtime, release entitlements and arm64/x86_64 checks. App and mounted copy contain no own feed/key or global ATS exception, no test code, no CommerceKit/StoreFoundation link, and have matching helper/service constraints.
- The final DMG mounted read-only; its source manifest matched the packaged Git commit. Both source ZIPs passed CRC checks; the volume was detached. CUA confirmed the final app window, numeric 0.1.0 (1), French GPL attribution and the explicit disabled-self-update dialog. The app's appearance preference was left as selected by the user.
- Unified Logging shows `app.launch selfUpdate=disabled` for PID 13693. Failure/cancellation/history-write events from PID 13025 in the combined local log are deliberate test-fixture cases, not failures of this Release launch.
- Final automated suite: **120 passed / 0 failed / 0 skipped** on the same runtime sources, Debug arm64, `.build/Test-20260911-055131.xcresult`. Optimized Release built and launched on Apple Silicon; Intel binaries were verified structurally, not run on a physical Intel Mac.
- Developer ID identity is absent. No submission to Apple was made, no ticket is stapled, and the DMG is explicitly Development. Gatekeeper's existing security-disabled override does not prove notarization. Private distribution and a second-Mac quarantine test remain pending.
- Human visual/VoiceOver acceptance, long-duration/sleep/large-library stress and a controlled real-provider installation trial remain outstanding. Direct download stays disabled, App Store stays external, and the privileged helper remains inactive. No genuine installed application was updated by automation.


## macOS 27 / two-pane redesign — 2026-09-15

- Xcode 27.0 (27A266a), Swift 6.4 compiler, SDK macOS 27.0, running macOS 27.0 (26A428). Deployment target 27.0; historical engine language mode remains Swift 5.
- **131 passed / 0 failed / 0 skipped**, no xcresult runtime warnings: `.build/Test-20260915-055353.xcresult`, `.build/logs/test-20260915-055353.log`.
- One previously intermittent retry-admission assertion failed on the initial full run. The production race and deterministic regression were fixed in `48b688e`; 10 focused repetitions passed before full-suite validation. No assertion was removed.
- UI implementation `0584ad7`; original three-layer Icon Composer redesign `5005782`. Main window is a native list/detail split again, with public macOS 27 scrolling/refresh APIs and native glass controls. App Store update wording and routing semantics are covered by fixtures.
- Debug signature and real launch verified: `.build/logs/build-20260915-055506.log`, PID 5388. CUA inspected light/dark rendering, actual App Store notes for a current app, search empty state, list scope, disabled ineligible bulk update, history/settings and keyboard multiselection. Preference restored to dark.
- Storyboard/plists and Icon Composer references parsed; `git diff --check` passed. Main window constraint errors were absent from the inspected run; the remaining build warning is skipped AppIntents metadata extraction (no AppIntents dependency).
- See [MACOS27](MACOS27.md) for API sources and exact limits. No real application was updated and no fixture history was inserted into the user's journal. Human visual acceptance and a real App Store update remain separate.

- SDK follow-up: all **131 tests passed again** after explicit Swift 6.4 capture ownership and Apple Silicon target configuration (`.build/Test-20260915-055837.xcresult`, no runtime warnings). The Release pipeline now uses `diskutil image create from` for an APFS compressed DMG. The earlier Universal 2 0.2.0 archive is an intermediate artifact; the final Apple Silicon package is recorded below after verification.


## Final macOS 27 Apple Silicon package — 2026-09-15

- Packaged source: **`8011ff571fd86f61b5f49e7fde29d673cc9a6258`**. Later validation documentation does not alter executable sources.
- Command: `./script/release.sh --local 0.2.0 1`. Release archive succeeded with Xcode 27 / SDK 27; app and helper arm64, all seven Mach-O components include arm64 and pass strict signatures, same-team checks, Hardened Runtime and release-entitlement checks. Prebuilt Sparkle retains additional x86_64 slices. The only archive warning is unused AppIntents metadata extraction.
- Archive: `~/Library/Caches/fr.squamifer.Update/Release.bWWjsU/Squamifer Update.xcarchive`.
- App actually launched and left open: `~/Library/Caches/fr.squamifer.Update/Release.bWWjsU/Payload/Squamifer Update.app`, **PID 6771**. CUA inspected the new main window and About: **0.2.0 (1)**, native icon appearance and GPL/Latest attribution. Minimum OS 27.0 and SDK macosx27.0 were read from the built Info.plist.
- Final DMG: `dist/0.2.0-1-Development-20260915-055937-bWWjsU/Squamifer-Update-0.2.0-1-Development.dmg`.
- SHA-256: **`4f35a50894bdf7d772bba8a0edae58faf66722d7486487503ceec1fafb3773e1`**.
- APFS/UDZO image created using `diskutil image create from`; checksum and signature passed. Mounted read-only, app revalidated, release-manifest commit matched, Applications alias checked, source ZIP CRCs passed (fork 504 entries; Sparkle 753), volume detached. The manual mount check used still-functional deprecated hdiutil attach/detach commands; no validation was skipped.
- `archive-validation.json`, `validation.json`, `mounted-validation.json`, `release.json` and `SHA256SUMS.txt` accompany the DMG. Build log: `.build/logs/release-20260915-055937-bWWjsU.log`. Final runtime log: `.build/logs/macos27-release-runtime.log`, filtered to PID 6771, confirms `selfUpdate=disabled`; no constraint failure or uncaught exception was observed.
- Last full suite on these executable sources: **131 passed / 0 failed / 0 skipped**, `.build/Test-20260915-055837.xcresult`, no runtime warnings. The first compile attempt during the capture-list edit had a syntax error and was corrected before this successful run.
- Apple Development signing only, no notarization or distribution approval. `spctl` reports the Mac's existing `override=security disabled`; this is not third-party Gatekeeper proof and no security setting was changed.
- No real installed application was updated, no helper was registered, and no remote publication occurred. The App Store outdated-state UI/handoff remains fixture-validated because the live scan has no available App Store update. Human aesthetic/VoiceOver review and a controlled real-provider update trial are the next validation steps.
