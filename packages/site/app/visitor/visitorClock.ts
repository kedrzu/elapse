import type { PillState } from '../pill/ElapsePill.vue';

/**
 * Elapse's rules at a page's pace: how long the visitor has been on this page without a break. Seconds here, minutes
 * in the app (`docs/how-it-works.md`, "Activity model").
 */
const second = 1000;
/** The pill stays away until this much has been counted. */
const threshold = 45 * second;
/** This long without input is a pause. */
const pauseAfter = 30 * second;
/** A tab hidden for longer than this was a break. */
const breakAfter = 60 * second;
/** How long the break's own time shows, once the visitor is back. */
const breakShown = 8 * second;

/** All times are milliseconds since the epoch, all lengths milliseconds. */
export interface VisitorClock {
    phase: 'counting' | 'paused' | 'hidden' | 'back';
    /** Counted before `since`; while counting, the time from `since` comes on top. */
    counted: number;
    since: number;
    lastInput: number;
    /** The break that has just ended, from the return until the next count starts; otherwise 0. */
    away: number;
    /** The latest time seen, so a system clock set back cannot take time away. */
    now: number;
}

/** What happened: the visitor did something, time passed, the tab was hidden or shown again. */
export type VisitorEvent = 'input' | 'tick' | 'hide' | 'show';

export interface VisitorPillView {
    state: PillState;
    /** The main number: the count, or the length of the pause or the break. */
    main: number;
    counted: number;
}

export function startVisitorClock(now: number, hidden: boolean): VisitorClock {
    return { phase: hidden ? 'hidden' : 'counting', counted: 0, since: now, lastInput: now, away: 0, now };
}

/** The clock after an event. Pure, and computed from timestamps, so a late tick counts nothing that did not happen. */
export function nextVisitorClock(clock: VisitorClock, event: VisitorEvent, at: number): VisitorClock {
    const now = Math.max(at, clock.now);
    const current = settle(clock, now);

    switch (event) {
        case 'tick':
            return current;
        case 'input':
            return current.phase === 'paused' ? count(current, current.counted) : { ...current, lastInput: now };
        case 'hide':
            return current.phase === 'hidden'
                ? current
                : { ...current, phase: 'hidden', counted: countedAt(current), since: now };
        case 'show':
            return current.phase === 'hidden' ? comeBack(current) : current;
    }
}

/** What the pill shows, or `undefined` while there is nothing to show. */
export function visitorPill(clock: VisitorClock): VisitorPillView | undefined {
    const counted = countedAt(clock);
    if (counted < threshold || clock.phase === 'hidden') {
        return undefined;
    }

    switch (clock.phase) {
        case 'counting':
            return { state: 'work', main: counted, counted };
        case 'paused':
            return { state: 'paused', main: clock.now - clock.lastInput, counted };
        case 'back':
            return { state: 'break', main: clock.away, counted };
    }
}

/** What has become true by `now` with no event of its own: a pause has begun, or the break has been shown. */
function settle(clock: VisitorClock, now: number): VisitorClock {
    const pausedAt = clock.lastInput + pauseAfter;
    if (clock.phase === 'counting' && now >= pausedAt) {
        // As of the moment the pause began, however late this tick is (a machine that slept).
        return { ...clock, phase: 'paused', counted: countedAt({ ...clock, now: pausedAt }), since: pausedAt, now };
    }

    if (clock.phase === 'back' && now >= clock.since + breakShown) {
        return count({ ...clock, now }, 0);
    }

    return { ...clock, now };
}

function comeBack(clock: VisitorClock): VisitorClock {
    const away = clock.now - clock.since;

    return away > breakAfter
        ? { ...clock, phase: 'back', since: clock.now, lastInput: clock.now, away }
        : // Gone again while the break was showing: it still ended the session.
          count(clock, clock.away > 0 ? 0 : clock.counted);
}

function count(clock: VisitorClock, counted: number): VisitorClock {
    return { ...clock, phase: 'counting', counted, since: clock.now, lastInput: clock.now, away: 0 };
}

function countedAt(clock: VisitorClock): number {
    return clock.phase === 'counting' ? clock.counted + clock.now - clock.since : clock.counted;
}
