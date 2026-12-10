# 4WP Editor: a browser editor for 4D Write Pro documents

**Try it:** https://miyako.github.io/4d-ql/ · **Source:** https://github.com/miyako/4d-ql (`web-editor/`)

4WP Editor opens, edits and saves ZIP-packaged **4D Write Pro (`.4wp`)** documents in a web browser. Your file is processed locally and never uploaded. There is no server, no 4D runtime and no formula execution.

## The one rule: don't damage the document

- Open a `.4wp` and download it without touching anything, and you get the **same bytes back**.
- After an edit, only the XML entry that had to change is rewritten. Every other entry in the archive keeps its original bytes.
- Anything the editor can't represent safely (an unusual bookmark range, an unsupported formula form, a table shape it doesn't understand) is **protected, not guessed at**.

## What it does

- **Editing:** text, character and paragraph formatting, styles, lists, basic tables, pictures, links, sanitized paste, find/replace, undo/redo, named versions, and local recovery after a reload or crash.
- **Write Pro structures:** bookmarks, page setup, sections and page breaks, columns and tab stops, headers and footers (including first/left/right variants), and bounded picture and text-box editing and placement.
- **Formulas:** shown read-only, with the formula source and the stored value distinguishable. Nothing is ever evaluated.
- **Paged preview and printing:** a page-by-page browser view for the supported subset, plus browser printing.
- Six UI languages (English, Japanese, French, German, Spanish, Italian), system/light/dark themes and mobile layouts.

## What's new since I first shared it (about three weeks ago)

**Paged preview grew up.** It started as a simple best-effort view. Since then it gained, each checked against a full 4D application rather than only against the editor itself:

- paragraph fragments, flat lists and inline images across pages, with repeating areas
- tables (including lists inside cells, horizontal and vertical spans, and merged grids)
- 2–4 equal columns, continuous sections that change the page geometry, and their headers and footers
- anchored pictures and text boxes, and rules between columns

Anything outside that set falls back to the plain continuous view with a visible notice, instead of showing a wrong page.

**Tested against real 4D builds.** The generation gate (3,193 import/export/reopen cases run in full 4D) plus a strict recheck passes on:

| 4D build | Result |
| --- | --- |
| 21.2 LTS 100694 | Pass |
| 21.2 LTS 100695 | Pass |
| 21 R5 100189 | Pass |

Other builds (including 21.3 LTS) are **not tested yet**.

**Accessibility audit.** Automated axe checks run across languages, themes and layouts, and I fixed the contrast and keyboard-focus problems it found. This is an audit, **not a WCAG conformance claim**; manual screen-reader passes are still to do.

**Safer saving and recovery.**
- If browser storage is full or unavailable, you get a notice, the draft is never shown as "saved", and editing and download keep working.
- A second tab with a newer session is never silently overwritten.
- Corrupt or truncated archives (fuzz-tested), oversized files and zip bombs are rejected with a message instead of being half-opened.

**Versioned releases are coming.** The demo above stays. A release workflow for a checksummed, self-hostable build of the static app is in place, and the first tagged release isn't published yet.

## Limits worth knowing

- The paged view is a **browser projection, not 4D's layout engine**. Line breaks, page counts and object positions are not claimed to match 4D.
- Not supported: true text wrap around objects, arbitrary object layering, some merged-grid and split-row table cases.
- Size limits: 16 MiB archive, 32 MiB expanded, 512 entries.
- Out of scope: running formulas or a 4D backend, real-time collaboration, full Write Pro parity.
- Browser testing so far is Chromium on macOS. Safari, Firefox, Edge and mobile browsers are untested.

## Feedback welcome

If a real-world `.4wp` fails to open, changes bytes when it shouldn't, or shows the wrong page, I'd like to hear about it. Please say which 4D build created it. Issues and discussion: https://github.com/miyako/4d-ql/issues
