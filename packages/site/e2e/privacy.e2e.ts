import { expect, test } from '@playwright/test';

import { open, scrollThrough, scrollTo } from './helpers';

test('sends and stores nothing, the visitor’s own timer included', async ({ page, context, baseURL }) => {
    const elsewhere: string[] = [];
    page.on('request', request => {
        const { origin, protocol } = new URL(request.url());
        if (protocol !== 'data:' && protocol !== 'blob:' && origin !== new URL(baseURL!).origin) {
            elsewhere.push(request.url());
        }
    });

    await page.clock.install();
    await open(page);
    await scrollThrough(page);

    // The visitor's pill, which counts something about them, is on the page by now (never on a phone).
    await scrollTo(page, 2000);
    await page.clock.runFor(25_000);
    await page.mouse.move(200, 200);
    await page.clock.runFor(25_000);
    await expect(page.getByRole('timer')).toHaveCount(test.info().project.name === 'phone' ? 0 : 1);

    expect(elsewhere).toEqual([]);
    expect(await context.cookies()).toEqual([]);
    expect(
        await page.evaluate(async () => ({
            local: localStorage.length,
            session: sessionStorage.length,
            databases: (await indexedDB.databases()).length,
            caches: (await caches.keys()).length,
            workers: (await navigator.serviceWorker.getRegistrations()).length,
        })),
    ).toEqual({ local: 0, session: 0, databases: 0, caches: 0, workers: 0 });
});
