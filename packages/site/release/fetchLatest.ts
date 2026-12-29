/**
 * Looks up the latest release and leaves its download link for `nuxt.config.ts`. Run by `bun run generate`, which it
 * stops on any failure, so a page is never generated with a stale or missing link.
 */
import { rmSync, writeFileSync } from 'node:fs';

import { repositorySlug } from '../app/content/links';
import { pickDownload } from './pickDownload';
import type { GithubRelease } from './pickDownload';
import { downloadFile } from './readDownload';

const latest = `https://api.github.com/repos/${repositorySlug}/releases/latest`;

// First, so that a failure below cannot leave the previous run's answer behind.
rmSync(downloadFile, { force: true });

const headers = new Headers({ accept: 'application/vnd.github+json' });
// Raises the API's hourly limit, which a shared CI runner's address can use up.
if (process.env.GITHUB_TOKEN) {
    headers.set('authorization', `Bearer ${process.env.GITHUB_TOKEN}`);
}

const response = await fetch(latest, { headers });
if (!response.ok) {
    throw new Error(`Cannot read the latest release: ${latest} answered ${response.status} ${response.statusText}`);
}

const release = (await response.json()) as GithubRelease;
const download = pickDownload(release);
writeFileSync(downloadFile, `${JSON.stringify(download)}\n`);
console.log(`Download: Elapse ${download.version}, ${download.url}`);
