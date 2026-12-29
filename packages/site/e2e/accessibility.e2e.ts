import AxeBuilder from '@axe-core/playwright';
import { expect, test } from '@playwright/test';
import type { Page } from '@playwright/test';

import { open, scrollThrough, scrollTo } from './helpers';

const tags = ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa', 'best-practice'];

test('has no accessibility violations', async ({ page }) => {
    await open(page);
    await scrollThrough(page);
    // Let the last reveal end; a section half faded in would fail on contrast.
    await page.waitForTimeout(2000);

    expect(await violations(page)).toEqual([]);
});

test('the visitor’s pill has none either', async ({ page }) => {
    test.skip(test.info().project.name === 'phone', 'Phones have no room for it.');
    // Not standing still: axe waits on timers of its own.
    await page.clock.install();
    await open(page);
    await scrollTo(page, 2000);
    await page.clock.runFor(25_000);
    await page.mouse.move(200, 200);
    await page.clock.runFor(25_000);
    await page.getByRole('timer').hover();
    await expect(page.getByRole('button', { name: 'Close the timer' })).toHaveCSS('opacity', '1');

    expect(await violations(page, 'aside')).toEqual([]);
});

/**
 * Pictures of the pill have the app's own dim labels. They are images with a description, which WCAG leaves out of
 * contrast; axe does not, so they are kept from that one rule. The visitor's pill is read, and stays in.
 */
async function violations(page: Page, within = 'html') {
    const axe = () => new AxeBuilder({ page }).include(within);
    const results = [
        await axe().withTags(tags).disableRules('color-contrast').analyze(),
        await axe().withRules('color-contrast').exclude('[role=img] [data-pill]').analyze(),
    ];

    return results
        .flatMap(result => result.violations)
        .map(({ id, nodes }) => ({ id, nodes: nodes.map(node => node.target.join(' ')) }));
}
