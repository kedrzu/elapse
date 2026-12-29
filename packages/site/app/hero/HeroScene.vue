<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref, useTemplateRef, watch } from 'vue';

import { prefersReducedMotion } from '../motion/prefersReducedMotion';
import { useInView } from '../motion/useInView';
import ElapsePill from '../pill/ElapsePill.vue';
import type { PillColumn } from '../pill/ElapsePill.vue';
import { formatClock, formatTotal } from '../pill/formatTime';
import { heroStateAt } from './heroScript';

/**
 * The pill under the notch, living through one afternoon in half a minute. Prerendered as a still; it plays from that
 * still after mount, unless the visitor asked for less motion.
 */
const emit = defineEmits<{ inView: [inView: boolean] }>();

const root = useTemplateRef<HTMLElement>('root');
const inView = useInView(root);
const canPlay = ref(false);
const playing = ref(true);
const elapsed = ref(0);

const state = computed(() => heroStateAt(elapsed.value));

const main = computed<PillColumn>(() => ({
    label: { work: 'WORK', paused: 'PAUSED', break: 'BREAK' }[state.value.pill],
    value: formatClock(state.value.main),
}));

const sides = computed<PillColumn[]>(() => [
    { label: 'WORK', value: formatClock(state.value.session), folded: state.value.pill === 'work' },
    { label: 'TODAY', value: formatTotal(state.value.today), foldedOnPhone: true },
]);

let frame = 0;
let previous = 0;

onMounted(() => {
    canPlay.value = !prefersReducedMotion();
});

watch(
    () => canPlay.value && playing.value && inView.value,
    runs => (runs ? start() : cancelAnimationFrame(frame)),
);
watch(inView, value => emit('inView', value));

onBeforeUnmount(() => cancelAnimationFrame(frame));

function start() {
    previous = performance.now();
    frame = requestAnimationFrame(tick);
}

function tick(now: number) {
    // A frame that comes late (a hidden tab, a busy machine) moves the scene on a little, not by all the time missed.
    elapsed.value += Math.min(Math.max(now - previous, 0), 100);
    previous = now;
    frame = requestAnimationFrame(tick);
}
</script>

<template>
    <div ref="root" :class="css.root">
        <div
            role="img"
            aria-label="Elapse’s pill under a MacBook’s notch: WORK 52:13, TODAY 1h 40m"
            :class="[css.picture, css[state.pill]]"
        >
            <div aria-hidden="true">
                <div :class="css.light" :style="{ opacity: (0.2 * state.light).toFixed(3) }" />
                <div :class="[css.slot, { [css.away!]: !state.shown }]" data-hero-pill>
                    <ElapsePill :state="state.pill" :main :sides />
                </div>
                <p :key="state.line" :class="css.line" data-hero-line>{{ state.line }}</p>
            </div>
        </div>
        <button
            v-if="canPlay"
            type="button"
            :class="css.control"
            :aria-label="playing ? 'Pause the animation' : 'Play the animation'"
            @click="playing = !playing"
        >
            <svg viewBox="0 0 24 24" aria-hidden="true">
                <path :d="playing ? 'M5 3h5v18H5zM14 3h5v18h-5z' : 'M6 3l15 9-15 9z'" />
            </svg>
        </button>
    </div>
</template>

<style lang="scss" module="css">
.root {
    position: relative;
    height: 312px;

    @include phone {
        height: 264px;
    }
}

.picture {
    --light: #{$session};
}

.paused {
    --light: #{$paused};
}

.break {
    --light: #{$rest};
}

.light {
    position: absolute;
    top: -114px;
    left: 50%;
    width: 1240px;
    height: 580px;
    transform: translateX(-50%);
    background-color: var(--light);
    mask-image: radial-gradient(closest-side, #000, #0009 35%, #0003 65%, transparent);
    transition: background-color 900ms ease;
    pointer-events: none;

    @include phone {
        top: -130px;
        width: 858px;
        height: 720px;
    }
}

.slot {
    position: absolute;
    top: 98px;
    inset-inline: 0;
    display: flex;
    justify-content: center;
    font-size: 45px;

    @include phone {
        top: 112px;
        // 31 px, as designed for 390; smaller phones get a smaller pill.
        font-size: min(31px, 8vw);
    }

    // The pill slips up under the notch, and back out from it.
    > * {
        transition:
            opacity 420ms ease,
            transform 520ms cubic-bezier(0.2, 0.8, 0.2, 1),
            // The pill's own, which this list replaces.
            padding 480ms cubic-bezier(0.45, 0.05, 0.2, 1);
    }
}

.away > * {
    opacity: 0;
    transform: translateY(-0.75em) scale(0.94);
}

.line {
    position: absolute;
    top: 272px;
    inset-inline: 0;
    font-size: 15px;
    line-height: 1.2;
    text-align: center;
    color: #ffffffc9;

    @include motion {
        animation: appear 260ms ease;
    }

    @include phone {
        top: 236px;
        left: $gutter-phone;
        font-size: 14px;
        text-align: left;
    }
}

@keyframes appear {
    from {
        opacity: 0;
    }
}

.control {
    @include focus-ring;

    position: absolute;
    top: 263px;
    // Its right edge on the working pill's, which is 378 px wide.
    left: calc(50% + 189px - 35px);
    display: grid;
    place-items: center;
    width: 35px;
    height: 35px;
    padding: 0;
    border: 1px solid #ffffff24;
    border-radius: 50%;
    background: #ffffff12;
    color: #ffffffd0;

    &:hover {
        border-color: #ffffff3d;
        background: #ffffff1f;
        color: $text;
    }

    svg {
        width: 13px;
        height: 13px;
        fill: currentColor;
    }

    @include phone {
        top: 227px;
        right: $gutter-phone;
        left: auto;
    }
}
</style>
