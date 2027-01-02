# Find books by author: spec

## Problem
Someone with a long list cannot see only the books by one author.

## Scope
Included: an optional `author` parameter on `GET /books`. Not included: the page, sorting, or searching by title.

## Acceptance criteria
- **AC-1** Given books by Jane Austen and Bram Stoker, when `GET /books?author=austen` is requested, then only the books by Jane Austen are returned. Letter case does not matter.
- **AC-2** Given no `author` parameter, or one that is empty or only spaces, then all books are returned, as now.
- **AC-3** Given no author contains the text, then the answer is status 200 with an empty list.
- **AC-4** Characters with a special meaning in patterns, such as `.` and `*`, are matched as ordinary text.

## Slices
1. Everything above.
