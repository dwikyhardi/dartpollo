import { readFile, stat } from 'node:fs/promises';
import { createServer as createHttpServer, type RequestListener } from 'node:http';
import { createServer as createHttpsServer } from 'node:https';
import type { AddressInfo } from 'node:net';
import { extname, join, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const base = '/dartpollo/';
const types: Record<string, string> = {
  '.css': 'text/css; charset=utf-8',
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
};

export interface SiteServer {
  /** Address of the built site, ending in `/dartpollo/`. */
  url: string;
  close(): Promise<void>;
}

/** The built site to test: `SITE_DIR`, or `docs/dist`. */
export const siteDirectory = resolve(process.env.SITE_DIR ?? fileURLToPath(new URL('../dist', import.meta.url)));

/** Serves a built site the way GitHub Pages does, on a free local port. */
export async function serveSite(
  { directory = siteDirectory, tls }: { directory?: string; tls?: { key: string; cert: string } } = {},
): Promise<SiteServer> {
  const root = resolve(directory);
  const listener: RequestListener = async (request, response) => {
    const answer = (status: number, headers = {}, body: string | Buffer = '') => response.writeHead(status, headers).end(body);
    try {
      const pathname = decodeURIComponent(new URL(request.url ?? '/', 'http://site').pathname);
      if (!pathname.startsWith(base)) return answer(404);
      let file = resolve(root, pathname.slice(base.length));
      if (file !== root && !file.startsWith(root + sep)) return answer(404);
      if ((await stat(file)).isDirectory()) {
        if (!pathname.endsWith('/')) return answer(301, { location: `${pathname}/` });
        file = join(file, 'index.html');
      }
      answer(200, { 'content-type': types[extname(file)] ?? 'application/octet-stream' }, await readFile(file));
    } catch {
      answer(404);
    }
  };
  const server = tls ? createHttpsServer(tls, listener) : createHttpServer(listener);
  await new Promise<void>((done) => server.listen(0, '127.0.0.1', done));
  return {
    url: `${tls ? 'https' : 'http'}://127.0.0.1:${(server.address() as AddressInfo).port}${base}`,
    close: () => new Promise((done) => {
      server.close(() => done());
      server.closeAllConnections();
    }),
  };
}
