# macOS session handover

> **Editor status is superseded by [HANDOVER-4WP-EDITOR.md](HANDOVER-4WP-EDITOR.md)** (2026-12-05). The "Write Pro editor"
> section below predates #68-#84. The Swift/Windows items here are unchanged.

Written at the end of a cloud (Linux) session so work can resume on a Mac. Repo
state described here is `main` at `bae7551` (#73 merged). Everything below marked
**not verified** could not be checked from Linux.

## State of the repository

- No uncommitted or stashed work remains from the cloud session.
- Merged this session: #70 (component-wise path confinement, Windows UNC,
  long-path and reparse-point handling), #72 (Windows Explorer preview handler,
  authored in the Windows session), #73 (Windows docs refresh). #71 (design
  proposal) was closed after its open items were folded into #72.
- Branches left on the remote. All their content is merged (squashed) or closed;
  delete them when convenient, nothing needs rescuing:
  `claude/determined-hopper-6beqv7`, `claude/windows-preview-handler-design`,
  `claude/windows-docs-refresh`, `miyako-windows-preview-handler`,
  `claude/paged-column-rules-2bd431` (its change merged as #68).
- A local `main` that predates these merges needs `git pull`.

## Do first on the Mac

1. `git pull` on `main`, then `swift test`. The cloud session had no Swift
   toolchain, so #70 was only compiled and tested by hosted CI (Windows and Linux
   CLI jobs plus the `build` job, all green). Pay attention to anything touching
   `FormDependencies`, `LabelAnalyzer`, `CatalogAnalyzer`, `ByteSource` and the new
   `PathConfinementTests` (its Windows-only tests skip on macOS).
2. `scripts/build.sh --register`, then Space on a `.4DForm` inside a project, a
   `.4lbp` that resolves its table form, and a `.4DCatalog` with a
   `catalog_editor.json`. These are the macOS paths whose path handling now goes
   through `PathConfinement.canonicalURL`/`contains`. Expected behavior is
   unchanged; on macOS `canonicalURL` is still
   `standardizedFileURL.resolvingSymlinksInPath()`. Confirm a symbolic link that
   escapes the project still produces the "escapes" notice.
3. **Not changed, still textual:** `Sources/FourDProjectAccess/ProjectAccessStore.swift`
   (`contains` uses `path == root || path.hasPrefix(root + "/")`) and the `hasPrefix("/")`
   checks in `ProjectPreviewExchange` and `ProjectPreviewServiceProtocol`. They are
   macOS-only and sit behind bookmark checks, so #70 left them alone. Decide
   whether to move `ProjectAccessStore.contains` onto `PathConfinement` for
   consistency (a small, testable change).
4. Read the Japanese sentence added to `README.ja.md` about the Windows preview
   handler; it is a machine translation by the cloud session.

## Write Pro editor (`web-editor/`)

- Phases 1 to 10.9.7 are merged on `main`; 10.10 (further layout parity) and 11
  (release readiness) are **Proposed**, not approved.
- **Stale text to fix first:** `web-editor/README.md` still says `main` is at
  `4ea912a` / #67 and that 10.9.7 (rules between columns) is "in progress, awaiting
  review". #68 (M4d) is already merged, so the snapshot paragraph, the "In
  progress" wording and the 10.9.7 row need updating. Also check whether the Pages
  deployment matches `main`: **not verified**.
- Run locally: `cd web-editor && npm ci && npm test`, and `npm run test:browser`
  (needs Playwright Chromium).
- Any further layout parity (10.10) needs the native oracle: author shapes in
  full 4D and compare native PDF output. That needs 4D on the Mac:
  `bash scripts/check-web-editor-native.sh /absolute/path/to/new-evidence-directory`
  (defaults to `/Applications/4D 21.2/4D.app/Contents/MacOS/4D`; set `FOURD` to
  override; tool4d is not a substitute). The output directory must not exist.
- Phase 11 can be started without 4D: accessibility, mobile usability, a
  compatibility matrix, export/recovery reliability, and written release criteria.
  Agree the criteria before building anything.

## Windows work still open (needs Windows or 4D captures)

From `docs/WINDOWS-HANDOVER.md` and the "Open items and follow-ups" section of
`docs/WINDOWS-PREVIEW-HANDLER.md`:

- Manual Explorer preview-pane checks on Windows 10 and 11 (activation in
  `prevhost.exe` is verified; the pane UI is not automated), helper latency,
  signing/SmartScreen, an ARM64 build, and the dark-mode decision.
- Handover items 2 and 3: more native form references and per-control pixel
  scores, other display scales, Windows 10 font metrics.
- CI pins the Windows build to `windows-2022` because `windows-latest` (Visual
  Studio 18) fails with STL1000 against Swift 6.4.2's Clang 21. Remove the pin
  when a newer Swift toolchain is used.
- Hosted Windows CI reported 304 tests, 0 failures, 4 skipped (two need
  macOS-measured font metrics, two need `FOURD_SAMPLES`). A separate local Windows
  run reported 10 skips whose detail is unknown.

## Tooling notes

- `miyako/skills` (4D agent skills) was cloned read-only in the cloud session; it
  targets 4D projects, not this Swift/web codebase. Relevant if form fixtures are
  touched: `4dform`, `4dcss`, and `4dtools` (provisions `fourdform` for PNG
  previews). It is not vendored as a submodule here.
- Cloud sessions here cannot push to `main` or force-push; work lands through
  PRs, and merges were squash merges pinned to the checked head SHA.

## Status after the macOS session (2026-11-26)

- Verified on macOS with full Xcode (`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`; Command Line Tools alone lack XCTest): 367 tests, 9 skipped, 0 failures. Web editor: 451 unit and 213 production-browser tests pass (browser printing specs need Poppler, `brew install poppler`).
- `ProjectAccessStore.contains` was left unchanged (optional item 3 above; not requested).
- `web-editor/README.md` status text corrected to #68.
- Native gate re-run on 2026-11-26 with 4D 21.2 LTS build 100694 (`F0012102`), fresh evidence `~/.copilot/evidence/4wp-handover-20261126-gate-01`: 3,193 generation cases passed, all 15 headed print-Cancel modes passed, and the strict `--recheck` passed 3,221 cases. Sealed (SHA256-MANIFEST.json, 11,815 files, manifest SHA-256 `050973719540d0517daf5952eddca1c4cd8c7192eec65a8a6b849d2051feb693`) and copied to `~/.copilot/evidence-backups/4wp-handover-20261126-gate-01` with 0 mismatches (receipt `~/.copilot/evidence/4wp-handover-20261126-backup-verification.json`). A first Cancel attempt failed on the default port 4190 (blocked by fetch, "bad port"); set `WP_PREVIEW_PORT` (43614 worked) and keep that failure log.
- Still **not done**: the #68 successor baseline comparison (`reproduce-paged.mjs` requires the #67 evidence), M5a-M5c audits, the compatibility matrix beyond 21.2 LTS build 100694 (build 100691 and 21 R5 untested), and the manual Quick Look Space-bar checks (the worktree build is currently the registered extension).
- `scripts/build.sh --register` was run from the worktree; keep that worktree, or re-register an installed app.

## Status after the baseline re-run (2026-12-03)

- **The 2026-11-26 evidence and every earlier sealed baseline (#67, #68) and backup are gone** from `~/.copilot/evidence` and `~/.copilot/evidence-backups` (removed by something other than the agent between 11/26 and 11/30; not recoverable from local snapshots). Paths named above no longer exist. The #68 successor comparison against the old sealed baseline therefore cannot be done.
- **New baseline, from `main` at `48e0b04`** (4D 21.2 LTS build 100694, `F0012102`): 3,193 generation cases, all 15 headed print-Cancel modes and the 3,221-case strict recheck passed. Evidence `~/.copilot/evidence/4wp-baseline-20261203-gate-01` (11,814 files; manifest SHA-256 `da08bbdd11dd72ead993fc7d3d5b103f4c6210e10323d7a3357efffcf26d51c2`), verified copies in `~/.copilot/evidence-backups/` and `~/Documents/4wp-evidence-backups/` (0 mismatches each; receipt next to the evidence). Failed and diagnostic runs are kept beside it as `4wp-baseline-20261202-gate-01-failure`, `-gate-02`, `-gate-03-diag`, `-gate-04-failure`. Use this as the baseline for future successor comparisons; it is a new baseline, not a comparison with #68.
- **Gate script race fixed** (`web-editor/scripts/native-roundtrip.mjs`): the editor opens on a sample document that already reads "Ready", so waiting for "Ready" after an import returned before the import finished; the late render then discarded the selection and left "Create from selection" disabled. It failed four consecutive runs on 2026-12-02/03 and never in isolation. The script now also waits for the sample document to be replaced. No editor code changed.
- Still open: M5a-M5c audits, 4D builds other than 100694, the manual Quick Look Space-bar checks, the owner's delivery decision. A 4D 21.2 LTS (100695) app opened by the user blocks the recheck ("already running"); close other 4D apps before the gate.
