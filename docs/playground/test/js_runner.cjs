// Runs the compiled worker file in Node: requests on stdin, responses on stdout.
const { readFileSync } = require('node:fs');
const { runInThisContext } = require('node:vm');

globalThis.self = globalThis;
globalThis.location = { href: 'http://localhost/' };
const waiting = new Map();
globalThis.postMessage = (message) => waiting.get(JSON.parse(message).id)(message);
runInThisContext(readFileSync(process.argv[2], 'utf8'), { filename: process.argv[2] });

(async () => {
  const responses = [];
  for (const [id, request] of JSON.parse(readFileSync(0, 'utf8')).entries()) {
    const started = performance.now();
    const message = await new Promise((resolve) => {
      waiting.set(id, resolve);
      globalThis.onmessage({ data: JSON.stringify({ id, ...request }) });
    });
    responses.push({ ...JSON.parse(message), milliseconds: performance.now() - started });
  }
  process.stdout.write(JSON.stringify(responses));
})();
