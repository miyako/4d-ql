// M5b: persistence reliability. Recovery storage is a convenience copy; failures must be reported, must not
// block editing or export, and must never be reported as saved when the write did not happen.
import { test, expect } from '@playwright/test';
import { readFileSync } from 'node:fs';
import { strFromU8, unzipSync } from 'fflate';

async function blank(page) {
  await page.goto('/');
  await page.getByRole('button', { name: 'New document', exact: true }).click();
}
const documentFromDownload = path => strFromU8(unzipSync(readFileSync(path))['Document.html']);
async function download(page) {
  const pending = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Download .4wp', exact: true }).click();
  return documentFromDownload(await (await pending).path());
}
const failWrites = (page, name = 'QuotaExceededError') => page.addInitScript(failure => {
  const put = IDBObjectStore.prototype.put;
  window.__failWrites = true;
  IDBObjectStore.prototype.put = function (...args) {
    if (window.__failWrites) throw new DOMException('simulated', failure);
    return put.apply(this, args);
  };
}, name);

test('a quota failure is reported, never shown as saved, and does not block editing or export', async ({ page }) => {
  await failWrites(page);
  await blank(page);
  await page.locator('[contenteditable]').first().fill('Quota probe');
  await expect(page.getByRole('alert')).toContainText('Local recovery could not be saved');
  await expect(page.locator('#draft-state')).toContainText('Local recovery could not be saved');
  await expect(page.locator('#save-state')).toHaveText('Unsaved changes');
  expect(await download(page)).toContain('Quota probe');
});

test('recovery resumes after a transient write failure and the newest work survives a reload', async ({ page }) => {
  await failWrites(page);
  await blank(page);
  await page.locator('[contenteditable]').first().fill('During failure');
  await expect(page.locator('#draft-state')).toContainText('Local recovery could not be saved');
  await page.evaluate(() => { window.__failWrites = false; });
  await page.locator('[contenteditable]').first().fill('After recovery');
  await expect(page.locator('#draft-state')).toHaveText('Local draft saved');
  page.on('dialog', dialog => dialog.accept());
  await page.reload();
  await expect(page.locator('#recovery-notice')).toBeVisible();
  await expect(page.locator('#paper')).toContainText('After recovery');
});

test('a corrupt recovery record is reported once; current policy is that the next edit replaces it', async ({ page }) => {
  await page.goto('/');
  await page.evaluate(() => new Promise((resolve, reject) => {
    const open = indexedDB.open('4wp-editor-history', 1);
    open.onsuccess = () => {
      const tx = open.result.transaction('session', 'readwrite');
      tx.objectStore('session').put({ document: { xml: 'not an object' }, versions: 'broken', token: 'corrupt' }, 'active');
      tx.oncomplete = resolve;
      tx.onerror = () => reject(tx.error);
    };
  }));
  await page.reload();
  await expect(page.getByRole('alert')).toContainText('Local recovery could not be saved or loaded');
  await page.getByRole('button', { name: 'New document', exact: true }).click();
  await page.locator('[contenteditable]').first().fill('Fresh work');
  expect(await download(page)).toContain('Fresh work');
  await page.waitForTimeout(1500);
  const record = await page.evaluate(() => new Promise(resolve => {
    const open = indexedDB.open('4wp-editor-history', 1);
    open.onsuccess = () => {
      const get = open.result.transaction('session').objectStore('session').get('active');
      get.onsuccess = () => resolve(JSON.stringify(get.result));
    };
  }));
  // Current behaviour, pending an owner decision (docs/PERSISTENCE.md): the unreadable record is replaced.
  expect(record).toContain('Fresh work');
  expect(record).not.toContain('"token":"corrupt"');
});

test('undo and recovered redo survive a reload', async ({ page }) => {
  await blank(page);
  await page.locator('[contenteditable]').first().fill('One');
  await page.locator('[contenteditable]').first().fill('Two');
  await expect(page.locator('#draft-state')).toHaveText('Local draft saved');
  await page.getByRole('button', { name: 'Undo', exact: true }).click();
  await expect(page.locator('#draft-state')).toHaveText('Local draft saved');
  page.on('dialog', dialog => dialog.accept());
  await page.reload();
  await expect(page.locator('#recovery-notice')).toBeVisible();
  // The undo and redo stacks are part of the recovered model: the undone state and redo both survive.
  await expect(page.locator('#paper')).toContainText('One');
  await expect(page.locator('#undo')).toBeEnabled();
  await expect(page.locator('#redo')).toBeEnabled();
  await page.getByRole('button', { name: 'Redo', exact: true }).click();
  await expect(page.locator('#paper')).toContainText('Two');
});

test('an untouched imported document downloads byte-identical, also after a reload', async ({ page }) => {
  await page.goto('/');
  const path = new URL('../../../Tests/FourDFileKitTests/Fixtures/WritePro/more.4wp', import.meta.url).pathname;
  await page.locator('#file').setInputFiles(path);
  await expect(page.locator('#document-title')).not.toHaveText('');
  const pending = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Download .4wp', exact: true }).click();
  expect(Buffer.compare(readFileSync(await (await pending).path()), readFileSync(path))).toBe(0);
  await expect(page.locator('#draft-state')).toHaveText('Local draft saved');
  page.on('dialog', dialog => dialog.accept());
  await page.reload();
  await expect(page.locator('#recovery-notice')).toBeVisible();
  const again = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Download .4wp', exact: true }).click();
  expect(Buffer.compare(readFileSync(await (await again).path()), readFileSync(path))).toBe(0);
});
