import { onBeforeUnmount, onMounted, ref, toValue } from 'vue';
import type { MaybeRefOrGetter, Ref } from 'vue';

/** Whether any part of the element is in the viewport. True until mounted, for elements at the top of the page. */
export function useInView(element: MaybeRefOrGetter<HTMLElement | null>): Readonly<Ref<boolean>> {
    const inView = ref(true);
    let observer: IntersectionObserver | undefined;

    onMounted(() => {
        const target = toValue(element);
        if (!target) {
            return;
        }

        observer = new IntersectionObserver(entries => {
            inView.value = entries.at(-1)!.isIntersecting;
        });
        observer.observe(target);
    });

    onBeforeUnmount(() => observer?.disconnect());

    return inView;
}
