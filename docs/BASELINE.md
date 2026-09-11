# Upstream baseline — 11 September 2026

- Repository: https://github.com/mangerlahn/Latest
- Annotated tag: `0.12-beta2` (`ddace5020e2166d5552519110a389e5866d5cec0`).
- Peeled commit, verified immediately after recursive clone: `4c1e11181a32ef97827213bebd00e185e983a359`.
- `.gitmodules` is empty; no submodules at this revision.
- Local branch: `squamifer/foundation`; only remote: `upstream`.
- Toolchain: Xcode 26.6 (17F113), macOS SDK 26.5, macOS 26.6.2 (25G83), arm64.
- Dependency: Sparkle **2.5.1**, exact upstream requirement.

## Unmodified build

```sh
xcodebuild -project Latest.xcodeproj -scheme Latest -configuration Debug \
  -derivedDataPath /tmp/squamifer-update-baseline/DerivedData \
  CODE_SIGNING_ALLOWED=NO build
```

Result: **BUILD SUCCEEDED**, exit 0, before any source/project modification. Signing disabled as a command-line override only, to avoid the original developer's team. Source remained unchanged. Original deployment target: 13.5.

Full local log: `/tmp/squamifer-update-baseline/build.log`. Artifact: `/tmp/squamifer-update-baseline/DerivedData/Build/Products/Debug/Latest.app`.

Warnings: conflicting nullability in `Frameworks/StoreFoundation/SSDownload.h`; AppIntents metadata skipped because no AppIntents dependency. Build-number script always runs. The unmodified application was deliberately not launched: its storyboard instantiates an automatic self-updater using Latest's feed. Existing tests will be executed in the isolated, rebranded test host after that connection is removed. This build result is not an installation/helper/runtime validation.

## Reproduction without modifying this branch

Create a separate local worktree at the full commit above and run the same command, with a separate DerivedData directory. Never reset the working fork to reproduce the baseline.
