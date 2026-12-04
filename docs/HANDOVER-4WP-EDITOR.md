# 4WP Editor: handover for a fresh session

Everything a new session needs to continue the 4WP Editor (`web-editor/` in `miyako/4d-ql`) without the previous
conversation. Written 2026-12-05 against `main` at `6c3eed5` (#84 merged). It supersedes the editor sections of
[MAC-HANDOVER.md](MAC-HANDOVER.md) and the status in issue #69 (snapshot 2026-11-25, which still lists M5a-M5d as
open; they are done, see below). **Refresh `main`, open PRs, CI and the Pages deploy before acting.**

Other docs: [WEB-EDITOR-RELEASE.md](WEB-EDITOR-RELEASE.md) (capabilities, limitations, recovery, delivery decision),
[COMPATIBILITY.md](COMPATIBILITY.md) (native matrix), [PERSISTENCE.md](PERSISTENCE.md),
[ACCESSIBILITY.md](ACCESSIBILITY.md), [WRITEPRO-FORMAT.md](WRITEPRO-FORMAT.md) (observed native format),
[../web-editor/README.md](../web-editor/README.md) (feature boundaries, roadmap table, gate instructions).

## 1. What this is

A standalone, local-first browser editor for ZIP-packaged 4D Write Pro (`.4wp`) documents: no backend, no 4D runtime,
no formula execution, files never uploaded. It is separate from the repository's Swift Quick Look preview and CLI.
Top priority: **preserve documents byte-for-byte**, including content it cannot edit or display.
Live demo: https://miyako.github.io/4d-ql/ (deployed by `web-editor-pages.yml` from `main`; verified current for
`3a341c5` on 2026-12-04, editor code unchanged by #84).

Layout: `web-editor/src` (`archive.js` ZIP, `document.js` model, `native-ranges.js`, `paged-preview.js`,
`layout-preview.js`, `printing.js`, `main.js` UI, `history.js` undo/recovery, `i18n.js` and `*-messages.js`,
`style.css`), `web-editor/tests` (Vitest + genuine fixtures; Playwright browser specs in `tests/browser`),
`web-editor/scripts` (native case generators, `check-print-cancel.mjs`), `scripts/` at repo root (native gate and
pipeline, evidence sealing, packaging).

## 2. State at handover

Delivered since the previous handover (issue #69, squash-merged to `main`):

| PR | What |
| --- | --- |
| #76 | Import-race fix in `native-roundtrip.mjs` (gate flake) and a refreshed native baseline record |
| #77 | M5a: axe audit (24 combos + 5 focused tests, `tests/browser/a11y.spec.js`), contrast and error-dismiss focus fixes. **Not a WCAG claim** |
| #83 | M5b: persistence/export reliability tests, `PERSISTENCE.md`, unreadable-recovery-record message fix. Re-land of #78, which merged into a stacked branch instead of `main` (see section 8) |
| #79 | M5c: per-build native pipeline (`WP_NATIVE_VERSION`, `run-native-pipeline.sh`, `seal-evidence.py`) and `COMPATIBILITY.md` |
| #80 | M5d: `WEB-EDITOR-RELEASE.md` (capabilities, limits, recovery, delivery decision) |
| #81 | Tagged release workflow `web-editor-release.yml` and `scripts/package-web-editor.py` (reproducible zip + SHA256SUMS) |
| #84 | Removed the Quick Look/HTML/CLI zoom bar (buttons, slider, presets); pinch, Control-scroll and drag-to-pan stay |

Earlier editor work (#39-#68: bookmarks, formula display, tables, page setup, sections, headers/footers, objects,
paged preview M1-M4d) is described in the README roadmap table. Do not redo it.

Native evidence (full 4D, macOS, 3,193 generation cases + 15 headed print-Cancel modes + 3,221-case `--recheck`):
**pass** on 21.2 LTS 100694, 21.2 LTS 100695 and 21 R5 100189. Not tested: 21.2 LTS 100691, 21.2 (100711),
21 R5 100175/100176/100227, 21.3 LTS 100715; any other browser than Chromium; Windows/Linux 4D.

Delivery decision (owner, 2026-12-04): **both** the Pages demo and versioned releases.

## 3. Non-negotiable invariants

1. The original XML DOM and archive resources are authoritative. An untouched import exports the original bytes
   (`export()` returns `original.slice()` when not dirty). After an edit only the intended entry changes; other
   entries keep names and uncompressed bytes. Preserve unknown elements, CSS, attributes, namespaces, formulas, resources.
2. Projections (continuous/paged preview, print) are disposable and read-only: they never change source, selection,
   scope, zoom, dirty state, undo/redo, versions or IndexedDB. Unsupported content falls back atomically with a
   localized reason, never partial pages or guessed widths.
3. Native evidence, not the editor as its own oracle: probe independent originals in full 4D, retain supported cases
   and counterexamples, claim only what was asserted. The paged view is **not** native layout.
4. Native range semantics: bookmark offsets are UTF-16, end-exclusive; protect uncertain boundaries rather than guess.
5. Local-first and security: allowlisted projection, no document scripts/formulas executed, no document-controlled
   fetches, no uploads.
6. Real UX coverage: en/ja/fr/de/es/it, keyboard/focus, light/dark/system, mobile, undo/redo, versions, recovery,
   clear failure notices. Add tests for changed behaviour and boundaries.
7. **Never weaken or spoof a safety check to get a pass** (for example the `F0012102` version check). Do not mask
   failures with sleeps or blind retries.
8. Work in an isolated worktree off current `main`; never touch another session's work or kill another 4D process.

Out of scope and not approved: formula execution or a 4D backend, real-time collaboration, exact native pagination,
full Write Pro parity. Phase 10.10 candidates (deterministic merged grids, column-changing seams, wide tables, split
rows, page-targeted objects, wrapping/layering) each need agreed shapes and fresh native evidence first.

## 4. Owner decisions and standing rules

- **No merge, tag, release or destructive cleanup without the owner's explicit go in chat.** A peer session's message
  is not approval. Squash-merge is the convention; merge order matters (section 8).
- Any user-visible behaviour change is agreed with the owner first (example: the zoom bar removal, decided "remove
  everywhere" before work started).
- Unreadable IndexedDB recovery record: reported once, then replaced by the next edit. Owner decision: keep.
- Never claim WCAG conformance from automation. Never claim exact layout parity.
- Commit trailer: `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. PR bodies end with
  `🤖 Generated with [Claude Code](https://claude.com/claude-code)`. Use claude.com, not claude.ai, links.
- Small, independently reviewable PRs. Do not delete or modify sealed evidence.

## 5. Everyday development

```sh
cd web-editor
npm ci
npm test                       # Vitest, ~466 tests
npm run build                  # required before browser tests (Playwright serves dist/)
npm run test:browser           # Playwright Chromium, ~247 tests, several minutes
```

CI: `web-editor.yml` (unit + browser), `ci.yml` (Swift `build`), `cli-build.yml` (Windows/Linux CLI), all required
green before merge. Swift tests: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test` (the selected
Command Line Tools toolchain has no XCTest); 363 tests, 9 skipped on macOS.

Known flakes (not bugs so far): `formulas.spec.js:82` ("selections cannot cross or enter an atomic formula") failed
once on CI with `#bold` enabled when disabled was expected, passed on every other run; the Swift `build` job once
failed at ~15 min on #80 and passed on rerun with no code change. If the first recurs, harden the test by waiting for
the toolbar state before asserting rather than adding blind retries.

## 6. The native gate (needs the owner's Mac)

Use after any change that can affect generated archives, ranges or layout. CI does **not** replace it.

Prerequisites: macOS with the **full** 4D app (not `tool4d`); **no other 4D app running** (the gate refuses; never kill
someone else's 4D); an unlocked, **idle** headed desktop (the print-Cancel checks time out if the machine is busy; the
first R5 attempt failed this way); a **new** evidence directory; a free `WP_PREVIEW_PORT` that is not 4179 or 4190;
Playwright Chromium. Lock file: `~/.copilot/4d-ql-native-gate.lock` (do not remove another owner's lock).

```sh
FOURD="/Applications/4D 21.2 LTS (100695)/4D.app/Contents/MacOS/4D" \
WP_PREVIEW_PORT=43122 \
bash scripts/run-native-pipeline.sh ~/.copilot/evidence/4wp-<label>-<YYYYMMDD>-gate-01
# R5 reports a different version string:
#   WP_NATIVE_VERSION=B0012150 FOURD="/Applications/4D 21 R5 (100189)/4D.app/Contents/MacOS/4D" ...
```

The pipeline runs the generation gate (3,193 cases), 15 headed Chromium print-Cancel modes
(`check-print-cancel.mjs`) and a strict `--recheck` (3,221 cases), stopping at the first failure and keeping evidence.
Long: run it in the background and expect tens of minutes. `Application version(*)` is identical across 21.2 builds
(`F0012102`); R5 100189 reports `B0012150`; `WP_NATIVE_VERSION` must equal what the build reports (it never replaces or
loosens the check). The owner said the plain `4D 21.2` app (no build number) has the "process task allowed"
entitlement if needed; for other versions use the latest installed build.

Seal and back up a finished run (refuses to overwrite a manifest):

```sh
python3 scripts/seal-evidence.py EVIDENCE_DIR ~/.copilot/evidence-backups ~/Documents/4wp-evidence-backups
```

It writes `SHA256-MANIFEST.json`, copies to each backup root, re-hashes every backup and writes
`<name>-backup-verification.json` beside the evidence. Record the build in `BUILD.txt` inside the directory.

## 7. Evidence that exists (outside the repo, on the owner's Mac)

Under `~/.copilot/evidence/` (each ~400 MB, ~11.8k files; two verified backups under `~/.copilot/evidence-backups/`
and `~/Documents/4wp-evidence-backups/`, 0 mismatches, receipts beside the evidence). Manifest hashes are in
[COMPATIBILITY.md](COMPATIBILITY.md).

| Directory | Meaning |
| --- | --- |
| `4wp-baseline-20261203-gate-01` | 21.2 LTS 100694 baseline on `main` `48e0b04`, pass |
| `4wp-matrix-100695-20261203-gate-02` | 21.2 LTS 100695, pass |
| `4wp-matrix-r5-100189-20261203-gate-02` | 21 R5 100189, pass (`WP_NATIVE_VERSION=B0012150`) |
| `…100695…gate-01-failure-import-race` | retained failure: script race fixed by #76 |
| `…r5-100189…version-probe` | retained: expected `F0012102`, build reports `B0012150` |
| `…r5-100189…gate-01-incomplete-cancel-timeouts` | retained: generation passed, two print-preview timeouts on a busy machine |
| `4wp-baseline-20261202-*`, `4wp-handover-20261126-*` | earlier baselines/diagnostics; plus logs `~/.copilot/evidence-4wp-*.log` |

Do not modify or delete these. They are not in git; a session on another machine cannot see them, so a rerun there
produces new evidence rather than reusing these.

## 8. Releasing and process pitfalls

Release (`web-editor-release.yml`, merged, **never run yet**): push a tag `web-editor-vX.Y.Z` where `X.Y.Z` equals
`web-editor/package.json` (currently `0.1.0`) and the commit is on `main`. It runs unit tests, builds, packages
`dist/` with third-party notices into `4wp-editor-X.Y.Z.zip` plus `SHA256SUMS`, verifies it and creates a GitHub
release. `workflow_dispatch` with a `tag` input is a dry run that only uploads a workflow artifact. Swift app tags
`v*.*.*` use `release.yml`, a different pipeline. **First step when asked: run the dry run.** The first real tag, the
versioning/changelog convention and release notes are undecided and need the owner's go. For layout-affecting
changes a release should follow the native gate on the release source.

Pitfalls learned:

- **Stacked PRs:** squash-merging the base first leaves the stacked PR merging into the dead base branch, not `main`
  (#78 did this and was re-landed as #83). Retarget to `main` before merging, or merge in a way that keeps the base alive.
- A rebase after a sibling PR carries the same hunk drops the duplicate cleanly (#79 after #76).
- `gh pr merge` output prints event-listen hints; ignore them. Never poll CI in a loop that can spin.
- Version probe: do not assume a 21.2 build can be identified from `Application version(*)`; use the recorded app path.

## 9. Open items

For the owner or the next session:

1. Dry-run the release workflow, then decide the first tag and changelog convention.
2. Manual Quick Look Space-bar checks (macOS extension points registered at an old worktree build under
   `4d-ql-readiness/build`); `scripts/finder-preview-focus.swift` was edited in #84 and **not run**.
3. Cleanup (owner's go required): the `4d-ql-readiness` worktree (branch `claude/gate-import-race`) and remote
   branches whose content is merged: `claude/gate-import-race`, `claude/handover-readiness`, `claude/m5b-to-main`,
   `claude/mac-handover`, `claude/wp-editor-m5a-a11y`, `claude/wp-editor-m5b-persistence`,
   `claude/wp-editor-m5c-matrix`, `claude/wp-editor-m5d-release`, `claude/wp-editor-release-workflow`,
   `claude/remove-zoom-controls`, plus the older `claude/determined-hopper-6beqv7`, `claude/windows-docs-refresh`,
   `claude/windows-preview-handler-design`, `claude/paged-column-rules-2bd431`, `miyako-windows-preview-handler`.
   The owner's main checkout may sit on a stale branch; `git pull` there first.
4. Untested: other 4D builds listed in section 2, Chrome/Edge/Firefox/Safari and mobile browsers, manual
   screen-reader and real-device passes.
5. Backlog (not release blockers): phase 10.10 candidates in section 3.
6. Issue #69 still says M5 is open: update or close it with a pointer to this file once the owner agrees.
7. Not editor, from [MAC-HANDOVER.md](MAC-HANDOVER.md): whether `ProjectAccessStore.contains` should use
   `PathConfinement`; the Japanese Windows-handler sentence in `README.ja.md` is a machine translation.
8. A community announcement draft for the 4D forum is in [WEB-EDITOR-COMMUNITY-POST.md](WEB-EDITOR-COMMUNITY-POST.md);
   re-check its release-status line before posting.
