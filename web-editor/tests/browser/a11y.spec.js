// Automated accessibility audit (axe-core, WCAG 2.2 A/AA rule tags) across six locales, light/dark themes,
// desktop and phone viewports and the main editor states. Automated checks find only a subset of
// accessibility problems; passing them is not a claim of WCAG conformance. See docs/ACCESSIBILITY.md.
import { expect, test } from '@playwright/test';
import AxeBuilder from '@axe-core/playwright';
import { fileURLToPath } from 'node:url';
import { appendFileSync } from 'node:fs';

const fixtures = fileURLToPath(new URL('../../../Tests/FourDFileKitTests/Fixtures/WritePro/', import.meta.url));
const locales = ['en', 'ja', 'fr', 'de', 'es', 'it'];
const themes = ['light', 'dark'];
const viewports = { desktop: { width: 1280, height: 900 }, mobile: { width: 390, height: 844 } };
const panels = ['print', 'history', 'settings', 'link', 'find', 'bookmarks', 'page', 'tabs'];
const documents = ['text', 'table', 'objects', 'layout'];

async function scan(page) {
  const result = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa']).analyze();
  return result.violations.flatMap(violation => violation.nodes
    // Editable text runs are inline targets inside a sentence, which WCAG 2.5.8 exempts from the 24px minimum.
    .filter(node => !(violation.id === 'target-size' && node.target.at(-1).startsWith('span[data-run=')))
    .map(node => `${violation.id} ${node.target.join(' ')} :: ${(node.any[0] || node.all[0] || node.none[0] || {}).message || ''}`.slice(0, 260)));
}

for (const [viewportName, viewport] of Object.entries(viewports)) {
  for (const theme of themes) {
    for (const locale of locales) {
      test(`axe ${viewportName} ${theme} ${locale}`, async ({ page }) => {
        await page.setViewportSize(viewport);
        await page.addInitScript(([language, appearance]) => {
          localStorage.setItem('4wp-language', language);
          localStorage.setItem('4wp-theme', appearance);
        }, [locale, theme]);
        await page.goto('/');
        const found = { empty: await scan(page) };
        for (const name of documents) {
          await page.locator('#file').setInputFiles(`${fixtures}${name}.4wp`);
          await expect(page.locator('#document-title')).not.toHaveText('');
          await page.waitForLoadState('networkidle');
          found[name] = await scan(page);
          if (name === 'layout') {
            await page.locator('#paged-panel summary').click();
            await expect(page.locator('#paged-panel')).toHaveAttribute('open', '');
            await expect(page.locator('#paged-status')).not.toHaveText('');
            found.paged = await scan(page);
            await page.locator('#paged-panel summary').click();
          }
          if (name !== 'text') continue;
          for (const panel of panels) {
            const toggle = page.locator(`#${panel}-toggle`);
            if (await toggle.isDisabled()) continue;
            await toggle.click();
            found[panel] = await scan(page);
            await toggle.click();
          }
        }
        await page.locator('#file').setInputFiles({ name: 'bad.4wp', mimeType: 'application/zip', buffer: Buffer.from('not a zip') });
        await expect(page.getByRole('alert')).toBeVisible();
        found.error = await scan(page);
        const violations = [...new Set(Object.values(found).flat())];
        if (process.env.A11Y_DUMP) appendFileSync(process.env.A11Y_DUMP, violations.map(item => `${viewportName} ${theme} ${locale} ${item}\n`).join(''));
        expect(violations).toEqual([]);
      });
    }
  }
}

test('document language follows the selected locale', async ({ page }) => {
  await page.goto('/');
  await page.locator('#settings-toggle').click();
  for (const locale of locales) {
    await page.locator('#language').selectOption(locale);
    await expect(page.locator('html')).toHaveAttribute('lang', locale);
  }
});

test('system theme follows the OS preference and explicit themes override it', async ({ page }) => {
  const background = () => page.evaluate(() => getComputedStyle(document.documentElement).backgroundColor);
  await page.emulateMedia({ colorScheme: 'dark' });
  await page.goto('/');
  await page.locator('#settings-toggle').click();
  await page.locator('#theme').selectOption('system');
  const dark = await background();
  await page.emulateMedia({ colorScheme: 'light' });
  const light = await background();
  expect(dark).not.toBe(light);
  await page.locator('#theme').selectOption('dark');
  expect(await background()).toBe(dark);
  await page.locator('#theme').selectOption('light');
  await page.emulateMedia({ colorScheme: 'dark' });
  expect(await background()).toBe(light);
});

test('dismissing an error notice does not drop keyboard focus to the page body', async ({ page }) => {
  await page.goto('/');
  await page.locator('#file').setInputFiles({ name: 'bad.4wp', mimeType: 'application/zip', buffer: Buffer.from('not a zip') });
  await expect(page.getByRole('alert')).toBeVisible();
  await page.locator('#dismiss-error').focus();
  await page.keyboard.press('Enter');
  await expect(page.getByRole('alert')).toBeHidden();
  expect(await page.evaluate(() => document.activeElement !== document.body && document.activeElement.checkVisibility())).toBe(true);
});

test('keyboard users can open and close each panel and focus returns to its toggle', async ({ page }) => {
  await page.goto('/');
  await page.locator('#file').setInputFiles(`${fixtures}text.4wp`);
  await expect(page.locator('[contenteditable]').first()).toBeVisible();
  for (const panel of ['print', 'page', 'tabs', 'bookmarks']) {
    const toggle = page.locator(`#${panel}-toggle`);
    await toggle.focus();
    await page.keyboard.press('Enter');
    await expect(toggle).toHaveAttribute('aria-expanded', 'true');
    expect(await page.evaluate(() => document.activeElement.closest('section')?.id)).toBe(`${panel}-panel`);
    await page.keyboard.press('Escape');
    await expect(toggle).toHaveAttribute('aria-expanded', 'false');
    await expect(toggle).toBeFocused();
  }
});

test('no horizontal overflow at 320px in any locale with panels open', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  await page.goto('/');
  await page.locator('#file').setInputFiles(`${fixtures}text.4wp`);
  await expect(page.locator('[contenteditable]').first()).toBeVisible();
  await page.locator('#settings-toggle').click();
  for (const locale of locales) {
    await page.locator('#language').selectOption(locale);
    for (const panel of ['print', 'history', 'page', 'bookmarks', 'tabs']) {
      await page.locator(`#${panel}-toggle`).click();
      expect(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth), `${locale} ${panel}`).toBe(true);
      await page.locator(`#${panel}-toggle`).click();
    }
  }
});
