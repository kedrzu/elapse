import { expect, test } from '@playwright/test';
import type { Page } from '@playwright/test';

import { openStopped, scrollTo } from './helpers';

test.beforeEach(({}, { project }) => {
    test.skip(project.name === 'phone', 'Phones have no room for it; the privacy test checks that it stays away.');
});

/** Opens the page, scrolls past the hero and counts to just short of the threshold, with an input on the way. */
async function countTo44(page: Page) {
    await openStopped(page);
    await scrollTo(page, 2000);
    await page.clock.runFor(22_000);
    await page.mouse.move(200, 200);
    await page.clock.runFor(22_000);
}

async function hideTab(page: Page, hidden: boolean) {
    await page.evaluate(value => {
        Object.defineProperty(document, 'hidden', { configurable: true, get: () => value });
        document.dispatchEvent(new Event('visibilitychange'));
    }, hidden);
}

test('stays away for 45 seconds, then counts', async ({ page }) => {
    await countTo44(page);
    const timer = page.getByRole('timer');
    await expect(timer).toHaveCount(0);

    await page.clock.runFor(2000);
    await expect(timer).toHaveText(/THIS PAGE\s*0:4[56]/);
    await expect(page.getByText('Nothing is saved or sent.')).toBeAttached();
});

test('pauses without input and picks up from the same place', async ({ page }) => {
    await countTo44(page);
    await page.clock.runFor(18_000);
    await expect(page.getByRole('timer')).toHaveText(/PAUSED\s*0:(39|40)\s*THIS PAGE\s*0:5[12]/);

    await page.mouse.move(300, 300);
    await page.clock.runFor(1000);
    await expect(page.getByRole('timer')).toHaveText(/^\s*THIS PAGE\s*0:5[23]/);
});

test('calls a minute in another tab a break, then starts from zero', async ({ page }) => {
    await countTo44(page);
    await page.clock.runFor(3000);
    await hideTab(page, true);
    await page.clock.runFor(70_000);
    await hideTab(page, false);
    await page.clock.runFor(500);
    await expect(page.getByRole('timer')).toHaveText(/BREAK\s*1:1\d\s*THIS PAGE\s*0:4[67]/);

    await page.clock.runFor(9000);
    await expect(page.getByRole('timer')).toHaveCount(0);
});

test('closes for good', async ({ page }) => {
    await countTo44(page);
    await page.clock.runFor(2000);
    await page.getByRole('timer').hover();
    await page.getByRole('button', { name: 'Close the timer' }).click();
    await page.clock.runFor(1000);
    await expect(page.getByRole('timer')).toHaveCount(0);

    await page.mouse.move(100, 100);
    await page.clock.runFor(20_000);
    await expect(page.getByRole('timer')).toHaveCount(0);
});

test('is never on screen together with the hero’s pill', async ({ page }) => {
    await countTo44(page);
    await page.clock.runFor(2000);
    await expect(page.getByRole('timer')).toHaveCount(1);

    await scrollTo(page, 0);
    await expect(async () => {
        // The page learns of the scroll in real time, and fades the pill out in the clock's.
        await page.clock.runFor(100);
        await expect(page.getByRole('timer')).toHaveCount(0, { timeout: 50 });
    }).toPass();
});

test('counts on out of sight while the hero is on screen, and shows once it is gone', async ({ page }) => {
    await openStopped(page);
    for (let seconds = 0; seconds < 60; seconds += 20) {
        await page.mouse.move(200 + seconds, 200);
        await page.clock.runFor(20_000);
    }
    await expect(page.getByRole('timer')).toHaveCount(0);

    await scrollTo(page, 2000);
    await expect(page.getByRole('timer')).toHaveText(/THIS PAGE\s*1:0\d/);
});
