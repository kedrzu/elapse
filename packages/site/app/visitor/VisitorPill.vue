<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref } from 'vue';

import ElapsePill from '../pill/ElapsePill.vue';
import type { PillColumn } from '../pill/ElapsePill.vue';
import { formatClock } from '../pill/formatTime';
import LineIcon from '../ui/LineIcon.vue';
import { nextVisitorClock, startVisitorClock, visitorPill } from './visitorClock';
import type { VisitorClock, VisitorEvent } from './visitorClock';

/**
 * The visitor's own time on this page, counted by the app's rules. Kept in this component and nowhere else: nothing is
 * stored or sent.
 */
const { sceneInView } = defineProps<{
    /** The hero's pill is on screen; two pills at once would be one too many. */
    sceneInView: boolean;
}>();

/** Room beside the text, and a mouse or a trackpad: on a phone it would cover what it interrupts. */
const roomy = '(min-width: 1024px) and (pointer: fine)';
const inputs = ['scroll', 'pointermove', 'pointerdown', 'keydown', 'touchstart'] as const;

const clock = ref<VisitorClock>();
const hasRoom = ref(false);
const closed = ref(false);

const shown = computed(() =>
    clock.value && hasRoom.value && !closed.value && !sceneInView ? visitorPill(clock.value) : undefined,
);

const main = computed<PillColumn>(() => ({
    label: { work: 'THIS PAGE', paused: 'PAUSED', break: 'BREAK' }[shown.value?.state ?? 'work'],
    value: formatClock((shown.value?.main ?? 0) / 1000),
}));

const sides = computed<PillColumn[]>(() => [
    {
        label: 'THIS PAGE',
        value: formatClock((shown.value?.counted ?? 0) / 1000),
        folded: shown.value?.state === 'work',
    },
]);

const page = new AbortController();
let ticking: ReturnType<typeof setInterval> | undefined;

onMounted(() => {
    clock.value = startVisitorClock(Date.now(), document.hidden);
    ticking = setInterval(() => happen('tick'), 250);

    const options = { passive: true, signal: page.signal };
    for (const input of inputs) {
        window.addEventListener(input, () => happen('input'), options);
    }
    document.addEventListener('visibilitychange', () => happen(document.hidden ? 'hide' : 'show'), options);

    const room = window.matchMedia(roomy);
    hasRoom.value = room.matches;
    room.addEventListener('change', () => (hasRoom.value = room.matches), options);
});

onBeforeUnmount(stop);

function happen(event: VisitorEvent) {
    clock.value = clock.value && nextVisitorClock(clock.value, event, Date.now());
}

/** For good: only a reload brings it back. */
function close() {
    closed.value = true;
    stop();
}

function stop() {
    page.abort();
    clearInterval(ticking);
}
</script>

<template>
    <Transition
        :enter-active-class="css.moving"
        :leave-active-class="css.moving"
        :enter-from-class="css.gone"
        :leave-to-class="css.gone"
    >
        <aside v-if="shown" aria-label="Your time on this page" :class="css.root">
            <p id="visitor-note" :class="css.note">Counted in this tab. Nothing is saved or sent.</p>
            <div role="timer" aria-label="Time on this page">
                <ElapsePill readable :state="shown.state" :main :sides />
            </div>
            <button
                type="button"
                aria-label="Close the timer"
                aria-describedby="visitor-note"
                :class="css.close"
                @click="close"
            >
                <LineIcon name="x" />
            </button>
        </aside>
    </Transition>
</template>

<style lang="scss" module="css">
.root {
    position: fixed;
    z-index: 3;
    right: 24px;
    bottom: 24px;
    font-size: 20px;
}

.moving {
    transition:
        opacity 380ms ease,
        transform 380ms cubic-bezier(0.2, 0.8, 0.2, 1);
}

.gone {
    opacity: 0;

    @include motion {
        transform: translateY(12px);
    }
}

// The way out and the promise show when the visitor turns to the pill.
.note,
.close {
    opacity: 0;
    transition: opacity 160ms ease;

    .root:hover &,
    .root:focus-within & {
        opacity: 1;
    }
}

.note {
    position: absolute;
    top: 50%;
    right: calc(100% + 12px);
    padding: 8px 12px;
    transform: translateY(-50%);
    border: 1px solid $hairline;
    border-radius: 8px;
    background: $glass;
    font-size: 13px;
    line-height: 1.25;
    color: #ffffffd9;
    white-space: nowrap;
    pointer-events: none;
}

.close {
    @include focus-ring;

    position: absolute;
    top: -10px;
    right: -12px;
    display: grid;
    place-items: center;
    width: 24px;
    height: 24px;
    padding: 0;
    border: 1px solid #ffffff33;
    border-radius: 50%;
    background: #3a3a3e;
    font-size: 13px;

    &:hover {
        background: #55555a;
    }
}
</style>
