<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref } from 'vue';

import LineIcon from './LineIcon.vue';

const { text } = defineProps<{
    text: string;
    /** What is copied, for a screen reader: "Copy" alone does not say. */
    what: string;
}>();

// Without JavaScript it could not copy, so it is not there.
const mounted = ref(false);
const copied = ref(false);
let reset: ReturnType<typeof setTimeout> | undefined;

onMounted(() => (mounted.value = true));
onBeforeUnmount(() => clearTimeout(reset));

async function copy() {
    await navigator.clipboard.writeText(text);
    copied.value = true;
    clearTimeout(reset);
    reset = setTimeout(() => (copied.value = false), 2000);
}
</script>

<template>
    <button v-if="mounted" type="button" :class="[css.root, { [css.copied!]: copied }]" @click="copy">
        <LineIcon :name="copied ? 'check' : 'copy'" :class="css.icon" />
        <span aria-live="polite">{{ copied ? 'Copied' : 'Copy' }}</span>
        <span :class="css.what">{{ what }}</span>
    </button>
</template>

<style lang="scss" module="css">
.root {
    @include focus-ring;

    display: inline-flex;
    align-items: center;
    gap: 6px;
    height: 32px;
    padding: 0 10px;
    border: 1px solid $control-stroke;
    border-radius: 8px;
    background: $control;
    color: #ffffffc7;
    font-size: 13px;
    font-weight: 500;

    &:hover {
        background: #ffffff1f;
        color: $text;
    }
}

.copied {
    color: $text;
}

.icon {
    font-size: 14px;
}

.what {
    @include visually-hidden;
}
</style>
