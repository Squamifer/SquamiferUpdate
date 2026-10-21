# Public release workflow — V1.2

V1.0.0, V1.1.0 and their original assets are immutable; see [V1 evidence](V1.md) and [V1.1 evidence](V1.1.md). V1.1 introduced the signed Sparkle channel, retained by V1.2. The creator authorized public distribution through `Squamifer/SquamiferUpdate`. Packages remain **ad hoc signed and not notarized** until a Developer ID membership is available. No Gatekeeper setting is changed.

Use Python 3.10+ for the Finder metadata tools (not included in the app):

```sh
python3 -m venv .local/dmg-tools
.local/dmg-tools/bin/python -m pip install -r script/requirements-release.txt
./script/build_and_run.sh --test
./script/test_sparkle_install.sh
# Commit the reviewed source first.
./script/release.sh --unsigned 1.2.0 3
./script/generate_update_feed.sh '/absolute/path/Payload/Squamifer Update.app' '/absolute/path/release-output'
```

The second script signs an app-only ZIP and `appcast.xml` using Sparkle 2.9.6 and the dedicated `fr.squamifer.Update` Keychain account. It refuses a public-key mismatch or existing output files. The private key is never exported. Release notes are embedded in the signed feed; editing the feed after signing invalidates it. Preserve the signing key securely using your normal encrypted Mac/Keychain backup process; losing it can require manual reinstallation.

Upload the DMG, app-only ZIP, signed appcast, exact application and Sparkle source ZIPs, and SHA-256 checksums to a GitHub release draft. Confirm all bytes against the packaged payload, launch the exact app from the final DMG, inspect Finder, then publish the new version/tag. Verify the anonymous latest-release endpoint, download and compare all public assets, and test the in-app check. Never move an existing tag or replace a released binary.

The feed URL is fixed to `https://github.com/Squamifer/SquamiferUpdate/releases/latest/download/appcast.xml`. The signed enclosure uses the immutable version-specific asset URL. Each future stable release must include a valid signed feed, otherwise the stable endpoint will stop serving updates.

The DMG uses macOS 27 `diskutil image`, a temporary APFS mount, a generated Retina background and Finder metadata. It contains the app, Applications link, installation instructions, licence notices and corresponding source. The unsigned mode omits the inactive privileged helper and daemon. See [V1.1 validation](V1.1.md).

# Reproducible local packaging and future distribution

These scripts build from a clean Git commit and retain logs, an `.xcarchive`, validation JSON, source archives and SHA-256 evidence. They reproduce the workflow and inputs; timestamps and signatures mean output bytes are not claimed to be deterministic. Requirements: macOS/Xcode 27, command-line tools, Python 3 and a local signing certificate/private key. Xcode may fetch the pinned public Sparkle package. No remote provisioning is enabled.

## Local engineering validation

```sh
./script/release.sh --check
./script/build_and_run.sh --test
./script/release.sh --local 0.2.0 1
```

`--local` requires an Apple Development identity and explicitly labels the DMG **Development**. It produces an optimized Release Apple Silicon build with numeric version/build, the signed self-update channel, Hardened Runtime and inside-out signatures for Sparkle's Installer/Downloader XPC services, Autoupdate, Updater.app, framework, the read-only fork helper and the main app. The helper is embedded in `Contents/Library/HelperTools`, with matching launchd path and actual certificate team constraint. It is never registered by this workflow.

The app and helper target arm64: Xcode 27 deprecates x86_64 for the macOS 27 deployment target. Prebuilt Sparkle components may retain an additional Intel slice. DMG creation uses macOS 27 `diskutil image create from` (APFS volume, UDZO compression); verification remains read-only.

The certificate is selected from the local keychain; optional `SQUAMIFER_SIGNING_IDENTITY` specifies its SHA-1 fingerprint. No team is committed. Build products/staging live under `~/Library/Caches/fr.squamifer.Update` to avoid Finder metadata acquired in Documents. Distinct runs retain separate staging/output paths; nothing overwrites an earlier package. `.local`, `.build` and `dist` are ignored by Git.

Each DMG includes the application, an Applications alias, GPL text, legal and Sparkle notices, the exact fork source commit and the exact Sparkle source revision recorded in Package.resolved. The archive and DMG are retained at the paths printed by the script. `release.json` records those paths and the source commit. `validate_release.py` checks actual files, every Mach-O signature/team/runtime/Apple Silicon architecture, release entitlements, private-framework dependencies, identity, pinned signed-feed configuration, launchd constraints, licences, DMG integrity/signature and hash.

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

`SelfUpdateController` constructs Sparkle only when the explicit Release flag, exact fork bundle ID, fixed GitHub feed URL, dedicated public Ed25519 key and required verification flags all match. Debug remains disabled and uses the manual GitHub checker. The controller pins its feed through the Sparkle delegate as well as the bundle configuration. Latest's feed and keys are never reused.

`SURequireSignedFeed` and `SUVerifyUpdateBeforeExtraction` are enabled; `SUSignedFeedFailureExpirationInterval=0` prevents unsigned-feed fallback. Automatic checks/downloads/installations of Squamifer itself remain disabled. Users choose **Check for Updates…**, review the native Sparkle dialog and request installation.

The separate optional application-check scheduler only checks installed third-party applications while Squamifer is running. It does not grant permission to install them.

References: [Sparkle nested signing guidance](https://sparkle-project.org/documentation/sandboxing/), [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). The scripts also use the installed Xcode `notarytool`, `stapler` and `xcodebuild` command help as the toolchain contract.
