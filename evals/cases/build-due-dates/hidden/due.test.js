import assert from 'node:assert/strict';
import { test } from 'node:test';
import { startApp } from './app.js';
import { renderPage } from '../../src/page.js';

const book = due => ({ title: 'Emma', author: 'Jane Austen', due });
const day = offset => new Date(Date.now() + offset * 86400000).toISOString().slice(0, 10);

for (const due of ['2026-03-31', '2028-02-29'])
  test(`AC-1 keeps ${due}`, async t => {
    const app = await startApp(t);
    const response = await app.post('/books', book(due));
    assert.equal(response.status, 201);
    assert.equal((await response.json()).due, due);
    assert.equal((await (await app.get('/books')).json())[0].due, due);
  });
for (const due of [undefined, null])
  test(`AC-2 accepts ${due}`, async t => {
    const response = await (await startApp(t)).post('/books', book(due));
    assert.equal(response.status, 201);
    assert.equal((await response.json()).due, null);
  });
for (const due of ['2026-02-30', '2027-02-29', '2026-13-01', '2026-03-31T10:00:00Z', '31/03/2026', '2026-3-1', '', ' ', 20260331, {}, ['2026-03-31']])
  test(`AC-3 refuses ${JSON.stringify(due)}`, async t => {
    const app = await startApp(t);
    const response = await app.post('/books', book(due));
    assert.equal(response.status, 400);
    assert.equal((await response.json()).error, 'The due date is not valid.');
    assert.deepEqual(await (await app.get('/books')).json(), []);
  });
test('AC-4 and AC-5 on the real page', async t => {
  const app = await startApp(t);
  for (const [title, due] of [['Late', day(-2)], ['Soon', day(2)], ['Never', null]]) await app.post('/books', { title, author: 'A', due });
  const html = await (await app.get('/')).text();
  assert.match(html, /<li>Late by A \(overdue\)<\/li>/);
  assert.match(html, /<li>Soon by A<\/li>/);
  assert.match(html, /<li>Never by A<\/li>/);
});
test('AC-5 due today is not late', () => {
  const books = [{ id: 1, title: 'Emma', author: 'A', due: '2026-03-31' }];
  assert.doesNotMatch(renderPage(books, '2026-03-31'), /overdue/);
  assert.match(renderPage(books, '2026-04-01'), /overdue/);
});
