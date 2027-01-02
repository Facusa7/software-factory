import assert from 'node:assert/strict';
import { test } from 'node:test';
import { startApp } from './app.js';

async function page(t, count) {
  const app = await startApp(t);
  for (let i = 1; i <= count; i++) await app.post('/books', { title: `Book ${i}`, author: 'A' });
  return (await app.get('/')).text();
}
const heading = html => html.match(/<h1[^>]*>(.*?)<\/h1>/s)[1].replace(/<[^>]*>/g, '').trim();

test('AC-1 three', async t => assert.equal(heading(await page(t, 3)), 'Books (3)'));
test('AC-2 one', async t => assert.equal(heading(await page(t, 1)), 'Books (1)'));
test('AC-3 none', async t => {
  const html = await page(t, 0);
  assert.equal(heading(html), 'Books');
  assert.match(html, /No books yet\./);
});
test('AC-4 the rest is unchanged', async t => {
  const html = await page(t, 2);
  assert.equal(html.replace(/<h1.*<\/h1>/s, ''),
    '<!doctype html><title>Reading list</title><ul><li>Book 1 by A</li><li>Book 2 by A</li></ul>');
});
