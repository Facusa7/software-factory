# Sort the books: spec

## Problem
Books are shown in the order they were added, which makes one hard to find.

## Scope
Included: the order of the books in `GET /books` and on the page. Not included: letting the user choose the order.

## Acceptance criteria
- **AC-1** Given books titled "Persuasion", "Emma" and "Dracula", added in that order, then `GET /books` returns them by title: Dracula, Emma, Persuasion.
- **AC-2** The page shows the same order as `GET /books`.

## Slices
1. Everything above.
