<script setup lang="ts">
import { repositoryUrl } from '../content/links';
import BrandMark from '../ui/BrandMark.vue';
import LineIcon from '../ui/LineIcon.vue';

/** The Mac's menu bar while the hero is on screen; a plain bar held to the top once it is not. */
defineProps<{ downloadUrl: string; pastHero: boolean }>();

const sections = [
    { href: '#how-it-works', label: 'How it works' },
    { href: '#your-day', label: 'Your day' },
    { href: '#privacy', label: 'Privacy' },
    { href: '#install', label: 'Install' },
];
</script>

<template>
    <header :class="[css.root, { [css.pastHero!]: pastHero }]">
        <nav aria-label="Page" :class="css.links">
            <a href="#top" :class="css.brand"><BrandMark /></a>
            <a v-for="{ href, label } in sections" :key="href" :href :class="css.section">{{ label }}</a>
        </nav>
        <div :class="css.actions">
            <a :href="repositoryUrl" :class="css.star">
                <LineIcon name="github" :class="css.mark" />
                <span>Star on GitHub</span>
            </a>
            <a :href="downloadUrl" :class="css.download">Download</a>
        </div>
    </header>
</template>

<style lang="scss" module="css">
.root {
    position: absolute;
    z-index: 2;
    top: 10px;
    inset-inline: 0;
    display: flex;
    align-items: center;
    justify-content: space-between;
    height: 56px;
    padding-inline: 28px;
    font-size: 14px;
    font-weight: 500;
    color: #ffffffc4;

    @include phone {
        top: 0;
        height: 60px;
        padding-inline: 16px;
        background: #000;
    }
}

.pastHero {
    position: fixed;
    top: 0;
    border-bottom: 1px solid $hairline;
    background: #08080ae6;
    backdrop-filter: blur(20px);

    @include motion {
        animation: arrive 240ms ease;
    }
}

@keyframes arrive {
    from {
        transform: translateY(-100%);
    }
}

.links,
.actions {
    display: flex;
    align-items: center;
    gap: 26px;

    @include phone {
        gap: 16px;
    }
}

.brand,
.section,
.star {
    @include focus-ring;

    display: inline-flex;
    align-items: center;
    gap: 7px;
    min-height: 28px;
    border-radius: 6px;

    &:hover {
        color: $text;
    }
}

// The notch takes the middle of the bar. Rather than slide under it, "Install" goes first, then the other sections;
// Star and Download always stay.
.section {
    @media (max-width: 1160px) {
        &:last-child {
            display: none;
        }
    }

    @include compact {
        display: none;
    }
}

.mark {
    font-size: 16px;
}

@include phone {
    .mark {
        font-size: 22px;
    }

    .star span {
        @include visually-hidden;
    }
}

.download {
    @include focus-ring;

    padding: 8px 16px;
    border-radius: 9px;
    background: $light;
    color: $ink;
    font-weight: 600;

    &:hover {
        background: #fff;
    }
}
</style>
