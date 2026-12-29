import type { PillState } from '../pill/ElapsePill.vue';

/** What the hero shows at one moment. Times are in seconds. */
export interface HeroState {
    /** The pill's state. While no pill is shown, that of the session it will come back with. */
    pill: PillState;
    shown: boolean;
    /** The main number: the session's length at work, the time since the last input otherwise. */
    main: number;
    session: number;
    today: number;
    line: string;
    /** How strong the light behind the pill is, 0 to 1. Its colour is the state's. */
    light: number;
}

interface Beat {
    /** How long the beat plays, in milliseconds. */
    ms: number;
    pill: PillState;
    shown: boolean;
    /** The main number at the start and at the end of the beat, and how it gets there. */
    from: number;
    to: number;
    ease: (progress: number) => number;
    /** The session's length, frozen while paused or on a break. Missing when the main number is the session. */
    session?: number;
    line: string;
}

const minute = 60;
const linear = (progress: number) => progress;
const smooth = (progress: number) => progress * progress * (3 - 2 * progress);
const slowing = (progress: number) => 1 - (1 - progress) ** 2.2;

/** The still the page is prerendered with, and where every cycle starts and ends: `WORK 52:13`, `TODAY 1h 40m`. */
const still = 52 * minute + 13;
const workedBefore = 100 * minute + 13 - still;
/** When the pill appears, by default (`docs/how-it-works.md`). */
const threshold = 45 * minute;
const stopped = 56 * minute + 20;
const left = 59 * minute + 24;

const beats: Beat[] = [
    { ms: 3000, pill: 'work', shown: true, from: still, to: still + 3, ease: linear, line: 'You’re working.' },
    { ms: 4600, pill: 'work', shown: true, from: still + 3, to: stopped, ease: smooth, line: 'You’re working.' },
    {
        ms: 4200,
        pill: 'paused',
        shown: true,
        from: 120,
        to: 215,
        ease: slowing,
        session: stopped,
        line: 'You stop to read. It pauses.',
    },
    { ms: 3400, pill: 'work', shown: true, from: stopped, to: left, ease: smooth, line: 'You carry on. Same session.' },
    { ms: 1700, pill: 'paused', shown: true, from: 120, to: 300, ease: smooth, session: left, line: 'You walk away.' },
    { ms: 5200, pill: 'break', shown: true, from: 300, to: 754, ease: smooth, session: left, line: 'That’s a real break.' },
    {
        ms: 2400,
        pill: 'work',
        shown: false,
        from: 0,
        to: threshold,
        ease: linear,
        line: 'You’re back. It counts, out of sight.',
    },
    { ms: 5000, pill: 'work', shown: true, from: threshold, to: still, ease: slowing, line: '45 minutes. Now you see it.' },
];

/** One cycle, in milliseconds. It ends in the state it starts from, so it repeats without a jump. */
export const heroCycle = beats.reduce((sum, beat) => sum + beat.ms, 0);

/** The digits change at most this often, so a fast stretch reads as time passing and not as noise. */
const digitStep = 66;

/** The hero at `ms` of playback. A pure function of time: late frames cannot add up, and nothing outgrows a cycle. */
export function heroStateAt(ms: number): HeroState {
    let at = ms % heroCycle;
    let index = 0;
    while (at >= beats[index]!.ms) {
        at -= beats[index]!.ms;
        index++;
    }

    const beat = beats[index]!;
    const seconds = secondsAt(beat, Math.floor(at / digitStep) * digitStep);
    // A pill that is away already holds what it will come back with, so its digits do not race as it appears.
    const main = beat.shown ? seconds : threshold;
    const session = beat.session ?? main;

    return {
        pill: beat.pill,
        shown: beat.shown,
        main,
        session,
        today: workedBefore + session,
        line: beat.line,
        light: beat.shown ? 1 : lightWhileAway(at / beat.ms),
    };
}

function secondsAt(beat: Beat, at: number): number {
    return beat.from + (beat.to - beat.from) * beat.ease(at / beat.ms);
}

/** While the pill is away the light carries the count: it goes out with the break, then warms up until 45:00. */
function lightWhileAway(progress: number): number {
    const out = 0.25;
    const lowest = 0.1;

    return progress < out
        ? 1 - (1 - lowest) * (progress / out)
        : lowest + (1 - lowest) * ((progress - out) / (1 - out));
}
