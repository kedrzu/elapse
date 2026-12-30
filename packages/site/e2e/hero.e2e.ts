import { expect, test } from '@playwright/test';

import { open, openStopped, scrollTo } from './helpers';

const still = /WORK\s*52:13/;

test('lives through work, a pause, a break and a new session', async ({ page }) => {
    const phone = test.info().project.name === 'phone';
    await openStopped(page);
    const pill = page.locator('[data-hero-pill]');
    const line = page.locator('[data-hero-line]');
    await expect(page.getByRole('button', { name: 'Pause the animation' })).toBeVisible();

    // `at` is seconds into the cycle, each in the middle of a stretch.
    const moments = [
        { at: 1, line: 'You’re working.', pill: /^WORK 52:1\d TODAY 1h 40m$/ },
        { at: 10, line: 'You stop to read. It pauses.', pill: /^PAUSED [23]:\d\d WORK 56:20 TODAY 1h 44m$/ },
        { at: 13, line: 'You carry on. Same session.', pill: /^WORK 5[678]:\d\d TODAY 1h 4[4567]m$/ },
        { at: 16, line: 'You walk away.', pill: /^PAUSED [234]:\d\d WORK 59:24 TODAY 1h 47m$/ },
        { at: 21.8, line: 'That’s a real break.', pill: /^BREAK 12:\d\d WORK 59:24 TODAY 1h 47m$/ },
        { at: 23.5, line: 'You’re back. It counts, out of sight.', pill: undefined },
        { at: 25, line: '45 minutes. Now you see it.', pill: /^WORK 4[5-9]:\d\d TODAY 1h 3[3-7]m$/ },
        { at: 31, line: 'You’re working.', pill: /^WORK 52:1\d TODAY 1h 40m$/ },
    ];

    let now = 0;
    for (const moment of moments) {
        await page.clock.runFor((moment.at - now) * 1000);
        now = moment.at;
        await expect(line).toHaveText(moment.line);

        const picture = pill.locator('> *');
        if (!moment.pill) {
            await expect(picture).toHaveCSS('opacity', '0');
            continue;
        }

        await expect(picture).toHaveCSS('opacity', '1');
        const text = async () => (await pill.innerText()).replace(/\s+/g, ' ').trim();
        // Phones fold TODAY away while the tile shows.
        const folds = phone && /PAUSED|BREAK/.test(moment.pill.source);
        await expect.poll(text).toMatch(folds ? new RegExp(moment.pill.source.replace(/ TODAY.*\$/, '$')) : moment.pill);

        await expect
            .poll(async () => {
                const box = (await picture.boundingBox())!;
                return box.x >= 0 && box.x + box.width <= page.viewportSize()!.width;
            })
            .toBe(true);
    }
});

test('Pause stops it and Play carries on', async ({ page }) => {
    await openStopped(page);
    const pill = page.locator('[data-hero-pill]');
    await page.clock.runFor(5000);
    await page.getByRole('button', { name: 'Pause the animation' }).click();
    const paused = await pill.innerText();
    await page.clock.runFor(10_000);
    expect(await pill.innerText()).toBe(paused);

    await page.getByRole('button', { name: 'Play the animation' }).click();
    await page.clock.runFor(1500);
    expect(await pill.innerText()).not.toBe(paused);
});

test.describe('with reduced motion', () => {
    test.use({ contextOptions: { reducedMotion: 'reduce' } });

    test('stands still, and everything on the page is simply there', async ({ page }) => {
        await openStopped(page);
        await page.clock.runFor(20_000);

        await expect(page.locator('[data-hero-pill]')).toHaveText(still);
        await expect(page.getByRole('button', { name: /the animation/ })).toHaveCount(0);
        await expect(page.locator('[data-reveal], [data-draw]')).toHaveCount(0);
    });
});

test.describe('without JavaScript', () => {
    test.use({ javaScriptEnabled: false });

    test('the page is whole', async ({ page }) => {
        await page.goto('');

        await expect(page.locator('[data-hero-pill]')).toHaveText(still);
        await expect(page.getByRole('heading', { level: 2 })).toHaveCount(7);
        await expect(page.getByRole('link', { name: 'Download for Mac' }).first()).toBeVisible();
        await expect(page.locator('[data-homebrew]')).toBeVisible();
        for (const drawing of await page.locator('[data-drawing]').all()) {
            await expect(drawing).toBeVisible();
            await expect(drawing).not.toHaveAttribute('data-draw');
        }
        // Nothing that would do nothing.
        await expect(page.getByRole('button')).toHaveCount(0);
    });
});

test('each time drawing draws itself once', async ({ page }) => {
    await open(page);

    for (const name of ['pomodoro', 'threshold']) {
        const drawing = page.locator(`[data-drawing=${name}]`);
        // What each one draws last: the afternoons are uncovered as a whole, the line of time grows.
        const drawn = () =>
            drawing.evaluate(element =>
                [...element.querySelectorAll('[class*=stretches], [class*=shown]')].every(part => {
                    const { clipPath, transform } = getComputedStyle(part);
                    return ['none', 'inset(0px)'].includes(clipPath) && ['none', 'matrix(1, 0, 0, 1, 0, 0)'].includes(transform);
                }),
            );
        const show = () => drawing.evaluate(element => element.scrollIntoView({ block: 'center', behavior: 'instant' }));

        await expect(drawing).toHaveAttribute('data-draw', 'waiting');
        expect(await drawn(), name).toBe(false);
        await show();
        await expect.poll(drawn, name).toBe(true);

        await scrollTo(page, 0);
        await expect(drawing).not.toBeInViewport();
        await show();
        expect(await drawn(), name).toBe(true);
    }
});
