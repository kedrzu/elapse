import { readFile } from 'node:fs/promises';

import { expect, test } from '@playwright/test';

import { open, scrollThrough } from './helpers';

const repository = 'https://github.com/kedrzu/elapse';

const headings = [
    'Be mindful of your time at the desk.',
    'Why not a Pomodoro timer?',
    'It shows up only when you’ve been sitting too long.',
    'Nothing to start, stop or confirm.',
    'Your day at a glance.',
    'Tuned to how you work.',
    'Free, private, open source.',
    'Install.',
];

test('shows every section once, with nothing broken', async ({ page }) => {
    const problems: string[] = [];
    const requested: string[] = [];
    page.on('request', request => {
        if (!request.url().startsWith('data:')) {
            requested.push(request.url());
        }
    });
    page.on('console', message => {
        if (message.type() === 'error') {
            problems.push(message.text());
        }
    });
    page.on('pageerror', error => problems.push(String(error)));
    page.on('requestfailed', request => problems.push(`failed: ${request.url()}`));
    page.on('response', response => {
        if (response.status() >= 400) {
            problems.push(`${response.status()}: ${response.url()}`);
        }
    });

    await open(page);
    await scrollThrough(page);

    expect((await page.locator('h1, h2').allInnerTexts()).map(text => text.replace(/\s+/g, ' '))).toEqual(headings);
    const broken = await page
        .locator('img:visible')
        .evaluateAll(images => images.filter(image => !(image as HTMLImageElement).naturalWidth).length);
    expect(broken).toBe(0);
    expect(problems).toEqual([]);
    expect(requested.filter((url, index) => requested.indexOf(url) !== index), 'downloaded twice').toEqual([]);
});

test('never scrolls sideways', async ({ page }) => {
    for (const width of [page.viewportSize()!.width, 320, 721, 1024]) {
        await page.setViewportSize({ width, height: 800 });
        await open(page);
        // Against the width asked for: a phone's own viewport grows to fit what sticks out.
        expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(width);
    }
});

test('downloads the newest disk image and links to GitHub', async ({ page }) => {
    await open(page);

    const downloads = page.getByRole('link', { name: /^Download/ });
    await expect(downloads).toHaveCount(3);
    for (const link of await downloads.all()) {
        await expect(link).toHaveAttribute('href', `${repository}/releases/latest/download/Elapse.dmg`);
    }

    const stars = page.getByRole('link', { name: 'Star on GitHub' });
    await expect(stars).toHaveCount(2);
    for (const link of await stars.all()) {
        await expect(link).toHaveAttribute('href', repository);
    }
});

test('ends with the footer and its links', async ({ page }) => {
    await open(page);

    const footer = page.getByRole('contentinfo');
    await expect(footer).toBeVisible();
    const links = await footer
        .getByRole('link')
        .evaluateAll(all => all.map(link => [link.textContent, link.getAttribute('href')]));
    expect(links).toEqual([
        ['GitHub', repository],
        ['Releases', `${repository}/releases`],
        ['How Elapse works', `${repository}/blob/main/docs/how-it-works.md`],
        ['Issues', `${repository}/issues`],
        ['MIT License', `${repository}/blob/main/LICENSE`],
    ]);
});

test('publishes the licences of its fonts and icons', async ({ request }) => {
    const published = await (await request.get('licenses.txt')).text();
    for (const source of [
        '../node_modules/@fontsource-variable/inter/LICENSE',
        '../node_modules/@fontsource-variable/jetbrains-mono/LICENSE',
        '../../../Sources/Elapse/Resources/Icons/LICENSE.lucide.txt',
    ]) {
        expect(published).toContain((await readFile(new URL(source, import.meta.url), 'utf8')).trim());
    }
});

test('every link within the page leads somewhere', async ({ page }) => {
    await open(page);

    const missing = await page
        .locator('a[href^="#"]')
        .evaluateAll(links => links.map(link => link.getAttribute('href')!).filter(href => !document.querySelector(href)));
    expect(missing).toEqual([]);
});

test.describe('Homebrew', () => {
    test.use({ permissions: ['clipboard-read', 'clipboard-write'] });

    test("copies the README's own commands", async ({ page }) => {
        const readme = await readFile(new URL('../../../README.md', import.meta.url), 'utf8');
        const commands = /```(?:bash|sh)\n(brew [\s\S]*?)\n```/.exec(readme)?.[1];
        expect(commands).toBeTruthy();

        await open(page);
        await expect(page.locator('[data-homebrew]')).toHaveText(commands!);
        const copy = page.getByRole('button', { name: 'Copy the Homebrew commands' });
        await copy.click();
        await expect(page.getByRole('button', { name: 'Copied the Homebrew commands' })).toBeVisible();
        expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(commands);
    });
});

test('keeps the links clear of the notch', async ({ page }) => {
    test.skip(test.info().project.name === 'phone', 'The menu bar with a notch in it is the wide layout.');

    for (const width of [1440, 1161, 1160, 1024]) {
        await page.setViewportSize({ width, height: 800 });
        await open(page);
        const notch = (await page.locator('[data-notch]').boundingBox())!;
        for (const link of await page.locator('header a:visible').all()) {
            const box = (await link.boundingBox())!;
            const clear = box.x + box.width <= notch.x || box.x >= notch.x + notch.width;
            expect(clear, `${await link.innerText()} at ${width}`).toBe(true);
        }
    }
});
