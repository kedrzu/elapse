<script setup lang="ts">
import LineIcon from './LineIcon.vue';
import type { IconName } from './LineIcon.vue';

const { kind } = defineProps<{
    href: string;
    /** `primary` and `github` are buttons, `quiet` is a line of text with an arrow after it. */
    kind: 'primary' | 'github' | 'quiet';
    icon?: IconName;
}>();
</script>

<template>
    <a :href :class="[css.root, css[kind]]">
        <LineIcon v-if="icon" :name="icon" :class="css.icon" />
        <slot />
        <LineIcon v-if="kind === 'quiet'" name="arrow-right" :class="css.arrow" />
    </a>
</template>

<style lang="scss" module="css">
.root {
    @include focus-ring;

    display: inline-flex;
    align-items: center;
    justify-content: center;
    height: 48px;
    border-radius: 12px;
    font-size: 16px;
    font-weight: 500;
    white-space: nowrap;
}

.icon {
    margin-right: 10px;
    font-size: 18px;
}

.arrow {
    margin-left: 6px;
    font-size: 16px;

    @include motion {
        transition: transform 160ms ease;
    }

    .root:hover & {
        transform: translateX(2px);
    }
}

.primary {
    padding-inline: 22px;
    background: $light;
    color: $ink;
    font-weight: 600;

    &:hover {
        background: #fff;
    }
}

.github {
    padding-inline: 20px;
    border: 1px solid #ffffff2e;
    background: $control;

    &:hover {
        border-color: #ffffff52;
        background: #ffffff1f;
    }
}

.quiet {
    padding-inline: 4px;
    color: #ffffffc7;

    &:hover {
        color: $text;
    }
}
</style>
