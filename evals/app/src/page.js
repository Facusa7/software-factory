const entities = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };

export function escapeHtml(text) {
  return String(text).replace(/[&<>"']/g, character => entities[character]);
}

export function renderPage(books) {
  const list = books.length
    ? `<ul>${books.map(book => `<li>${escapeHtml(book.title)} by ${escapeHtml(book.author)}</li>`).join('')}</ul>`
    : '<p>No books yet.</p>';
  return `<!doctype html><title>Reading list</title><h1>Books</h1>${list}`;
}
