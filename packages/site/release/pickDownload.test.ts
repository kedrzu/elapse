import { expect, test } from 'bun:test';

import { pickDownload } from './pickDownload';
import type { GithubRelease } from './pickDownload';

function release(changes: Partial<GithubRelease> = {}): GithubRelease {
    return {
        tag_name: 'v1.2.3',
        draft: false,
        prerelease: false,
        assets: ['appcast.xml', 'Elapse-1.2.2.zip', 'Elapse-1.2.3.zip'].map(name => ({
            name,
            browser_download_url: `https://example.com/${name}`,
        })),
        ...changes,
    };
}

test("picks the zip of the release's own version", () => {
    expect(pickDownload(release())).toEqual({ url: 'https://example.com/Elapse-1.2.3.zip', version: '1.2.3' });
});

test('refuses a release without its zip, naming what is missing and what is there', () => {
    const assets = release().assets.slice(0, 2);
    expect(() => pickDownload(release({ assets }))).toThrow(
        'Release v1.2.3 has no Elapse-1.2.3.zip (it has appcast.xml, Elapse-1.2.2.zip)',
    );
});

test('refuses a draft and a pre-release', () => {
    expect(() => pickDownload(release({ draft: true }))).toThrow('draft or a pre-release');
    expect(() => pickDownload(release({ prerelease: true }))).toThrow('draft or a pre-release');
});
