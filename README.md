# Squamifer Update

Native macOS application update manager, under development. Modified software based on [Latest by Max Langer](https://github.com/mangerlahn/Latest), starting exactly at `0.12-beta2` / `4c1e11181a32ef97827213bebd00e185e983a359`.

Copyright © 2026 Squamifer — squamifer.fr. Distributed under **GNU GPL v3**; original copyright and third-party notices retained. See [LEGAL](docs/LEGAL.md) and [LICENSE](LICENSE.md).

Requires macOS 26 and Xcode 26.6 for the current development workflow.

```sh
./script/build_and_run.sh --verify
./script/build_and_run.sh --test
./script/build_and_run.sh --telemetry
```

The Codex Run action uses the same script. It detects a local Apple Development certificate, otherwise uses ad hoc signing. It never requests remote provisioning. `.local/Signing.xcconfig` records the detected local configuration; it is not committed. Latest's self-update feed/keys are removed. No release feed is configured yet.

Read [BASELINE](docs/BASELINE.md), [AUDIT](docs/AUDIT.md), [ARCHITECTURE](docs/ARCHITECTURE.md), [SECURITY](docs/SECURITY.md) and [ROADMAP](docs/ROADMAP.md) for evidence and limitations. Work stays local; nothing is published.
