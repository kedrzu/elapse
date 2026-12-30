<script setup lang="ts">
defineProps<{ title: string }>();
</script>

<template>
    <div :class="css.root">
        <h2 :class="css.title">{{ title }}</h2>
        <p v-if="$slots.default" :class="css.body"><slot /></p>
    </div>
</template>

<style lang="scss" module="css">
.root {
    @include reveal;
}

.title {
    font-size: 48px;
    font-weight: 600;
    line-height: 1.05;
    letter-spacing: -1.6px;
    text-wrap: balance;

    @include phone {
        font-size: 34px;
        line-height: 1.08;
        letter-spacing: -1px;
    }
}

.body {
    margin-top: 20px;
    font-size: 18px;
    line-height: 1.55;
    color: $text-body;

    @include phone {
        margin-top: 24px;
        font-size: 16px;
        line-height: 1.5;
    }
}
</style>
