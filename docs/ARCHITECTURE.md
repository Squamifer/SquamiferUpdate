# Architecture

Squamifer Update is an incremental fork, preserving Latest's AppKit/storyboard UI and version model.

## Existing flow

`AppDirectoryStore → AppDirectory → BundleCollector → AppLibrary → UpdateCheckCoordinator → provider checker → AppDataStore → AppKit list / release notes`.

`App.Update.Action → UpdateQueue → UpdateOperation → provider installer → refresh installed bundle`.

Completion explicitly rereads the bundle and validates its identifier, expected version fields and publisher before refreshing the store. A validation in flight cannot be bypassed by a repeated completion callback. Bundle URL identifies a specific installation; bundle ID identifies publisher application identity and cannot distinguish duplicate installations.

## Target contracts

- Provider source and capability are independent. Capabilities: Installable, Downloadable, Check Only, External Updater, Unsupported.
- Only an Installable action is eligible for Update All.
- Stages carry actual provider events: preparation, download bytes (unknown total allowed), extraction when exposed, installation, validation, terminal result. Do not invent percentages.
- Every successful install rereads the exact bundle's Info.plist and validates identity/version before history records success.
- Homebrew requires an installed cask record plus an unambiguous app artifact resolving to the scanned path. Commands use `Process.executableURL` and separate arguments, never a shell.
- Sparkle retains its official validation/install machinery and publisher feed; where unsafe or unsupported, use an explicit external action.
- App Store uses an external official update action while private installation is quarantined.
- Future direct download accepts only curated HTTPS metadata and verifiable bundle/version/team/signature/Gatekeeper policy. No generic archive installer is enabled.

## Persistence and ownership

UserDefaults belong to `fr.squamifer.Update`; no automatic migration of Latest preferences. Cache and local operation history live under the same application namespace. Local history contains timestamps, versions, source, outcome and useful errors; no secrets. Scanner, repository, store and queue each own mutable state on an explicit serial executor; AppKit delivery runs on main.
