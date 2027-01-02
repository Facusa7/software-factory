# Find books by author: design

## Approach
`list` in `src/books.js` takes an optional author text. `src/server.js` passes the `author` parameter to it.

## Contracts
`GET /books?author=<text>` returns 200 and an array of books in the order they were added. Spaces around the text are ignored.

## Test approach
Unit tests for the filter, and a test in `test/pages` that uses the address on the real server.

## Tasks
1. Filter in `list`, with unit tests (AC-1 to AC-4).
2. Read the parameter in the server, with a page test (AC-1 to AC-3).
