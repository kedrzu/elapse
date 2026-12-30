/**
 * Whether the visitor asked for less motion. Reads `window`, so only in `onMounted` or later, never while the page is
 * prerendered.
 */
export function prefersReducedMotion(): boolean {
    return window.matchMedia('(prefers-reduced-motion: reduce)').matches;
}
