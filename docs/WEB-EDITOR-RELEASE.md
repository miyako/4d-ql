# 4WP Editor: capabilities, limitations and release status

Written for issue #69 (M5d) on 2026-12-04, against `main` at `48e0b04` (nothing from #76–#79 merged yet).
Where a statement depends on those PRs it says so. Detail lives in [web-editor/README.md](../web-editor/README.md);
this page is the short version and states only what is backed by tests or native evidence.

## What it is

A local-first browser editor for ZIP-packaged 4D Write Pro (`.4wp`) documents. Files are processed in the browser,
never uploaded. It has no backend, does not run the 4D runtime and never executes formulas or document scripts.
The first rule is **document preservation**: an untouched import downloads byte-identical, and after an edit only the
intended XML entry changes while other archive entries keep their uncompressed bytes.

## Capabilities (each scoped; see the README for exact shapes)

- Open, edit and download genuine `.4wp` files: cross-run text, character and paragraph formatting, styles, lists,
  basic tables, pictures, links, sanitized paste, find/replace, undo/redo, named versions, local recovery.
- Native bookmarks with UTF-16, end-exclusive ranges; unsupported or ambiguous ranges are protected, not guessed.
- Read-only display of formula source and distinguishable stored values; unsupported formula forms stay protected.
- Page setup, sections and breaks, columns and tab stops, headers/footers (with first/left/right variants),
  bounded picture and text-box editing and placement.
- Best-effort paged preview and browser printing for the admitted subset (paragraphs, flat lists, supported tables,
  2–4 equal columns, continuous seams, supported anchored objects, rules between columns), with an explicit
  localized continuous fallback for everything else.
- Six UI languages (en, ja, fr, de, es, it), system/light/dark themes, mobile layouts.

## Limitations that stay explicit

- The paged view is a browser projection, **not native 4D layout**. Line breaks, page counts and object coordinates
  are not claimed to match 4D. Native evidence covers specific membership and structure claims only.
- Outside the admitted subset: unresolved or contradictory merged grids, tables wider than their column, over-tall
  or split row bands, column-changing or square-paper-rotating seams, page-targeted or seam-associated objects,
  true text wrap around objects (square wrap is a reserved box plus a notice), arbitrary object layering.
- Limits: 16 MiB archive, 32 MiB expanded, 512 entries; paged preview falls back above 500 sheets or 100,000 measured
  graphemes. Over-limit or malformed archives are rejected with a message, never partially opened.
- Out of scope and not approved: formula execution or a 4D backend, real-time collaboration, exact pagination,
  full Write Pro parity.

## Failure and recovery behaviour

Recovery (IndexedDB) is a convenience copy; the downloaded `.4wp` is the durable output.

- Storage unavailable, full or failing: a notice is shown, the draft is never reported as saved, editing and
  download keep working.
- A second tab with a newer session is never overwritten; the stale tab reports the conflict.
- An unreadable recovery record is reported once, then replaced by the next edit (owner decision).
- Reload restores the document, undo and redo stacks and named versions.

Tests and the open limits: `docs/PERSISTENCE.md` (#78). Accessibility audit and its limits, which is **not** a WCAG
conformance claim: `docs/ACCESSIBILITY.md` (#77).

## Compatibility (summary; full matrix in `docs/COMPATIBILITY.md`, #79)

| Full 4D (macOS) | Result |
| --- | --- |
| 21.2 LTS 100694 | Pass |
| 21.2 LTS 100695 | Pass |
| 21 R5 100189 | Pass (reports `B0012150`) |
| Other builds (100691, 100711, 21 R5 100175/100176, 21.3 LTS 100715) | Not tested |

"Pass" = 3,193 generation cases, 15 headed print-Cancel modes and the 3,221-case strict recheck on that build.
Browsers: Chromium (Playwright) on macOS only; Chrome, Edge, Firefox, Safari and mobile browsers are not tested.

## Operational prerequisites (maintainers)

Node.js 22.12+ (or 20.19+), `npm ci`, Playwright Chromium, Poppler tools for the printing specs; for the native gate,
macOS with the **full** 4D app (not `tool4d`), no other 4D app running, a headed desktop that stays idle, a new
evidence directory and a free port other than 4179/4190. `scripts/run-native-pipeline.sh` and
`scripts/seal-evidence.py` (#79) run and seal the full gate. CI (`web-editor.yml`, `ci.yml`) does not replace it.

## Delivery: the owner's decision

The demo is deployed to GitHub Pages from `main` by `web-editor-pages.yml` (last run on `48e0b04`, 2026-11-26,
succeeded; `https://miyako.github.io/4d-ql/` answered HTTP 200 on 2026-12-04). Options:

| Option | What it means | Cost |
| --- | --- | --- |
| A. Pages demo is the delivery (status quo) | Every qualifying `main` push redeploys; no versioned artifact | None; users cannot pin a version or run offline from a download |
| B. Tagged release with a built `dist/` archive | Versioned, checksummed zip of the static app plus notices, attached to a GitHub release; Pages may continue | A release workflow and a versioning/changelog convention |
| C. Both | Pages for trying it, tagged archive for self-hosting and offline use | B's cost |

Nothing here tags, publishes or merges. A tag or release needs the owner's explicit go, and each deploy of new
`main` content should follow the PR checks and, for layout-affecting changes, the native gate.

## Remaining backlog (not release blockers)

Scoped phase 10.10 candidates (deterministic merged grids, column-changing seams, wide tables, split rows,
page-targeted objects, wrapping and layering), each needing agreed shapes, independent native evidence and atomic
fallback; manual screen-reader and real-device passes; other browsers; other 4D builds; Quick Look Space-bar checks.
