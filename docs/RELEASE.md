# Public V1 — 2026-09-16

[V1.0.0](https://github.com/Squamifer/SquamiferUpdate/releases/tag/v1.0.0) is published. The source commit, final archive hashes, actual launch, Finder inspection and anonymous download checks are recorded in [V1 validation](V1.md).

The creator explicitly authorized publication to `Squamifer/SquamiferUpdate`. The earlier local-only milestone below is historical. V1 can be packaged without a paid Apple Developer membership using `--unsigned`; it is **ad hoc signed and not notarized**, and must be described that way wherever downloaded. No Gatekeeper setting is changed.

Use Python 3.10+ for the Finder metadata tools (not bundled with the application):

```sh
python3 -m venv .local/dmg-tools
.local/dmg-tools/bin/python -m pip install -r script/requirements-release.txt
./script/release.sh --unsigned 1.0.0 1
```

The unsigned archive omits the inactive privileged helper and daemon. Code is signed inside out; the validator requires ad hoc signatures, no inherited publisher authority, no debug entitlements, Apple Silicon code, license files and a manifest naming the exact source commit. Validate the resulting app by launching that exact packaged copy as well as checking signatures.

Without a Team ID, loading the embedded Sparkle framework requires the main executable's documented library-validation exception in `config/UnsignedRelease.entitlements`. The validator permits it only in unsigned mode and only for that executable. Developer ID mode uses the normal empty app entitlements and rejects this exception. Other hardened runtime protections remain active. This distinction is recorded in [SECURITY](SECURITY.md).

The DMG uses macOS 27 `diskutil image` commands, a temporary mounted APFS image, a generated 1×/2× background and `.DS_Store` records for the 760×520 Finder window. The background alias is created on the image's filesystem. Hidden flags from cache directories are cleared without following symlinks. The visible items are the application, Applications link and Documentation folder (installation guide, licenses and exact source ZIPs).

`release.sh` requires a clean committed checkout and never uploads anything. For publication, create a release draft for tag `v1.0.0` at the manifest commit, attach the DMG, SHA-256 checksums and corresponding source, then publish. Check the unauthenticated public release endpoint, download the asset and compare its hash, and test the in-app menu against the published metadata. Do not move an existing release tag to change its binary.

The in-app GitHub check uses the fixed public repository and accepts numeric stable release tags only. It opens the verified release page for manual installation. The optional future Sparkle signed-feed configuration remains disabled.

# Reproducible local packaging and future distribution

These scripts build from a clean Git commit and retain logs, an `.xcarchive`, validation JSON, source archives and SHA-256 evidence. They reproduce the workflow and inputs; timestamps and signatures mean output bytes are not claimed to be deterministic. Requirements: macOS/Xcode 27, command-line tools, Python 3 and a local signing certificate/private key. Xcode may fetch the pinned public Sparkle package. No remote provisioning is enabled.

## Local engineering validation

```sh
./script/release.sh --check
./script/build_and_run.sh --test
./script/release.sh --local 0.2.0 1
```

`--local` requires an Apple Development identity and explicitly labels the DMG **Development**. It produces an optimized Release Apple Silicon build with numeric version/build, disabled self-update, Hardened Runtime and inside-out signatures for Sparkle's Installer/Downloader XPC services, Autoupdate, Updater.app, framework, the read-only fork helper and the main app. The helper is embedded in `Contents/Library/HelperTools`, with matching launchd path and actual certificate team constraint. It is never registered by this workflow.

The app and helper target arm64: Xcode 27 deprecates x86_64 for the macOS 27 deployment target. Prebuilt Sparkle components may retain an additional Intel slice. DMG creation uses macOS 27 `diskutil image create from` (APFS volume, UDZO compression); verification remains read-only.

The certificate is selected from the local keychain; optional `SQUAMIFER_SIGNING_IDENTITY` specifies its SHA-1 fingerprint. No team is committed. Build products/staging live under `~/Library/Caches/fr.squamifer.Update` to avoid Finder metadata acquired in Documents. Distinct runs retain separate staging/output paths; nothing overwrites an earlier package. `.local`, `.build` and `dist` are ignored by Git.

Each DMG includes the application, an Applications alias, GPL text, legal and Sparkle notices, the exact fork source commit and the exact Sparkle source revision recorded in Package.resolved. The archive and DMG are retained at the paths printed by the script. `release.json` records those paths and the source commit. `validate_release.py` checks actual files, every Mach-O signature/team/runtime/Apple Silicon architecture, release entitlements, private-framework dependencies, identity, disabled feed configuration, launchd constraints, licences, DMG integrity/signature and hash.

Read-only verification can be repeated with:

```sh
python3 script/validate_release.py '/absolute/path/Squamifer Update.app' --mode local --dmg '/absolute/path/Development.dmg'
diskutil image attach --readOnly --mountOptions nobrowse '/absolute/path/Development.dmg'
# Inspect the mounted app/source, then use diskutil eject on the returned disk identifier.
```

An Apple Development signature and successful local launch do not establish Developer ID distribution or notarization. The validator records `spctl` output separately. An accepted result with `override=security disabled` is explicitly insufficient for notarization. Do not disable Gatekeeper or ad-hoc re-sign an artifact to manufacture a distribution test.

## Developer ID and notarization — explicit future account work

No Developer ID Application identity was available during this implementation. The following path is implemented but cannot be validated against Apple until that identity/private key and an authorized notarytool keychain profile exist. There is no credential in these scripts or the repository.

```sh
./script/release.sh --distribution 0.2.0 1
# Only after explicit authorization to use the account/profile and submit to Apple:
./script/notarize_release.sh --submit '/absolute/path/release.json' --keychain-profile 'PROFILE_NAME'
```

Distribution mode requires Developer ID and secure timestamps; it labels the initial DMG **Unnotarized**. The separate submission script checks certificate/team/type first, copies the payload, submits a ZIP of the app, waits for Accepted, staples and verifies the app, creates/signs a new DMG containing that stapled app, submits/staples the DMG, then verifies both tickets and explicit Gatekeeper notarization evidence. The original unnotarized artifact remains intact. Submission JSON and checksums are retained; a rejected/timed-out submission fails visibly. Inspect its submission ID and Apple's log before deciding whether to retry. Nothing uploads to a public website or Git remote.

After a successful notarized build, a separate Mac must validate quarantine/Gatekeeper, app launch, provider behavior and the chosen update channel. This human distribution trial remains outstanding.

## Squamifer self-update channel

`SelfUpdateController` constructs no Sparkle updater unless all gates pass: explicit `SquamiferSelfUpdateEnabled=true`, exact fork bundle ID, HTTPS on `squamifer.fr` or `updates.squamifer.fr`, a valid 32-byte public Ed25519 key, and no DSA key. Current builds supply none of the feed/key/enable settings. The menu now uses the separate anonymous GitHub release check; automatic Sparkle self-installation remains unavailable.

`config/SelfUpdate.example.plist` is an unbundled, disabled template. Its URL is a proposed location, not an assertion that a feed is deployed. Before activation: establish the chosen domain/feed, generate and protect a new Sparkle Ed25519 private key outside this repository, merge the public configuration into the app Info.plist, review the validator's current feed prohibition, generate the appcast using Sparkle's supplied tools and sign only final notarized artifacts. Test a complete old-to-new update on disposable installations. Keep automatic downloading disabled unless a later product decision enables it. Never reuse Latest's feed or signing keys.

References: [Sparkle nested signing guidance](https://sparkle-project.org/documentation/sandboxing/), [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). The scripts also use the installed Xcode `notarytool`, `stapler` and `xcodebuild` command help as the toolchain contract.
