<script setup lang="ts">
import { useTemplateRef } from 'vue';

import Picture from '@nzyme/vite-img/Picture.vue';

import settings from '../../../../docs/images/settings-window.png?sizes=1280px&img';
import { useReveal } from '../motion/useReveal';
import ElapsePill from '../pill/ElapsePill.vue';
import SectionHeading from '../ui/SectionHeading.vue';

const facts = [
    { title: 'When the pill appears', body: 'After 45 minutes by default, or as long as you choose.' },
    { title: 'When a break starts', body: 'After five minutes away by default.' },
    { title: 'How big the pill is', body: 'The pill’s size, from Settings, with a live preview.' },
    { title: 'Which apps don’t count', body: 'Like a video player: while one is open, nothing counts as work.' },
];

/** Text sizes the app's own pill can be set to, in pixels. */
const sizes = [14, 20, 28];

const section = useTemplateRef<HTMLElement>('section');
const reveal = useReveal(section);
</script>

<template>
    <section ref="section" :data-reveal="reveal" :class="css.root">
        <SectionHeading title="Tuned to how you work." :class="css.heading">
            Settings has everything Elapse lets you change. The defaults can stay as they are.
        </SectionHeading>
        <div role="img" aria-label="The pill at three sizes, small to large" :class="css.sizes">
            <ElapsePill
                v-for="size in sizes"
                :key="size"
                aria-hidden="true"
                state="work"
                :main="{ label: 'WORK', value: '52:13' }"
                :sides="[{ label: 'TODAY', value: '1h 40m' }]"
                :style="{ fontSize: `${size}px` }"
            />
        </div>
        <ul :class="css.facts">
            <li v-for="fact in facts" :key="fact.title">
                <h3>{{ fact.title }}</h3>
                <p>{{ fact.body }}</p>
            </li>
        </ul>
        <div :class="css.window">
            <Picture
                :image="settings"
                alt="The Settings window: the time thresholds, a preview of the pill, appearance, general options and the apps that don't count as work"
                :class="css.picture"
            />
        </div>
    </section>
</template>

<style lang="scss" module="css">
.root {
    @include gutter;

    display: grid;
    grid-template:
        'heading window' auto
        'facts window' auto / 400px minmax(0, 1fr);
    align-content: center;
    column-gap: 64px;
    row-gap: 48px;
    padding-block: 160px;
    // The window runs off the page's right edge.
    padding-right: 0;
    background: linear-gradient(#0a0d15, #0f1320);

    @include compact {
        grid-template:
            'heading' auto
            'facts' auto
            'window' auto / minmax(0, 1fr);
    }

    @include phone {
        grid-template:
            'heading' auto
            'sizes' auto
            'facts' auto / minmax(0, 1fr);
        row-gap: 24px;
        padding: 80px $gutter-phone;
    }
}

.heading {
    grid-area: heading;
    align-self: end;

    @include phone {
        p {
            display: none;
        }
    }
}

.sizes {
    display: none;

    @include phone {
        @include reveal(80ms);

        display: flex;
        flex-direction: column;
        grid-area: sizes;
        align-items: center;
        gap: 28px;
        padding-block: 44px;
        border-radius: 16px;
        background: linear-gradient(#2a2e45, #3e3a58 45%, #6a4a60 80%, #8a5660);
    }
}

.facts {
    @include reveal(80ms);

    grid-area: facts;
    padding: 0;
    list-style: none;

    li {
        padding: 18px 0 22px;
        border-top: 1px solid $hairline;
    }

    h3 {
        font-size: 16px;
        font-weight: 600;
        line-height: 1.2;
    }

    p {
        margin-top: 6px;
        font-size: 15px;
        line-height: 1.5;
        color: $text-note;
    }

    @include compact {
        max-width: 640px;
    }

    @include phone {
        li {
            padding: 14px 0;
        }

        h3 {
            font-size: 15px;
        }

        p {
            margin-top: 4px;
        }
    }
}

.window {
    @include reveal(160ms);

    position: relative;
    grid-area: window;
    max-width: 1280px;
    overflow: hidden;
    border-radius: 20px 0 0 20px;

    &::after {
        content: '';
        position: absolute;
        inset: 0;
        border: 1px solid $hairline;
        border-right: 0;
        border-radius: inherit;
    }

    // Wide enough for the whole window, which then has its right corners back.
    @media (min-width: 2288px) {
        border-radius: 20px;
    }

    @include phone {
        display: none;
    }
}

.picture {
    width: 1280px;
    aspect-ratio: 1280 / 1032;
}
</style>
