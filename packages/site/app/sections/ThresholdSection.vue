<script setup lang="ts">
import { useTemplateRef } from 'vue';

import { useReveal } from '../motion/useReveal';
import ElapsePill from '../pill/ElapsePill.vue';
import { formatClock } from '../pill/formatTime';
import SectionHeading from '../ui/SectionHeading.vue';

/** Every five minutes along the line; the pill appears at the ninth. Past the page's edge the rest are cut off. */
const threshold = 9;
const ticks = Array.from({ length: 17 }, (_, index) => ({
    index,
    passed: index >= threshold,
    long: index % 3 === 0,
    label: index % 3 === 0 && index <= 12 ? formatClock(index * 300) : undefined,
}));

const section = useTemplateRef<HTMLElement>('section');
const drawing = useTemplateRef<HTMLElement>('drawing');
const reveal = useReveal(section);
const draw = useReveal(drawing, 0.35);
</script>

<template>
    <section id="how-it-works" ref="section" :data-reveal="reveal" :class="css.root">
        <div :class="css.copy">
            <SectionHeading title="It shows up only when you’ve been sitting too long." :class="css.heading">
                Elapse counts on its own while you work and stays out of sight. Once you’ve worked without a real break
                for 45 minutes by default, or as long as you choose, a small pill shows the time in the corner of your
                screen.
            </SectionHeading>
        </div>
        <div
            ref="drawing"
            :data-draw="draw"
            data-drawing="threshold"
            role="img"
            aria-label="A line of work time: nothing shows until 45:00, where the pill appears with WORK 45:00 and TODAY 1h 33m"
            :class="css.drawing"
        >
            <div aria-hidden="true">
                <span :class="css.hidden" />
                <span :class="css.shown" />
                <span
                    v-for="tick in ticks"
                    :key="tick.index"
                    :class="[css.tick, { [css.long!]: tick.long, [css.passed!]: tick.passed }]"
                    :style="{ '--index': tick.index }"
                >
                    <span
                        v-if="tick.label"
                        :class="[css.time, { [css.now!]: tick.index === threshold, [css.first!]: tick.index === 0 }]"
                        >{{ tick.label }}</span
                    >
                </span>
                <span :class="css.marker" />
                <span :class="css.stem" />
                <span :class="css.pill">
                    <ElapsePill
                        state="work"
                        :main="{ label: 'WORK', value: '45:00' }"
                        :sides="[{ label: 'TODAY', value: '1h 33m' }]"
                    />
                </span>
                <p :class="css.caption">Counting, out of sight</p>
            </div>
        </div>
    </section>
</template>

<style lang="scss" module="css">
.root {
    padding-block: 136px 152px;
    background: linear-gradient(#0e0f15, #0b0c12);

    @include phone {
        padding-block: 80px 96px;
    }
}

.copy {
    @include gutter;
}

.heading {
    max-width: 720px;
}

.drawing {
    // The line's zero is at the text's edge, 45:00 at the same part of the width on every screen.
    --start: #{$gutter};
    --step: calc((71vw - var(--start)) / 9);
    --at: calc(var(--start) + 9 * var(--step));
    --line: 300px;

    position: relative;
    height: 400px;
    margin-top: 72px;
    overflow: hidden;

    @include phone {
        --start: #{$gutter-phone};
        --step: calc((74.4vw - var(--start)) / 9);
        --line: 220px;

        height: 300px;
        margin-top: 40px;
    }
}

.hidden,
.shown {
    position: absolute;
    transform-origin: left;
}

.hidden {
    top: calc(var(--line) - 1px);
    left: 0;
    width: var(--at);
    height: 2px;
    background: linear-gradient(90deg, #ffffff00, #ffffff14 12%, #ffffff1a);
}

.shown {
    top: calc(var(--line) - 3px);
    left: var(--at);
    right: 0;
    height: 6px;
    background: $session;
    box-shadow: 0 0 14px #f2c2752e;
}

.tick {
    position: absolute;
    top: calc(var(--line) + 10px);
    left: calc(var(--start) + var(--index) * var(--step));
    width: 1px;
    height: 6px;
    background: #ffffff2e;

    @include phone {
        height: 5px;
    }
}

.long {
    height: 12px;

    @include phone {
        height: 10px;
    }
}

.passed {
    background: #f2c27599;
}

.time {
    position: absolute;
    top: 22px;
    transform: translateX(-50%);
    font-family: $font-mono;
    font-size: 13px;
    line-height: 1.32;
    color: #ffffff8c;

    @include phone {
        display: none;
        top: 18px;
        font-size: 12px;
    }
}

.first {
    transform: none;
}

.now {
    color: $session;
}

.first,
.now {
    @include phone {
        display: block;
    }
}

.marker {
    position: absolute;
    top: calc(var(--line) - 8px);
    left: calc(var(--at) - 8px);
    width: 16px;
    height: 16px;
    border-radius: 50%;
    background: $session;

    @include phone {
        top: calc(var(--line) - 7px);
        left: calc(var(--at) - 7px);
        width: 14px;
        height: 14px;
    }
}

.stem {
    position: absolute;
    bottom: calc(100% - var(--line) + 8px);
    left: var(--at);
    width: 1px;
    height: 54px;
    transform-origin: bottom;
    background: #f2c27566;

    @include phone {
        height: 43px;
    }
}

.pill {
    position: absolute;
    top: 108px;
    left: var(--at);
    transform: translateX(-50%);
    font-size: 40px;

    @include phone {
        left: 50%;
        // 40 px as designed for 390; smaller phones get a smaller pill, still standing on its stem.
        top: calc(var(--line) - 50px - 3.25em);
        font-size: min(40px, 10.2vw);
    }
}

.caption {
    position: absolute;
    top: calc(var(--line) - 34px);
    left: var(--start);
    font-size: 14px;
    line-height: 1.25;
    color: $text-faint;

    @include phone {
        top: calc(var(--line) - 30px);
        font-size: 13px;
    }
}

// The time that passes out of sight, then the moment the pill shows up, then the time that is seen.
$counting: 1500ms;

@include motion {
    [data-draw='waiting'] {
        .hidden,
        .shown {
            transform: scaleX(0);
        }

        .marker {
            transform: scale(0);
        }

        .stem {
            transform: scaleY(0);
        }

        .pill > * {
            opacity: 0;
            transform: translateY(0.4em) scale(0.96);
        }
    }

    [data-draw='revealed'] {
        .hidden {
            transition: transform $counting cubic-bezier(0.4, 0, 0.6, 1);
        }

        .marker {
            transition: transform 260ms ease-out ($counting - 80ms);
        }

        .stem {
            transition: transform 220ms ease-out ($counting + 120ms);
        }

        .pill > * {
            transition:
                opacity 380ms ease ($counting + 260ms),
                transform 520ms cubic-bezier(0.2, 0.8, 0.2, 1) ($counting + 260ms);
        }

        .shown {
            transition: transform 900ms cubic-bezier(0.3, 0, 0.4, 1) ($counting + 420ms);
        }
    }
}
</style>
