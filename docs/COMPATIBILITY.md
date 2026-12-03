# 4WP Editor compatibility matrix (M5c)

Issue #69, milestone M5c. Dated 2026-12-03. "Pass" means the full native pipeline completed on that exact build:
generation gate (3,193 import/export/reopen cases in the full 4D application), all 15 headed Chromium print-Cancel
modes, and the strict `--recheck` (3,221 cases), run uninterrupted on a new evidence directory.
Anything not listed was **not tested**. Native results cover the specific behaviours the gate asserts (round trip,
range semantics, supported page/section/column/table/object shapes), not exact layout parity.

## Full 4D (macOS)

| 4D build | App | Reported `Application version(*)` | Result | Evidence |
| --- | --- | --- | --- | --- |
| 21.2 LTS 100694 | `4D 21.2 LTS (100694)` | `F0012102` | Pass (baseline, `main` 48e0b04) | `~/.copilot/evidence/4wp-baseline-20261203-gate-01`, manifest `da08bbdd…51c2` |
| 21.2 LTS 100695 | `4D 21.2 LTS (100695)` | `F0012102` | Pass (3,193 / 15 modes / 3,221) | `~/.copilot/evidence/4wp-matrix-100695-20261203-gate-02`, manifest `e08fdd2e…3ce8` |
| 21 R5 100189 | `4D 21 R5 (100189)` | `B0012150` | Pass (3,193 / 15 modes / 3,221) | `~/.copilot/evidence/4wp-matrix-r5-100189-20261203-gate-02`, manifest `df024692…3c3b` |
| 21.2 LTS 100691, 21.2 (100711), 21 R5 100175 / 100176, 21.3 LTS 100715 | installed | not recorded | Not tested | none |

Every sealed directory has two verified copies (`~/.copilot/evidence-backups`, `~/Documents/4wp-evidence-backups`,
0 mismatches) and a `…-backup-verification.json` receipt next to the evidence.

Notes on the evidence:

- The same repository cases and expectations ran on all three builds; no per-build expectations were needed.
- The gate's version check is `Application version(*)`, which is identical for every 21.2 build (the build number is
  not part of it), so a 21.2 build result is established by the recorded app path and `BUILD.txt`, not by that string.
- R5 reports `B0012150`. The gate defaults to `F0012102`; for R5 it was run with `WP_NATIVE_VERSION=B0012150`, which
  must equal what the build reports. The check was not removed or loosened, and 21.2 behaves as before.
- Retained non-passing runs: `4wp-matrix-100695-20261203-gate-01-failure-import-race` (script race, fixed in #76's
  change), `4wp-matrix-r5-100189-20261203-version-probe` (expected string mismatch, used to learn `B0012150`),
  `4wp-matrix-r5-100189-20261203-gate-01-incomplete-cancel-timeouts` (generation passed; two headed print-preview
  timeouts in the browser step while the machine was busy; not caused by 4D; superseded by the clean gate-02).
- Not claimed: Windows or Linux 4D, 4D Server, other builds, or any behaviour the gate does not assert.

## Browsers and platforms

| Environment | Result |
| --- | --- |
| Chromium via Playwright 1.65 (headless unit/browser suites, headed Cancel checks), macOS | Pass: unit 466, browser 247 on the M5b branch; Cancel modes above |
| Chrome, Edge, Firefox, Safari (desktop), iOS/Android browsers | Not tested |
| Windows, Linux hosts | Not tested (CI runs the Vitest and Playwright suites on Linux; see `web-editor.yml`) |

Accessibility audit limits: `docs/ACCESSIBILITY.md`. Persistence and export guarantees: `docs/PERSISTENCE.md`.

## Reproducing

```sh
FOURD='/Applications/4D 21 R5 (100189)/4D.app/Contents/MacOS/4D' WP_NATIVE_VERSION=B0012150 \
WP_PREVIEW_PORT=43123 bash scripts/run-native-pipeline.sh ~/.copilot/evidence/NEW-NAME
python3 scripts/seal-evidence.py ~/.copilot/evidence/NEW-NAME ~/.copilot/evidence-backups ~/Documents/4wp-evidence-backups
```

Close every other 4D app first (the gate refuses to run beside one and never stops it), use a free port other than
4179/4190, and keep the machine idle: the headed print-preview checks are sensitive to focus changes.
