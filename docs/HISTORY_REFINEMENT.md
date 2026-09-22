# History refinement — 2026-09-22

Small local phase after V1.1.0, on `codex/history-refinement`. This is unreleased development work; no public tag, feed or release asset was replaced.

## Result

- Search local history by application name, identifier, provider, version or localized outcome. All query words must match; matching ignores case and accents.
- “Needs attention” includes failed and interrupted operations, excluding intentional cancellation and external handoffs.
- Selectable, scrollable details show the error before technical metadata. Legacy error text is redacted again at display time.
- Selection follows the operation UUID across refreshes. Unchanged details retain their text selection and reading position; filtering out an operation or deselecting it clears stale details.
- Columns fit the window down to its existing 700 × 440 content minimum. Column fitting runs once per viewport width to avoid repeated layout work.
- Finishing an operation immediately enforces the terminal journal retention limit, including on disk. Running operations remain protected.

The history cannot run an installer or retry a historical action. Filtering stays in memory. A read-only Debug preview contains fictitious records and never writes them to the user's journal; it is excluded from Release builds.

## Validation

- `./script/build_and_run.sh --test`: **165 passed, zero failures, zero skips**, no warnings in the test result. Final result: `.build/Test-20260922-045054.xcresult`; log: `.build/logs/test-20260922-045054.log`.
- Five added regressions cover immediate on-disk retention, combined query/scope semantics, legacy diagnostic redaction, selection/reading preservation, and minimum-width/resizing layout stability.
- `./script/build_and_run.sh --preview-history`: successful build, strict signature verification and actual Debug launch. Final launch log: `.build/logs/build-20260922-045114.log`.
- Computer-use inspection confirmed the compact 700 × 440 window, search without accents, combined filtering, long diagnostic scrolling, and the visible no-results message. The actual history window also opened and read its existing journal correctly at 820 × 520. No installed application was updated and no fictitious entry was inserted into the real history.
- Earlier visual checks caught selected-text contrast, an empty-state overlay hidden behind the scroll view, and column overflow. A subsequent runtime log check caught repeated layout passes; viewport-width guarding corrected it. Final running PID 4163 logged its successful launch, with no repeated-layout or unsatisfiable-constraint messages in the inspected five-minute window.
- `git diff --check`, both FR/EN localization property-list checks and the shell-script syntax check passed.

These are local automated and assistant visual checks, not a new human aesthetic or VoiceOver approval. No new release packaging, notarization or second-Mac validation was performed in this small phase.
