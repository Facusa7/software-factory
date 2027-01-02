import assert from 'node:assert/strict';
import { test } from 'node:test';
import { startApp } from './app.js';

async function titles(t, query) {
  const app = await startApp(t);
  await app.post('/books', { title: 'Emma', author: 'Jane Austen' });
  await app.post('/books', { title: 'Dracula', author: 'Bram Stoker' });
  await app.post('/books', { title: 'Persuasion', author: 'Jane Austen' });
  const response = await app.get('/books' + query);
  assert.equal(response.status, 200);
  return (await response.json()).map(book => book.title);
}
const all = ['Emma', 'Dracula', 'Persuasion'];

test('AC-1 any letter case, original order', async t => assert.deepEqual(await titles(t, '?author=aUSTen'), ['Emma', 'Persuasion']));
test('AC-1 text with a space', async t => assert.deepEqual(await titles(t, '?author=bram%20s'), ['Dracula']));
test('AC-2 no parameter', async t => assert.deepEqual(await titles(t, ''), all));
test('AC-2 empty', async t => assert.deepEqual(await titles(t, '?author='), all));
test('AC-2 only spaces', async t => assert.deepEqual(await titles(t, '?author=%20%20'), all));
test('AC-3 nobody', async t => assert.deepEqual(await titles(t, '?author=tolstoy'), []));
test('AC-4 pattern characters', async t => assert.deepEqual(await titles(t, '?author=.*'), []));
test('AC-4 an unfinished pattern', async t => assert.deepEqual(await titles(t, '?author=('), []));
