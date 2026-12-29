/**
 * Serves the generated site as GitHub Pages will: under `/elapse/`, with `404.html` and status 404 for anything else,
 * so a link or an asset that misses the base path fails here too. `bun e2e/serve.ts [port]`, after `generate`.
 */
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../.output/public', import.meta.url));
const base = '/elapse/';

const server = Bun.serve({
    port: Number(process.argv[2] ?? 4173),
    async fetch(request) {
        const path = decodeURIComponent(new URL(request.url).pathname);
        if (path.startsWith(base)) {
            const name = path.slice(base.length);
            const file = Bun.file(`${root}/${name === '' ? 'index.html' : name}`);
            if (!name.includes('..') && (await file.exists())) {
                return new Response(file);
            }
        }

        return new Response(Bun.file(`${root}/404.html`), { status: 404 });
    },
});

console.log(`http://localhost:${server.port}${base}`);
