<script setup lang="ts">
import { useTemplateRef } from 'vue';

import { useReveal } from '../motion/useReveal';
import ElapsePill from '../pill/ElapsePill.vue';
import type { PillColumn, PillState } from '../pill/ElapsePill.vue';
import SectionHeading from '../ui/SectionHeading.vue';

interface Moment {
    /** What you do, and what Elapse makes of it. */
    you: string;
    elapse: string;
    /** The colour the tape runs in from this moment to the next. */
    tape: 'short' | PillState;
    pill?: { picture: string; state: PillState; main: PillColumn; sides: PillColumn[] };
}

const moments: Moment[] = [
    { you: 'You start working.', elapse: 'It counts on its own, out of sight.', tape: 'short' },
    {
        you: 'You lose track of time.',
        elapse: 'After 45 minutes by default, the pill shows up.',
        tape: 'work',
        pill: {
            picture: 'The pill at work: WORK 52:13, TODAY 1h 40m',
            state: 'work',
            main: { label: 'WORK', value: '52:13' },
            sides: [{ label: 'TODAY', value: '1h 40m' }],
        },
    },
    {
        you: 'You stop to read or think.',
        elapse: 'The counter pauses while your session carries on.',
        tape: 'paused',
        pill: {
            picture: 'The pill paused: PAUSED 2:30, WORK 58:40, TODAY 1h 46m',
            state: 'paused',
            main: { label: 'PAUSED', value: '2:30' },
            sides: [
                { label: 'WORK', value: '58:40' },
                { label: 'TODAY', value: '1h 46m' },
            ],
        },
    },
    {
        you: 'You step away.',
        elapse: 'Five minutes by default, and it’s a real break.',
        tape: 'break',
        pill: {
            picture: 'The pill on a break: BREAK 12:34, WORK 1:01:05, TODAY 1h 49m',
            state: 'break',
            main: { label: 'BREAK', value: '12:34' },
            sides: [
                { label: 'WORK', value: '1:01:05' },
                { label: 'TODAY', value: '1h 49m' },
            ],
        },
    },
    { you: 'You come back.', elapse: 'The next session starts from zero.', tape: 'short' },
];

const section = useTemplateRef<HTMLElement>('section');
const reveal = useReveal(section);
</script>

<template>
    <section ref="section" :data-reveal="reveal" :class="css.root">
        <SectionHeading title="Nothing to start, stop or confirm." :class="css.heading">
            No timers, no projects, no “skip break” button, no Dock icon. You can go a whole day without touching it.
        </SectionHeading>
        <ol :class="css.day">
            <li v-for="moment in moments" :key="moment.you" :class="[css.moment, css[moment.tape]]">
                <p :class="css.you">{{ moment.you }}</p>
                <div :class="css.answer">
                    <span v-if="moment.pill" role="img" :aria-label="moment.pill.picture" :class="css.pill">
                        <ElapsePill
                            aria-hidden="true"
                            :state="moment.pill.state"
                            :main="moment.pill.main"
                            :sides="moment.pill.sides"
                        />
                    </span>
                    <p :class="css.elapse">{{ moment.elapse }}</p>
                </div>
            </li>
        </ol>
    </section>
</template>

<style lang="scss" module="css">
.root {
    @include gutter;

    padding-block: 136px 152px;
    background: linear-gradient(#0b0c12, #06070a);

    @include phone {
        padding-block: 80px;
    }
}

.heading {
    max-width: 760px;
    margin-inline: auto;
    text-align: center;

    @include phone {
        text-align: left;
    }
}

.day {
    @include reveal(80ms);

    max-width: 1200px;
    margin: 72px auto 0;
    padding: 0;
    list-style: none;

    @include phone {
        margin-top: 24px;
    }
}

// Each moment holds the tape from its own dot to the next one's; the dot is `--dot` below the moment's top.
.moment {
    --dot: 40px;
    --axis: 50%;

    position: relative;
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    column-gap: 96px;
    min-height: 197.5px;

    &::before,
    &::after {
        content: '';
        position: absolute;
    }

    &::before {
        top: calc(var(--dot) + 2px);
        bottom: calc(2px - var(--dot));
        left: calc(var(--axis) - 5px);
        width: 10px;
        border-radius: 5px;
        background: var(--tape);
    }

    &::after {
        top: calc(var(--dot) - 7px);
        left: calc(var(--axis) - 7px);
        width: 14px;
        height: 14px;
        border: 3px solid #06070a;
        border-radius: 50%;
        background: var(--tape);
    }

    &:first-child::before {
        top: 0;
        background: linear-gradient(transparent, var(--tape));
    }

    &:last-child {
        min-height: 108px;

        &::before {
            bottom: 0;
            background: linear-gradient(var(--tape), transparent);
        }
    }

    @include phone {
        --dot: 13px;
        --axis: 10px;

        display: block;
        min-height: 0;
        padding: 0 0 44px 32px;

        &::before {
            left: 6px;
            width: 8px;
            border-radius: 4px;
        }

        &:last-child {
            min-height: 0;
            padding-bottom: 23px;
        }
    }
}

.short {
    --tape: #{$short};
}

.work {
    --tape: #{$session};
}

.paused {
    --tape: #{$paused};
}

.break {
    --tape: #{$rest};
}

.you {
    padding-top: 23px;
    font-size: 28px;
    font-weight: 500;
    line-height: 1.2;
    letter-spacing: -0.6px;
    text-align: right;

    @include phone {
        padding-top: 0;
        font-size: 22px;
        letter-spacing: -0.4px;
        text-align: left;
    }
}

.pill {
    display: block;
    // The widest pill, 15 times its text size, never outgrows its half of the page.
    font-size: min(30px, calc((100vw - 192px) / 2 / 15.1));
    // Its middle on the dot.
    margin-top: calc(var(--dot) - 1.625em);

    @include phone {
        margin-top: 12px;
        // 20 px, the app's own, as designed for 390; smaller phones get a smaller pill.
        font-size: min(20px, 5.1vw);
    }
}

.elapse {
    font-size: 17px;
    line-height: 1.4;
    color: $text-body;
    padding-top: 28px;

    .pill + & {
        padding-top: 17px;
    }

    @include phone {
        &,
        .pill + & {
            padding-top: 12px;
            font-size: 15px;
            line-height: 1.45;
        }
    }
}
</style>
