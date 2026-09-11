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
