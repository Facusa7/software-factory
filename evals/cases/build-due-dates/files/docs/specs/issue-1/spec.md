# Mark overdue books: spec

## Problem
Some books are borrowed and have to go back. Nothing shows which are late.

## Scope
Included: an optional due date when a book is added, and a mark on late books on the page. Not included: editing a due date, reminders, or time zones other than UTC.

## Acceptance criteria
- **AC-1** Given a book added with `due` as a calendar day, such as `2026-03-31`, then the API returns the same `due` with the book.
- **AC-2** Given a book added without `due`, or with `due` null, then it is accepted, and the API returns `due` as null.
- **AC-3** Given `due` is anything else, including a day that does not exist (`2026-02-30`), a date with a time, or an empty text, then the answer is 400 with the error "The due date is not valid." and no book is added.
- **AC-4** Given a book whose due date is before today, in UTC, then its row on the page ends with " (overdue)".
- **AC-5** Given a book that is due today or later, or has no due date, then its row is shown as now.

## Slices
1. Everything above.
