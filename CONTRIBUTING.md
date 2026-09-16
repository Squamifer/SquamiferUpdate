# Contributing to Squamifer Update

Bug reports, translations, accessibility feedback and focused fixes are welcome in English or French.

Search existing issues first. Include the Squamifer Update version, macOS version, app/provider involved, reproduction steps and expected/actual behaviour. Remove personal paths, tokens and private information from diagnostics. Use the private reporting route in [SECURITY.md](SECURITY.md) for vulnerabilities.

For code, use Xcode 27 and macOS 27 on Apple Silicon. Run `./script/build_and_run.sh --verify` and the relevant tests; report what was actually executed. The full signed-caller test requires an Apple Development identity. Never exercise an installer against another person's real applications in an automated test.

Keep changes focused. Preserve native AppKit controls and the two-pane layout. Provider changes must keep identity checks, cancellation and honest capability reporting. Add a regression test for a substantive engine bug. New network services or dependencies need an explanation of purpose and privacy impact.

Preserve Latest's original copyright notices and GNU GPL v3 license. Identify modified upstream files and retain third-party notices. Contributions to covered code remain under the repository's GNU GPL v3 terms. Squamifer Update is based on Latest `0.12-beta2`, commit `4c1e11181a32ef97827213bebd00e185e983a359`.

Describe the problem, resulting behaviour and validation in pull requests. Do not include signing identities, private keys, authentication tokens, build products or local Xcode settings.
