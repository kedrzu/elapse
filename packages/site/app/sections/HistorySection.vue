<script setup lang="ts">
import { useTemplateRef } from 'vue';

import Picture from '@nzyme/vite-img/Picture.vue';

import history from '../../../../docs/images/history-window.png?sizes=(max-width: 720px) 1280px, (max-width: 1376px) calc(100vw - 96px), 1280px&img';
import { useReveal } from '../motion/useReveal';
import SectionHeading from '../ui/SectionHeading.vue';

const section = useTemplateRef<HTMLElement>('section');
const reveal = useReveal(section);
</script>

<template>
    <section id="your-day" ref="section" :data-reveal="reveal" :class="css.root">
        <SectionHeading title="Your day at a glance." :class="css.heading">
            History shows every session and break of the day, and how your week and month added up.
        </SectionHeading>
        <div :class="css.frame">
            <Picture
                :image="history"
                alt="The History window: a day's sessions on a timeline, a month calendar, the week's bars and the list of sessions with breaks between them"
                :class="css.picture"
            />
        </div>
    </section>
</template>

<style lang="scss" module="css">
.root {
    padding: 136px 48px;
    background: linear-gradient(#06070a, #0a0d15);

    @include phone {
        padding: 80px $gutter-phone;
    }
}

.heading {
    max-width: 900px;
    margin-inline: auto;
    text-align: center;

    @include phone {
        text-align: left;
    }
}

.frame {
    @include reveal(80ms);

    position: relative;
    max-width: 1280px;
    margin: 64px auto 0;
    overflow: hidden;
    border-radius: 20px;
    box-shadow: 0 40px 100px #00000080;

    &::after {
        content: '';
        position: absolute;
        inset: 0;
        border: 1px solid $hairline;
        border-radius: inherit;
    }

    // A phone gets the day and the start of the month at a readable size, not the whole window.
    @include phone {
        height: 420px;
        margin-top: 24px;
    }
}

.picture {
    aspect-ratio: 1280 / 895;

    @include phone {
        position: absolute;
        top: -70px;
        left: -300px;
        width: 1280px;
    }
}
</style>
