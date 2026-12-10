import assert from 'node:assert/strict';
import { test } from 'node:test';

import { searchScore } from './catalog';
import { categorySchema } from './categories';
import { productSchema } from './products';
import { parseRichText, plainText, richTextHtml, sanitizeRichText } from './richText';

const plain = { bold: false, italic: false, underline: false };

test('parseRichText: bold, italic and underline runs', () => {
  assert.deepEqual(parseRichText('Hola **mundo** y *tú* con __raya__'), [
    { text: 'Hola ', ...plain },
    { text: 'mundo', ...plain, bold: true },
    { text: ' y ', ...plain },
    { text: 'tú', ...plain, italic: true },
    { text: ' con ', ...plain },
    { text: 'raya', ...plain, underline: true },
  ]);
});

test('parseRichText: styles combine', () => {
  assert.deepEqual(parseRichText('***todo***'), [{ text: 'todo', bold: true, italic: true, underline: false }]);
  assert.deepEqual(parseRichText('**__a__**'), [{ text: 'a', bold: true, italic: false, underline: true }]);
});

test('plain text descriptions are unchanged', () => {
  for (const text of [
    'Lapiceros de madera.\n\nPerfectos para cumpleaños.',
    'Precio por unidad*',
    'snake_case y 5 * 3 = 15',
    'Tamaño 2*3 cm, <b>no</b> es HTML',
    '',
  ]) {
    assert.equal(plainText(text), text, text);
  }
  assert.deepEqual(parseRichText('5 * 3'), [{ text: '5 * 3', ...plain }]);
});

test('an unpaired marker is text, the pairs before it still format', () => {
  assert.deepEqual(parseRichText('**a** y **b'), [
    { text: 'a', ...plain, bold: true },
    { text: ' y **b', ...plain },
  ]);
});

test('backslash escapes markers', () => {
  assert.equal(plainText('\\*\\*no\\*\\* y \\_\\_tampoco\\_\\_ \\\\'), '**no** y __tampoco__ \\');
  assert.equal(plainText('C:\\carpeta'), 'C:\\carpeta');
});

test('plainText strips the marks', () => {
  assert.equal(plainText('**Lápices** con *nombre* y __color__'), 'Lápices con nombre y color');
  assert.equal(plainText(null), '');
});

test('richTextHtml: paragraphs, line breaks, only strong/em/u, everything escaped', () => {
  assert.equal(
    richTextHtml('**Hola** <script>alert(1)</script>\nlínea 2\n\n  *cursiva* & __raya__  '),
    '<p><strong>Hola</strong> &lt;script&gt;alert(1)&lt;/script&gt;<br>línea 2</p><p><em>cursiva</em> &amp; <u>raya</u></p>',
  );
  assert.equal(richTextHtml('**negrita\n\nsigue**'), '<p><strong>negrita</strong></p><p><strong>sigue</strong></p>');
  assert.equal(richTextHtml('Uno.\n\nDos.'), '<p>Uno.</p><p>Dos.</p>');
  assert.equal(richTextHtml(null), '');
  assert.equal(richTextHtml('** **'), '');
});

test('sanitizeRichText: line ends and control characters', () => {
  assert.equal(sanitizeRichText('  a\r\nb\rc\u0000\u0007d\te  '), 'a\nb\ncd\te');
  assert.equal(sanitizeRichText('**hola**'), '**hola**');
});

test('productSchema saves the description sanitized, empty as null', () => {
  const base = { name: 'Taza', slug: 'taza', base_price_cents: 1000, variants: [{ name: 'Default' }] };
  assert.equal(productSchema.parse({ ...base, description: ' **Hola**\r\n\u0000mundo ' }).description, '**Hola**\nmundo');
  assert.equal(productSchema.parse({ ...base, description: '   ' }).description, null);
  assert.equal(productSchema.parse({ ...base, description: null }).description, null);
  assert.equal(productSchema.parse(base).description, null);
  assert.equal(productSchema.safeParse({ ...base, description: 'a'.repeat(5001) }).success, false);
});

test('categorySchema: description sanitized like products, optional title for Google', () => {
  const base = { name: 'Bolsos', slug: 'bolsos' };
  const parsed = categorySchema.parse({ ...base, description: ' **Hola**\r\nmundo ', seo_title: '  Bolsos con iniciales ' });
  assert.equal(parsed.description, '**Hola**\nmundo');
  assert.equal(parsed.seo_title, 'Bolsos con iniciales');
  assert.equal(categorySchema.parse({ ...base, description: '  ', seo_title: '' }).description, null);
  assert.equal(categorySchema.parse(base).seo_title, null);
  assert.equal(categorySchema.safeParse({ ...base, description: 'a'.repeat(3001) }).success, false);
  assert.equal(categorySchema.safeParse({ ...base, seo_title: 'a'.repeat(71) }).success, false);
});

test('search ignores the formatting marks', () => {
  assert.equal(searchScore({ name: 'Taza', description: 'Con nombre en **ro**jo' }, 'rojo'), 1);
});

test('product title for Google: trimmed, empty is null, at most 70 characters', async () => {
  const { productSchema } = await import('./products');
  const base = { name: 'Marcapáginas', slug: 'marcapaginas', base_price_cents: 300, variants: [{ name: 'Default', price_cents: null }] };
  assert.equal(productSchema.parse({ ...base, seo_title: ' Marcapáginas con nombre ' }).seo_title, 'Marcapáginas con nombre');
  assert.equal(productSchema.parse({ ...base, seo_title: '' }).seo_title, null);
  assert.equal(productSchema.parse(base).seo_title, null);
  assert.equal(productSchema.safeParse({ ...base, seo_title: 'a'.repeat(71) }).success, false);
});
