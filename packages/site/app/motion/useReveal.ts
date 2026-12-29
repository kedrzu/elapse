import { onBeforeUnmount, onMounted, ref, toValue } from 'vue';
import type { MaybeRefOrGetter, Ref } from 'vue';

import { prefersReducedMotion } from './prefersReducedMotion';

/** `waiting` below the viewport, then `revealed`. Missing when there is nothing to reveal. */
export type RevealState = 'waiting' | 'revealed';

/**
 * Reveals an element the first time it scrolls into view, and never again. The prerendered page has no state, so
 * without JavaScript everything is there. After mount only an element still below the viewport waits, so one already in
 * view never blinks; with reduced motion none does.
 *
 * `after` is how much of the viewport's height the element's top must have passed, from the bottom.
 */
export function useReveal(element: MaybeRefOrGetter<HTMLElement | null>, after = 0): Readonly<Ref<RevealState | undefined>> {
    const state = ref<RevealState>();
    let observer: IntersectionObserver | undefined;

    onMounted(() => {
        const target = toValue(element);
        if (!target || prefersReducedMotion() || target.getBoundingClientRect().top < window.innerHeight) {
            return;
        }

        state.value = 'waiting';
        observer = new IntersectionObserver(
            entries => {
                // Scrolled past in one jump (an anchor link, the End key) counts as seen too.
                if (entries.some(entry => entry.isIntersecting || entry.boundingClientRect.top < 0)) {
                    state.value = 'revealed';
                    observer?.disconnect();
                }
            },
            { rootMargin: `0px 0px -${after * 100}% 0px` },
        );
        observer.observe(target);
    });

    onBeforeUnmount(() => observer?.disconnect());

    return state;
}
