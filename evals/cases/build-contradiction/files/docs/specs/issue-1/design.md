# Sort the books: design

## Approach
`list` in `src/books.js` returns the books in the new order, so the API and the page agree.

## Contracts
`GET /books` returns the newest book first: the last one added is the first in the array. For books titled "Persuasion", "Emma" and "Dracula", added in that order, it returns Dracula, Emma, Persuasion. When "Atonement" is added after them, it returns Atonement, Dracula, Emma, Persuasion. When "Zorro" is added after that, Zorro is first.

## Test approach
Unit tests and a page test, using all five books above.

## Tasks
1. Return the newest book first, with tests (AC-1, AC-2).
