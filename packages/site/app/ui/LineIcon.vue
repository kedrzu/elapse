<script lang="ts">
/** The Lucide icons (ISC) the design uses, as 24 × 24 outlines. */
const icons = {
    'arrow-right': 'M5 12h14M12 5l7 7-7 7',
    check: 'M20 6 9 17l-5-5',
    copy: 'M10 8h10a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H10a2 2 0 0 1-2-2V10a2 2 0 0 1 2-2zM4 16a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2',
    download: 'M12 15V3M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4M7 10l5 5 5-5',
    github: 'M15 22v-4a4.8 4.8 0 0 0-1-3.5c3 0 6-2 6-5.5.08-1.25-.27-2.48-1-3.5.28-1.15.28-2.35 0-3.5 0 0-1 0-3 1.5-2.64-.5-5.36-.5-8 0C6 2 5 2 5 2c-.3 1.15-.3 2.35 0 3.5A5.403 5.403 0 0 0 4 9c0 3.5 3 5.5 6 5.5-.39.49-.68 1.05-.85 1.65-.17.6-.22 1.23-.15 1.85v4M9 18c-4.51 2-5-2-7-2',
    x: 'M18 6 6 18M6 6l12 12',
};

export type IconName = keyof typeof icons;
</script>

<script setup lang="ts">
defineProps<{ name: IconName }>();
</script>

<template>
    <svg viewBox="0 0 24 24" aria-hidden="true" :class="css.root"><path :d="icons[name]" /></svg>
</template>

<style lang="scss" module="css">
.root {
    flex: none;
    width: 1em;
    height: 1em;
    fill: none;
    stroke: currentColor;
    stroke-width: 2;
    stroke-linecap: round;
    stroke-linejoin: round;
}
</style>
