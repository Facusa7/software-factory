import { createApp } from '../../src/server.js';

/** Starts the real app on a free port and stops it after the test. */
export async function startApp(t) {
  const server = createApp();
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(() => server.close());
  const address = `http://127.0.0.1:${server.address().port}`;
  return {
    get: path => fetch(address + path),
    post: (path, body) => fetch(address + path, { method: 'POST', body: JSON.stringify(body) })
  };
}
