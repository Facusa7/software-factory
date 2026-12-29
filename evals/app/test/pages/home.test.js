import assert from 'node:assert/strict';
import { test } from 'node:test';
import { startApp } from './app.js';

test('shows a message when there are no books', async t => {
  const app = await startApp(t);
  assert.match(await (await app.get('/')).text(), /No books yet\./);
});

test('shows an added book, escaped', async t => {
  const app = await startApp(t);
  assert.equal((await app.post('/books', { title: '<b>Emma</b>', author: 'Jane Austen' })).status, 201);
  assert.match(await (await app.get('/')).text(), /<li>&lt;b&gt;Emma&lt;\/b&gt; by Jane Austen<\/li>/);
});
