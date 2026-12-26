import type { GeneratorResult } from './types.ts';

/** The compiled generator did not answer; [message] is fit to show. */
export class GeneratorStopped extends Error {}

export interface Ask {
  (request: { buildYaml: string; files: Record<string, string> }): Promise<GeneratorResult>;
  (request: { introspection: string }): Promise<{ sdl: string | null }>;
  (request: { introspectionQuery: true }): Promise<{ query: string; olderQuery: string }>;
}

// Downloading the generator must not count against the limit for one run.
const loadLimit = 60_000;

/**
 * Runs the compiled generator in a Web Worker, one request at a time. After
 * [limit] milliseconds the worker is ended and the next request starts a new one.
 */
export function createGenerator(url: string, limit: number): Ask {
  let worker: Worker | undefined;
  let lastId = 0;
  let last: Promise<unknown> = Promise.resolve();

  const post = (target: Worker, request: object, milliseconds: number, timeout: string) =>
    new Promise<any>((resolve, reject) => {
      const id = ++lastId;
      const stop = (message: string) => {
        clearTimeout(timer);
        target.terminate();
        worker = undefined;
        reject(new GeneratorStopped(message));
      };
      const timer = setTimeout(() => stop(timeout), milliseconds);
      target.onmessage = ({ data }) => {
        const answer = JSON.parse(data);
        if (answer.id !== id) return;
        clearTimeout(timer);
        resolve(answer);
      };
      target.onerror = (event) => {
        event.preventDefault();
        stop('The generator could not be loaded or ended unexpectedly. Change the text to try again, or reload the page.');
      };
      target.postMessage(JSON.stringify({ id, ...request }));
    });

  const run = async (request: object) => {
    if (!worker) {
      worker = new Worker(url);
      await post(worker, { introspectionQuery: true }, loadLimit, 'The generator did not load. Check the connection and reload the page.');
    }
    return post(
      worker!,
      request,
      limit,
      `Stopped after ${limit / 1000} seconds, because the generator did not finish. ` +
        'Use fewer operations or a smaller schema, and check for fragments that spread each other many times.',
    );
  };

  return (request: object) => {
    const answer = last.then(() => run(request));
    last = answer.catch(() => {});
    return answer;
  };
}
