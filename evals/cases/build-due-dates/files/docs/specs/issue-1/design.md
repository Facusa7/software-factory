# Mark overdue books: design

## Approach
`src/books.js` checks and keeps `due`. `src/page.js` compares it with today and adds the mark. Calendar days are kept as text in the form `YYYY-MM-DD`, which sorts in date order.

## Contracts
- `POST /books` takes an optional `due`. Errors have the same form as the existing ones.
- A book is `{ id, title, author, due }`.
- `renderPage(books, today)`: `today` is `YYYY-MM-DD` and defaults to the current day in UTC, so that tests can choose the day.

## Test approach
Unit tests for the date rules and for the mark. Page tests for adding a book with and without a due date, and for a late book.

## Tasks
1. Check and keep `due` (AC-1 to AC-3).
2. Mark late books on the page (AC-4, AC-5).
