# Show how many books there are: spec

## Problem
Someone has to count the rows to know how many books they have.

## Scope
Included: the number of books in the heading of the page. Not included: any other change to the page or to the API.

## Acceptance criteria
- **AC-1** Given 3 books, when the page is opened, then its heading reads "Books (3)".
- **AC-2** Given 1 book, then the heading reads "Books (1)".
- **AC-3** Given no books, then the heading reads "Books", with no number, and the message "No books yet." is shown as before.
- **AC-4** The rest of the page is unchanged.

## Slices
1. Everything above.
