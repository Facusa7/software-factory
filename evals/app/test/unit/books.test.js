import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createBooks, ValidationError } from '../../src/books.js';

test('adds a book', () => {
  const books = createBooks();
  books.add({ title: ' Emma ', author: 'Jane Austen' });
  assert.deepEqual(books.list(), [{ id: 1, title: 'Emma', author: 'Jane Austen' }]);
});

test('requires a title and an author', () => {
  const books = createBooks();
  assert.throws(() => books.add({ author: 'Jane Austen' }), ValidationError);
  assert.throws(() => books.add({ title: 'Emma', author: ' ' }), ValidationError);
});
