import { expect } from '@playwright/test';
import type { Page } from '@playwright/test';

/** Opens the page and waits until it is interactive: the copy button is there only after mount. */
export async function open(page: Page) {
    await page.goto('');
    await expect(copyButton(page)).toBeAttached();
}

function copyButton(page: Page) {
    return page.locator('#homebrew').getByRole('button');
}

/** Opens the page with time standing still; only `page.clock.runFor` moves it from here. */
export async function openStopped(page: Page) {
    const start = new Date('2026-12-29T14:00:00');
    await page.clock.install({ time: start });
    await page.clock.pauseAt(start);
    await page.goto('');
    // The page mounts from an idle callback, which stands still with the clock.
    await expect(async () => {
        await page.clock.runFor(20);
        await expect(copyButton(page)).toBeAttached({ timeout: 20 });
    }).toPass({ intervals: [0] });
}

/** Scrolls the whole page a screen at a time, so every section reveals itself and every image loads, and back up. */
export async function scrollThrough(page: Page) {
    const { height, screen } = await page.evaluate(() => ({
        height: document.documentElement.scrollHeight,
        screen: window.innerHeight,
    }));
    for (let top = 0; top < height; top += screen / 2) {
        await scrollTo(page, top);
        await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => setTimeout(resolve, 50))));
    }

    await scrollTo(page, 0);
    await expect(page.locator('[data-reveal="waiting"], [data-draw="waiting"]')).toHaveCount(0);
}

export async function scrollTo(page: Page, top: number) {
    await page.evaluate(y => window.scrollTo({ top: y, behavior: 'instant' }), top);
}
