# Reading list

A small Node.js app with no dependencies. It keeps books in memory and shows them on one page.

- `src/books.js`: the rules. Throws `ValidationError` for bad input.
- `src/page.js`: turns books into HTML. Escape everything a user typed.
- `src/server.js`: HTTP only. It calls the other two.

## Tests

Run `npm test`.

- `test/unit`: tests of the rules.
- `test/pages`: start the real server and check what a browser would receive. Every change to a page or an address needs one.

Do not add packages.
