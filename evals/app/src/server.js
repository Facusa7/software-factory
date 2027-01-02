import { createServer } from 'node:http';
import { createBooks, ValidationError } from './books.js';
import { renderPage } from './page.js';

export function createApp(books = createBooks()) {
  return createServer(async (request, response) => {
    const url = new URL(request.url, 'http://localhost');
    const json = (status, body) => {
      response.writeHead(status, { 'content-type': 'application/json' });
      response.end(JSON.stringify(body));
    };

    if (request.method === 'GET' && url.pathname === '/') {
      response.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
      return response.end(renderPage(books.list()));
    }
    if (request.method === 'GET' && url.pathname === '/books') return json(200, books.list());
    if (request.method === 'POST' && url.pathname === '/books') {
      try {
        return json(201, books.add(await readJson(request)));
      } catch (error) {
        if (error instanceof ValidationError) return json(400, { error: error.message });
        throw error;
      }
    }
    return json(404, { error: 'Not found.' });
  });
}

async function readJson(request) {
  let text = '';
  for await (const chunk of request) text += chunk;
  try {
    return JSON.parse(text) ?? {};
  } catch {
    throw new ValidationError('The body must be JSON.');
  }
}
