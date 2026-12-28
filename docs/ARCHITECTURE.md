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

The main window directly hosts an AppKit `NSSplitViewController`: one searchable application list and one detail pane. The former navigation wrapper and dashboard counters have been removed. History and Settings use separate windows; ignored applications remain available through the menu. `UpdateActionPresentation` pairs the primary label with its update/open/recheck intent and an optional external destination. Native glass buttons, a tracking toolbar divider and macOS 27 touch scrolling / refresh controllers provide system chrome. Only verified check results count as current; unresolved applications remain visible in All Apps. Selection and bulk actions filter by installable capability. Queue state changes refresh counts and actions. Settings control appearance and launch route, and diagnostics export a redacted local snapshot.

## Security and delivery boundaries

`SparkleInstallationPolicy` gates internal installation; Sparkle handles signed publisher updates, and `InstallationValidator` independently verifies the installed result. App Store is external. Homebrew is restricted to proven locally managed casks; see HOMEBREW. `DirectDownloadPolicy` is an inactive future extension point, with no extraction or replacement implementation. Remote release notes are bounded, cancellable HTTPS text, rendered without active HTML resources.

`SelfUpdateController` creates a separate own-app updater only when an explicit validated Squamifer configuration is present. Release builds pin the GitHub feed and dedicated Ed25519 key, require signed feeds and pre-extraction verification, and disable unsigned-feed fallback. Debug uses the manual GitHub checker. Release scripts operate on committed source, place the helper in a standard nested-code location, and verify all binaries. Notarization is a separate account-dependent step; see RELEASE.


## V1.1 checking and interface

`CheckResultCache` stores bounded, display-only snapshots. Restored results cannot execute an installer; bundle path/identity/version/source/modification time must match, and the next check restores live capabilities. Changed bundle metadata clears stale installer closures. `AppDataStore` uses an indexed identity lookup during rescans and keeps per-version snooze dates separate from ignored state.

`UpdateCheckCoordinator` owns a pending/active bundle map on its serial scheduler. A nonblocking completion operation sequences batches, coalesces duplicate requests and prioritizes older results. It creates the Homebrew repository only when needed. External handoffs are recorded and reread on activation; directory monitoring handles subsequent installations.

`BackgroundActivityController` owns optional scheduling, menu bar presence and notification delivery. `CheckFrequency` and `UpdateNotificationLedger` are pure policy types tested without granting OS permissions. A single timer targets the next due check or snooze expiry; manual mode without a snooze has none. `LoginItem` wraps the optional macOS login item, off by default, and never stores its state; it also recognizes a login launch, for which `MainWindowController` keeps its window closed.

`PublisherMonitor` remembers the declared publisher of each installed path beside the update check, never in its way, and `AppDataStore` attaches a `PublisherChange` to the application until the user acknowledges it. It describes signatures; `InstallationValidator` alone decides whether something may be installed.

`UpdateIntents` exposes two App Intents. The background one marks `AppDelegate.isServingBackgroundIntent`, so an application started for it keeps its window closed. No automatic installation is introduced.

The detail pane uses a single scrollable document for identity, freshness, actions, operation steps and inert release notes. UI state follows actual queue events. `--preview-ui` in the build/run script opens a clearly identified, inert Debug visual fixture; it is excluded from Release code. The standalone Sparkle probe under `script/fixtures` is never bundled in the product.
