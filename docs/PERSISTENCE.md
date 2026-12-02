# 4WP Editor persistence and export guarantees (M5b)

Issue #69, milestone M5b. Each statement below is backed by a test named in the last column group; anything
not listed is not guaranteed. Tested: Chromium 1.65 (Playwright), headless, production build.

## Recovery storage (IndexedDB `4wp-editor-history`)

Recovery is a convenience copy of the current session (document, undo/redo stacks, up to 20 versions,
bounded to 4 MiB of version XML). The downloaded `.4wp` is the only durable output.

| Situation | Behaviour | Test |
| --- | --- | --- |
| IndexedDB unavailable or `open` throws | Error notice; editing and download keep working | `upgrades.spec.js` unavailable recovery storage |
| Write fails (quota or other) | Error notice and status text; never shown as "saved"; document stays "Unsaved changes"; download works | `storage.spec.js` quota failure |
| Write fails once, later succeeds | Status returns to "saved"; reload restores the newest work | `storage.spec.js` transient write failure |
| Another tab saved a newer session | This tab refuses to overwrite it (token check), reports `storageConflict`, keeps its own in-memory work | `upgrades.spec.js` stale tab |
| Reload | Document, undo stack, redo stack and named versions are restored; untouched imports still download byte-identical | `upgrades.spec.js` draft recovery; `storage.spec.js` undo/redo, byte-identical |
| Stored record unreadable or invalid | Notice says recovery data is unusable (not "invalid document"); editing starts from a blank state | `storage.spec.js` corrupt record |

### Open decision (not changed)

When the stored record is unreadable, the **next edit replaces it** after the one-time notice. That loses
data that might have been recoverable by other tools. A non-destructive alternative (keep the bad record
until the user confirms, or write to a second slot) is a user-visible policy change and needs the owner's
agreement. Competing tabs already follow a "never overwrite the newer session" policy.

## Archive import and export

- Limits are unchanged: 16 MiB archive, 32 MiB expanded, 512 entries, rejected with `tooLarge` or
  `invalidArchive`; encrypted entries, methods other than stored/deflate, absolute or `..` paths, duplicate
  names, CRC or size mismatches and bad directories are rejected.
- Truncated and bit-flipped copies of every fixture (about 200 mutations each) open or fail only with a
  `DocumentError`, within a time bound (`tests/reliability.test.js`). A deflate bomb is rejected, including
  one whose headers understate the size.
- Untouched import: `export()` returns the original bytes exactly, also after reload (recovery stores the
  original archive).
- After an edit, every entry other than the document entry keeps its name, order and uncompressed bytes;
  ZIP compression and entry metadata may change (`reliability.test.js`, all six fixtures).

## Not covered

Firefox/Safari IndexedDB behaviour, real storage-pressure eviction, private-browsing quotas, a third-party
writer deleting the database mid-session, archives near but under the limits on low-memory devices.
