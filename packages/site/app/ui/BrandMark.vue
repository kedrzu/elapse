<script setup lang="ts">
import Picture from '@nzyme/vite-img/Picture.vue';

import icon from '../../../../icon.png?size=26x26&img';
</script>

<template>
    <span :class="css.root">
        <Picture :image="icon" alt="" loading="eager" :class="css.icon" />
        Elapse
    </span>
</template>

<style lang="scss" module="css">
.root {
    display: inline-flex;
    align-items: center;
    gap: 10px;
    font-size: 15px;
    font-weight: 600;
    color: $text;
}

.icon {
    width: var(--mark, 26px);
    height: var(--mark, 26px);
    border-radius: 23%;
}
</style>
