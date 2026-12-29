<script setup lang="ts">
import { useTemplateRef } from 'vue';

import { useReveal } from '../motion/useReveal';
import SectionHeading from '../ui/SectionHeading.vue';

interface Stretch {
    kind: 'work' | 'break';
    start: number;
    minutes: number;
}

/** The afternoon both rows cover, 13:00 to 16:00. */
const afternoon = 180;

const rows = [
    {
        name: 'Pomodoro',
        note: 'The clock decides when you stop.',
        picture: 'Six stretches of work, 25 minutes each, with a five-minute break after every one',
        stretches: lay([25, 5, 25, 5, 25, 5, 25, 5, 25, 5, 25, 5]),
        strict: true,
    },
    {
        name: 'Elapse',
        note: 'You do. Short or long, whatever suits you.',
        picture: 'Sessions of 18, 31, 12, 38 and 24 minutes, with breaks of 6 to 17 minutes between them',
        stretches: lay([18, 9, 31, 17, 12, 6, 38, 14, 24, 11]),
        strict: false,
    },
];

const hours = [0, 30, 60, 90, 120, 150, 180].map(minutes => ({
    at: percent(minutes),
    label: `${13 + Math.floor(minutes / 60)}:${minutes % 60 === 0 ? '00' : '30'}`,
    half: minutes % 60 !== 0,
}));

const section = useTemplateRef<HTMLElement>('section');
const drawing = useTemplateRef<HTMLElement>('drawing');
const reveal = useReveal(section);
const draw = useReveal(drawing, 0.25);

/** Work and breaks in turn, one after another. */
function lay(minutes: number[]): Stretch[] {
    let start = 0;
    return minutes.map((length, index) => {
        const stretch: Stretch = { kind: index % 2 === 0 ? 'work' : 'break', start, minutes: length };
        start += length;
        return stretch;
    });
}

function percent(minutes: number): string {
    return `${((minutes / afternoon) * 100).toFixed(3)}%`;
}
</script>

<template>
    <section ref="section" :data-reveal="reveal" :class="css.root">
        <div :class="css.top">
            <SectionHeading title="Why not a Pomodoro timer?" :class="css.heading" />
            <div :class="css.argument">
                <p>
                    Elapse grew out of Pomodoro. The technique works, but you have to remember to start the timer, and
                    the break comes when the clock says so, not when you reach a stopping point.
                </p>
                <p>
                    Elapse turns it around. It always counts on its own and never tells you when to stop. When to take a
                    break stays your call.
                </p>
            </div>
        </div>
        <div ref="drawing" :data-draw="draw" data-drawing="pomodoro" :class="css.drawing">
            <div aria-hidden="true" :class="css.grid">
                <span
                    v-for="hour in hours"
                    :key="hour.label"
                    :class="[css.hour, { [css.half!]: hour.half }]"
                    :style="{ left: hour.at }"
                >
                    <span :class="css.time">{{ hour.label }}</span>
                </span>
            </div>
            <div v-for="row in rows" :key="row.name" :class="css.row">
                <p :class="css.name">{{ row.name }}</p>
                <div :class="css.track">
                    <div role="img" :aria-label="row.picture" :class="[css.stretches, { [css.strict!]: row.strict }]">
                        <span
                            v-for="stretch in row.stretches"
                            :key="stretch.start"
                            :class="css[stretch.kind]"
                            :style="{ left: percent(stretch.start), width: percent(stretch.minutes) }"
                        />
                    </div>
                    <p :class="css.note">{{ row.note }}</p>
                </div>
            </div>
        </div>
    </section>
</template>

<style lang="scss" module="css">
.root {
    @include gutter;

    padding-block: 136px;
    background: linear-gradient(#1b1625, #15121d 35%, #0e0f15);

    @include phone {
        padding-block: 80px;
    }
}

.top {
    display: flex;
    justify-content: space-between;
    gap: 64px;

    @include compact {
        flex-direction: column;
        gap: 24px;
    }
}

.heading {
    max-width: 520px;
}

.argument {
    @include reveal(80ms);

    max-width: 560px;
    padding-top: 8px;
    font-size: 18px;
    line-height: 1.55;
    color: $text-body;

    p + p {
        margin-top: 16px;
    }

    @include compact {
        max-width: 640px;
        padding-top: 0;
    }

    @include phone {
        font-size: 16px;
        line-height: 1.5;

        p + p {
            margin-top: 24px;
        }
    }
}

.drawing {
    --names: 140px;

    position: relative;
    max-width: 1148px;
    height: 300px;
    margin-top: 64px;

    @include phone {
        --names: 0px;

        height: 250px;
        margin-top: 24px;
    }
}

.grid {
    position: absolute;
    top: 24px;
    bottom: 40px;
    left: var(--names);
    right: 0;

    @include phone {
        top: 40px;
    }
}

.hour {
    position: absolute;
    top: 0;
    bottom: 0;
    width: 1px;
    background: #ffffff0f;

    @include phone {
        background: #ffffff14;

        &:last-child {
            margin-left: -1px;
        }
    }
}

.half {
    @include phone {
        display: none;
    }
}

.time {
    position: absolute;
    top: calc(100% + 12px);
    transform: translateX(-50%);
    font-family: $font-mono;
    font-size: 13px;
    line-height: 1.32;
    color: #ffffff8c;

    @include phone {
        font-size: 12px;

        .hour:first-child & {
            transform: none;
        }

        .hour:last-child & {
            transform: translateX(-100%);
        }
    }
}

.row {
    position: absolute;
    top: 77px;
    inset-inline: 0;

    & + & {
        top: 187px;
    }

    @include phone {
        top: 52px;

        & + & {
            top: 132px;
        }
    }
}

.name {
    position: absolute;
    top: 1px;
    font-size: 14px;
    font-weight: 600;
    line-height: 1.25;

    @include phone {
        position: static;
        height: 20px;
        font-size: 13px;
    }
}

.track {
    margin-left: var(--names);
}

// Both afternoons pass together, from left to right.
.stretches {
    position: relative;
    height: 20px;

    @include phone {
        height: 16px;
    }

    @include motion {
        [data-draw='waiting'] & {
            clip-path: inset(0 100% 0 0);
        }

        [data-draw='revealed'] & {
            clip-path: inset(0);
            transition: clip-path 1800ms cubic-bezier(0.35, 0, 0.35, 1) 120ms;
        }
    }
}

.work,
.break {
    position: absolute;
    top: 0;
    height: 100%;
    // The gap between two stretches.
    border-right: 4px solid transparent;
    background-clip: padding-box;

    // The rounding belongs inside the gap, so a pseudo-element carries the colour.
    &::before {
        content: '';
        position: absolute;
        inset: 0;
        border-radius: 10px;
        background: var(--colour);
    }

    @include phone {
        border-right-width: 3px;
    }
}

.work {
    --colour: #{$session};

    .strict & {
        --colour: #ffffffb3;
    }
}

.break {
    --colour: #{$rest};
}

.note {
    margin-top: 12px;
    font-size: 13px;
    line-height: 1.25;
    color: $text-faint;

    @include phone {
        margin-top: 6px;
    }
}
</style>
