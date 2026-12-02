# 4WP Editor accessibility, localization and mobile audit (M5a)

Scope: the browser editor in `web-editor/` (issue #69, milestone M5a). This records what was actually checked
and what was not. **It is not a WCAG conformance claim**; automated checks cover only part of WCAG, and no
screen-reader session has been run for this audit.

## Tested environment

- Chromium via Playwright 1.65.0 (headless), Node 26.13.1, macOS; production build served by `vite preview`.
- axe-core through `@axe-core/playwright` 4.10.2, rule tags `wcag2a`, `wcag2aa`, `wcag21a`, `wcag21aa`, `wcag22aa`.
- Not tested: Firefox, Safari, real phones, any screen reader (VoiceOver, NVDA, JAWS, TalkBack), forced-colors
  mode, browser zoom/text-spacing overrides, switch/voice control.

## Automated coverage (`tests/browser/a11y.spec.js`)

24 axe scans: {desktop 1280x900, phone 390x844} x {light, dark} x {en, ja, fr, de, es, it}. Each scan visits the
empty editor, a text, table, object-bearing (read-only) and layout document, the paged preview, each toolbar
panel (print, history, settings, link, find, bookmarks, page setup, tabs) and the error notice. All pass.
The `system` theme is covered by a media-emulation test, not by axe.

Focused regressions: `<html lang>` follows the locale; system/light/dark theme resolution; dismissing the
error notice keeps keyboard focus; Enter/Escape open and close panels and return focus to the toggle; no
horizontal overflow at 320px in any locale with panels open.

## Issues found and fixed

1. Light theme: muted text (`#62738a`) and accent text (`#2775c3`) had contrast 4.3-4.4:1 on the page and panel
   backgrounds. Now `#586a82` (>= 4.9:1) and `#1f6bb8` (>= 4.9:1).
2. Dark theme: page/section break labels inside the always-white paper used the dark-theme muted colour
   (2.1:1). The paper and browser pages now use the light palette.
3. Dismissing an error notice removed the focused button and dropped focus to `<body>`. Focus now moves to the
   first editable run, or to Open when the document is read-only.

## Known limits and judgement calls

- Editable text runs are individual focusable `role=textbox` spans, so axe reports 24px target-size failures
  for short runs. They are inline targets within text, which WCAG 2.5.8 exempts; the audit filters exactly this
  case. It does mean long documents have many tab stops; changing that is a larger editing-model decision.
- Native `confirm()` is used for destructive confirmations (discard, delete object/header). Browsers announce
  these, but their text follows the page locale only.
- Content of the document itself (fonts, colours, images without alt text) is the author's and is preserved
  as-is; the editor does not rewrite it for accessibility.
- Manual screen-reader and keyboard-only passes on real browsers remain to be done before any conformance
  statement is made.
