# Architecture

Squamifer Update is an incremental fork, preserving Latest's AppKit architecture and version model. The macOS 27 redesign replaces the list/detail storyboard contents with programmatic AppKit views while retaining the window/menu and settings scenes.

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

`OperationHistory` writes a start record atomically before an installer may execute. Failed writes prevent installation. Terminal outcomes retain errors; incomplete records become interrupted on restart, and corrupt files are preserved separately. At most 1000 completed records are retained, alongside any running records. Ignored applications and exact ignored versions are independent persisted preferences.

The main window directly hosts an AppKit `NSSplitViewController`: one searchable application list and one detail pane. The former navigation wrapper and dashboard counters have been removed. History and Settings use separate windows; ignored applications remain available through the menu. `UpdateActionPresentation` pairs the primary label with its update/open intent and an optional external destination. Native glass buttons, a tracking toolbar divider and macOS 27 touch scrolling / refresh controllers provide system chrome. Only verified check results count as current; unresolved applications remain visible in All Apps. Selection and bulk actions filter by installable capability. Queue state changes refresh counts and actions. Settings control appearance and launch route, and diagnostics export a redacted local snapshot.

## Security and delivery boundaries

`SparkleInstallationPolicy` gates internal installation; Sparkle handles signed publisher updates, and `InstallationValidator` independently verifies the installed result. App Store is external. Homebrew is restricted to proven locally managed casks; see HOMEBREW. `DirectDownloadPolicy` is an inactive future extension point, with no extraction or replacement implementation. Remote release notes are bounded, cancellable HTTPS text, rendered without active HTML resources.

`SelfUpdateController` creates a separate own-app updater only when an explicit validated Squamifer configuration is present. No configuration is enabled in current builds. Release scripts operate on committed source, place the helper in a standard nested-code location, and verify all binaries. Notarization is a separate account-dependent step; see RELEASE.
