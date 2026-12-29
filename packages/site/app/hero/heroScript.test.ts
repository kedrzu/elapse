import { expect, test } from 'bun:test';

import { formatClock, formatTotal } from '../pill/formatTime';
import { heroCycle, heroStateAt } from './heroScript';

/** Every state of one cycle, a frame apart. */
const frames = Array.from({ length: Math.ceil(heroCycle / 16) }, (_, index) => heroStateAt(index * 16));

test('starts from the still the page is prerendered with', () => {
    const { pill, shown, main, today, light } = heroStateAt(0);
    expect({ pill, shown, light, main: formatClock(main), today: formatTotal(today) }).toEqual({
        pill: 'work',
        shown: true,
        light: 1,
        main: '52:13',
        today: '1h 40m',
    });
});

test('goes through work, a pause, the same session, a real break, no pill and a new session', () => {
    const seen = frames.map(({ pill, shown }) => (shown ? pill : 'away'));
    expect(seen.filter((state, index) => state !== seen[index - 1])).toEqual([
        'work',
        'paused',
        'work',
        'paused',
        'break',
        'away',
        'work',
    ]);
});

test('a pause freezes the session, which then carries on from the same second', () => {
    const paused = frames.findIndex(frame => frame.pill === 'paused');
    const resumed = frames.findIndex((frame, index) => index > paused && frame.pill === 'work');
    expect(frames[resumed]!.main).toBe(frames[paused]!.session);
});

test('a break starts at five minutes and a new session shows from 45:00, as in the app', () => {
    const rest = frames.find(frame => frame.pill === 'break')!;
    const away = frames.findIndex(frame => !frame.shown);
    const back = frames.find((frame, index) => index > away && frame.shown)!;
    expect(formatClock(rest.main)).toBe('5:00');
    expect(formatClock(back.main)).toBe('45:00');
});

test('is without a pill for one stretch of 2.4 s, where the light goes out and warms up again', () => {
    const away = frames.filter(frame => !frame.shown);
    expect(away.length * 16).toBeWithin(2300, 2500);
    expect(Math.min(...away.map(frame => frame.light))).toBeLessThan(0.15);
    expect(away.at(-1)!.light).toBeGreaterThan(0.9);
});

test('ends a cycle where the next one starts', () => {
    const last = heroStateAt(heroCycle - 1);
    const first = heroStateAt(heroCycle);
    expect(first).toEqual(heroStateAt(0));
    expect(first.main - last.main).toBeWithin(0, 1);
    expect(first.today - last.today).toBeWithin(0, 1);
});

test('stays within the one day however long the page is open', () => {
    for (const hours of [1, 24, 24 * 30]) {
        const { today } = heroStateAt(hours * 3_600_000 + 12_345);
        expect(today).toBeWithin(93 * 60, 108 * 60);
    }
});
