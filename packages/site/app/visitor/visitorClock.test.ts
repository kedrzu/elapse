import { expect, test } from 'bun:test';

import { nextVisitorClock, startVisitorClock, visitorPill } from './visitorClock';
import type { VisitorEvent } from './visitorClock';

/** Plays events at the given seconds and returns what the pill shows after the last one, in whole seconds. */
function play(...events: [second: number, event: VisitorEvent][]) {
    let clock = startVisitorClock(0, false);
    for (const [second, event] of events) {
        clock = nextVisitorClock(clock, event, second * 1000);
    }

    const pill = visitorPill(clock);
    return pill && { state: pill.state, main: pill.main / 1000, counted: pill.counted / 1000 };
}

test('says nothing for 45 seconds, then shows the count', () => {
    expect(play([20, 'input'], [44.9, 'tick'])).toBeUndefined();
    expect(play([20, 'input'], [45, 'tick'])).toEqual({ state: 'work', main: 45, counted: 45 });
});

test('pauses after 30 seconds without input and shows the time since the last one', () => {
    expect(play([20, 'input'], [40, 'input'], [69.9, 'tick'])?.state).toBe('work');
    expect(play([20, 'input'], [40, 'input'], [75, 'tick'])).toEqual({ state: 'paused', main: 35, counted: 70 });
});

test('the next input resumes the same count', () => {
    expect(play([20, 'input'], [40, 'input'], [100, 'input'], [110, 'tick'])).toEqual({ state: 'work', main: 80, counted: 80 });
});

test('a tick that comes late, as after sleep, counts only up to where the pause began', () => {
    expect(play([20, 'input'], [40, 'input'], [4000, 'tick'])).toEqual({ state: 'paused', main: 3960, counted: 70 });
});

test('a hidden tab freezes the count at once, and a return within a minute resumes it', () => {
    expect(play([25, 'input'], [50, 'hide'], [110, 'show'], [115, 'tick'])).toEqual({
        state: 'work',
        main: 55,
        counted: 55,
    });
});

test('a tab hidden for over a minute was a break: its time shows for eight seconds, then the count starts over', () => {
    const away: [number, VisitorEvent][] = [
        [25, 'input'],
        [50, 'hide'],
        [250, 'show'],
    ];
    expect(play(...away)).toEqual({ state: 'break', main: 200, counted: 50 });
    // Input does not cut the eight seconds short.
    expect(play(...away, [253, 'input'], [257.9, 'tick'])?.state).toBe('break');
    expect(play(...away, [258, 'tick'])).toBeUndefined();
    expect(play(...away, [258, 'tick'], [280, 'input'], [302, 'tick'])).toBeUndefined();
    expect(play(...away, [258, 'tick'], [280, 'input'], [303, 'tick'])).toEqual({
        state: 'work',
        main: 45,
        counted: 45,
    });
});

test('a break the visitor took before the pill ever showed goes unmentioned', () => {
    expect(play([10, 'hide'], [500, 'show'])).toBeUndefined();
});

test('leaving again while the break shows starts a new absence', () => {
    expect(play([25, 'input'], [50, 'hide'], [250, 'show'], [252, 'hide'], [352, 'show'])?.main).toBe(100);
});

test('leaving again for a moment while the break shows does not bring the old count back', () => {
    const back: [number, VisitorEvent][] = [
        [25, 'input'],
        [50, 'hide'],
        [250, 'show'],
        [253, 'hide'],
        [256, 'show'],
    ];
    expect(play(...back, [257, 'tick'])).toBeUndefined();
    expect(play(...back, [280, 'input'], [301, 'tick'])).toEqual({ state: 'work', main: 45, counted: 45 });
    // The new session is an ordinary one: a short absence resumes it.
    expect(play(...back, [280, 'input'], [301, 'hide'], [311, 'show'])).toEqual({ state: 'work', main: 45, counted: 45 });
});

test('a page opened in a background tab starts counting when it is first seen', () => {
    let clock = startVisitorClock(0, true);
    clock = nextVisitorClock(clock, 'show', 30_000);
    clock = nextVisitorClock(clock, 'input', 50_000);
    expect(visitorPill(nextVisitorClock(clock, 'tick', 74_000))).toBeUndefined();
    expect(visitorPill(nextVisitorClock(clock, 'tick', 76_000))?.main).toBe(46_000);
});

test('a system clock set back takes nothing away', () => {
    expect(play([25, 'input'], [50, 'tick'], [10, 'tick'])).toEqual({ state: 'work', main: 50, counted: 50 });
});
