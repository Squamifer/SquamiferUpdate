# Diagnostic preview — 2026-09-22

Small local phase following history refinement, on `codex/diagnostic-preview`. This is unreleased development work; public V1.1.0 assets and the signed feed remain unchanged.

## Result

“Export diagnostic…” now opens a native preview with Copy, Save and Close actions. Opening the preview does not write a file, modify the clipboard or send a report. Application inventory and operation details are optional, excluded by default on every opening.

The basic report contains system/application versions, local configuration, provider availability and aggregate result counts. The optional details add per-application result state, check date, cached/ignored/snoozed flags and up to 50 recent operations. Cached results are explicitly unverified; unknown and failed checks never become current. Homebrew availability is reported without its installation path, and application bundle paths are omitted.

An immutable report snapshot backs preview, copy and save. Toggling the details does not regenerate the snapshot or change the clipboard. Redaction is applied to current and historical fields independently so the per-field size bound does not truncate a long report. The report remains potentially identifying when details are included; the UI invites the user to review it before sharing and does not claim anonymity.

## Validation

- `./script/build_and_run.sh --test`: **169 passed, zero failures, zero skips**, no runtime warnings in the result. Evidence: `.build/Test-20260922-050001.xcresult` and `.build/logs/test-20260922-050001.log`.
- Four new tests cover result/freshness semantics, omission of detailed data by default, current/legacy redaction and long-report retention, and faithful preview/copy/file output. Clipboard tests use a private named pasteboard; file tests write only into disposable fixture directories.
- Actual app launch and strict signature verification passed using `./script/build_and_run.sh --verify`. The final clean rebuild log is `.build/logs/build-20260922-050513.log`, running PID 5393. A strings-only incremental rebuild had failed strict signature verification because updated FR/EN resources retained the previous seal; cleaning the owned Debug build products and rebuilding resolved the local artifact failure. The check was not bypassed and no distribution configuration changed.
- Computer-use inspection confirmed readable native preview, details excluded initially, optional detailed content, unchanged generated timestamp when toggling, and return to the preview after cancelling the nested save panel. A real save displayed “Enregistré.” and Close returned to the main window. The final rebuilt app was reopened and the final localized description/default state inspected again.
- Real saved summary: `.build/diagnostic-preview-smoke-20260922-030119.txt`, **556 bytes**, compared byte-for-byte with the text displayed in the preview. SHA-256: `07a8a278f8e5e4c35abc27bafcb0e3d446bc60b530216fe819c4db24fc1f16c4`. This local smoke-test file is ignored by Git and is not a public artifact.
- The first successful runtime inspection (PID 5090) had no repeated-layout or unsatisfiable-constraint messages in the inspected log interval. FR/EN property-list validation and `git diff --check` passed.

No unrelated installed application was updated. This phase did not publish a new release, validate another Mac or conduct human VoiceOver/aesthetic acceptance.
