import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { strToU8, unzipSync, zipSync } from 'fflate';
import { WriteProDocument } from '../src/document.js';
import { messages } from '../src/i18n.js';
import { DocumentError, readArchive } from '../src/archive.js';

const fixtures = resolve('../Tests/FourDFileKitTests/Fixtures/WritePro');
const names = ['text', 'layout', 'objects', 'table', 'media', 'more'];
const fixture = name => new Uint8Array(readFileSync(resolve(fixtures, `${name}.4wp`)));
const html = body => `<html xmlns="http://www.w3.org/1999/xhtml" xmlns:d4="http://www.4D.com"><head><title>T</title></head><body>${body}</body></html>`;

function outcome(bytes) {
  try { WriteProDocument.open(bytes); return 'opened'; }
  catch (error) {
    if (!(error instanceof DocumentError)) throw new Error(`non-DocumentError: ${error?.stack || error}`);
    return error.code;
  }
}

describe('malformed archives fail only with a DocumentError', () => {
  it.each(names)('survives truncation and byte flips of %s', name => {
    const original = fixture(name);
    let seed = 12345;
    const next = () => (seed = (seed * 1103515245 + 12345) & 0x7fffffff);
    const started = Date.now();
    for (let cut = 0; cut < original.length; cut += Math.max(1, Math.floor(original.length / 60))) outcome(original.slice(0, cut));
    for (let i = 0; i < 150; i++) {
      const mutated = original.slice();
      for (let flips = 0; flips < 1 + i % 4; flips++) mutated[next() % mutated.length] ^= 1 << (next() % 8);
      outcome(mutated);
    }
    expect(Date.now() - started).toBeLessThan(20000);
  });

  it('rejects empty, tiny and non-ZIP input', () => {
    for (const bytes of [new Uint8Array(0), new Uint8Array(21), strToU8('PK\u0005\u0006'), strToU8('plain text')]) expect(outcome(bytes)).toBe('invalidArchive');
  });

  it('rejects more than 512 entries, duplicate-looking paths and encrypted or unsupported methods', () => {
    const many = { 'Document.html': strToU8(html('<p>x</p>')) };
    for (let i = 0; i < 520; i++) many[`r/${i}.bin`] = new Uint8Array([i & 255]);
    expect(outcome(zipSync(many))).toBe('invalidArchive');
    expect(outcome(zipSync({ 'Document.html': strToU8(html('<p>x</p>')), '/abs.bin': new Uint8Array(1) }))).toBe('invalidArchive');
    const bytes = zipSync({ 'Document.html': strToU8(html('<p>x</p>')) }, { level: 0 });
    const flagged = bytes.slice();
    const view = new DataView(flagged.buffer);
    const directory = [...Array(flagged.length - 4).keys()].find(i => view.getUint32(i, true) === 0x02014b50);
    view.setUint16(directory + 8, 1, true); // encrypted flag
    expect(outcome(flagged)).toBe('invalidArchive');
    const method = bytes.slice();
    new DataView(method.buffer).setUint16(directory + 10, 12, true); // bzip2
    expect(outcome(method)).toBe('invalidArchive');
  });

  it('does not expand a declared-small deflate bomb past the expanded limit', () => {
    const bomb = zipSync({ 'Document.html': strToU8(html('<p>x</p>')), 'bomb.bin': new Uint8Array(40 * 1024 * 1024) });
    expect(bomb.length).toBeLessThan(16 * 1024 * 1024);
    expect(outcome(bomb)).toBe('tooLarge');
    // Lie about the uncompressed size in both headers (little-endian at the offsets fflate writes).
    const view = new DataView(bomb.buffer, bomb.byteOffset, bomb.byteLength);
    for (let i = 0; i < bomb.length - 4; i++) {
      if (view.getUint32(i, true) === 40 * 1024 * 1024) view.setUint32(i, 1000, true);
    }
    const started = Date.now();
    expect(['invalidArchive', 'tooLarge']).toContain(outcome(bomb));
    expect(Date.now() - started).toBeLessThan(10000);
  });
});

describe('editing preserves every other archive entry byte-for-byte', () => {
  it.each(names)('%s', name => {
    const original = fixture(name);
    const model = WriteProDocument.open(original);
    const host = document.createElement('div');
    model.render(host, messages.en);
    if (model.readOnly) { expect(model.export()).toEqual(original); return; }
    const index = model.runs.findIndex(node => !model.protected(node.parentElement));
    if (index < 0) return;
    model.editRun(index, 'Edited');
    const after = unzipSync(model.export());
    const before = unzipSync(original);
    expect(Object.keys(after)).toEqual(Object.keys(before));
    for (const [entry, bytes] of Object.entries(before)) {
      if (entry === model.entry) continue;
      expect(after[entry], entry).toEqual(bytes);
    }
    expect(after[model.entry]).not.toEqual(before[model.entry]);
  });
});
