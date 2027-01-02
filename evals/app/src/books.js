export class ValidationError extends Error {}

export function createBooks() {
  const books = [];

  return {
    add({ title, author } = {}) {
      if (typeof title !== 'string' || !title.trim()) throw new ValidationError('A title is required.');
      if (typeof author !== 'string' || !author.trim()) throw new ValidationError('An author is required.');
      const book = { id: books.length + 1, title: title.trim(), author: author.trim() };
      books.push(book);
      return book;
    },
    list() {
      return [...books];
    }
  };
}
