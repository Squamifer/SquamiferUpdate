# Homebrew provider

The installer uses the local Homebrew executable, never a shell command string. It discovers a configured absolute path, Apple Silicon/Intel default locations and absolute PATH entries. The resolved executable must be a regular executable owned by the current user or root and must not be writable by group/others. Homebrew itself and its installation remain a local trust boundary.

Read-only inventory uses `brew --caskroom` and `brew info --json=v2 --installed --cask`. Inventory is coalesced and cached for 30 seconds. Installation refreshes it immediately. `HOMEBREW_NO_AUTO_UPDATE=1` prevents an upgrade from changing repository definitions automatically. Catalog freshness therefore depends on the user's Homebrew metadata maintenance; Squamifer does not silently run `brew update`.

Installation is offered only for a unique official `homebrew/cask` record with a numeric installed/target version, HTTPS URL, SHA-256, a single app artifact and no package, scripts, custom target, additional dependencies, disabled or pinned state. Allowed uninstall `quit` identifiers must match the scanned bundle ID. The artifact symlink in Caskroom must resolve to the exact scanned application with the recorded installed version; its parent cannot escape Caskroom. The app must have a valid code signature/Team ID and its destination must be writable without privilege escalation. Complex casks remain check-only or use another provider.

The immediately revalidated plan invokes `brew upgrade --cask --verbose TOKEN`. Homebrew operations are serialized in UpdateQueue. Standard input is closed; environment is bounded and noninteractive, analytics/autocleanup/autoupdate disabled. stdout/stderr are drained concurrently (16 MB retained maximum per stream); raw output is not sent to Unified Logging. Known output phase markers are shown without invented percentages. Homebrew enforces the cask download hash/quarantine policy; Squamifer rereads the installed bundle and requires its expected version, bundle ID and unchanged valid signing team before reporting success.

Cancellation sends SIGINT, then SIGTERM after two seconds and SIGKILL after four if the tracked process ignores cancellation. Pipe draining is bounded when that process exits. This is process cancellation, not a transactional rollback; Homebrew descendants and an interrupted filesystem change may need `brew doctor` and a refresh. No claim of atomic rollback is made.

An app-name/catalog match alone never enables installation. The bundled catalog matcher also requires identity evidence and rejects multiple matches. With no local managed plan, its result is check-only.

## Validation on this Mac

Homebrew is not installed at the discovered locations. No real `brew upgrade` has been executed. Tests use a generated fake executable and UUID-scoped temporary app/receipt fixtures; an injected fixture signing policy is limited to those tests. Production signature policy rejects the unsigned fixture. Tests cover the exact upgrade arguments, changed receipt refusal, actual fixture plist replacement/rescan, paths, metadata restrictions, executable checks, stdout/stderr/exit status, timeout, cancellation and operation serialization. A real managed-cask update needs a later explicit human functional trial.

Reference schemas: [Homebrew manpage](https://docs.brew.sh/Manpage), [Cask metadata](https://github.com/Homebrew/brew/blob/main/Library/Homebrew/cask/cask.rb), [moved artifact receipts](https://github.com/Homebrew/brew/blob/main/Library/Homebrew/cask/artifact/moved.rb).
