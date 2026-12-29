import { existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

import type { Download } from './pickDownload';

/** Written by `fetchLatest.ts` right before `nuxt generate`; gitignored. */
export const downloadFile = fileURLToPath(new URL('./latest.json', import.meta.url));

/**
 * The download `fetchLatest.ts` found. Without it, `nuxt dev` and `nuxt typecheck` get the releases page; `bun run
 * generate` never does, because it runs only after `fetchLatest.ts` has succeeded.
 */
export function readDownload(): Download {
    if (!existsSync(downloadFile)) {
        return { url: 'https://github.com/kedrzu/elapse/releases/latest' };
    }

    return JSON.parse(readFileSync(downloadFile, 'utf8'));
}
