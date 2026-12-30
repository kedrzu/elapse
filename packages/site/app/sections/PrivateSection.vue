<script setup lang="ts">
import { useTemplateRef } from 'vue';

import { repositoryUrl } from '../content/links';
import { useReveal } from '../motion/useReveal';
import ActionLink from '../ui/ActionLink.vue';
import SectionHeading from '../ui/SectionHeading.vue';

const promises = [
    { title: 'Free, under the MIT License.', body: 'The source is on GitHub.' },
    { title: 'No account.', body: 'Nothing to sign up for or sign in to.' },
    { title: 'No permissions to grant.', body: 'No key logging and no screenshots either.' },
    { title: 'No analytics.', body: 'The only network traffic is checking for and downloading updates from GitHub.' },
    {
        title: 'Notarized by Apple.',
        body: 'Every release is signed and notarized. Updates install themselves during a break, never in the middle of your work.',
    },
];

const section = useTemplateRef<HTMLElement>('section');
const reveal = useReveal(section);
</script>

<template>
    <section id="privacy" ref="section" :data-reveal="reveal" :class="css.root">
        <SectionHeading title="Free, private, open source." :class="css.heading">
            Everything stays on your Mac.
        </SectionHeading>
        <ul :class="css.promises">
            <li v-for="promise in promises" :key="promise.title">
                <h3>{{ promise.title }}</h3>
                <p>{{ promise.body }}</p>
            </li>
        </ul>
        <ActionLink kind="github" icon="github" :href="repositoryUrl" :class="css.star">Star on GitHub</ActionLink>
    </section>
</template>

<style lang="scss" module="css">
.root {
    @include gutter;

    display: grid;
    grid-template:
        'heading star' auto
        'promises promises' auto / 1fr auto;
    row-gap: 56px;
    padding-block: 136px;
    background: linear-gradient(#0f1320, #151a2a);

    @include phone {
        grid-template:
            'heading' auto
            'promises' auto
            'star' auto / 1fr;
        row-gap: 24px;
        padding-block: 80px;
    }
}

.heading {
    grid-area: heading;
}

.star {
    grid-area: star;
    align-self: end;
}

.promises {
    @include reveal(80ms);

    grid-area: promises;
    padding: 0;
    list-style: none;

    li {
        display: grid;
        grid-template-columns: 640fr 520fr;
        align-items: center;
        gap: 40px;
        padding-block: 28px;
        border-top: 1px solid $hairline;
    }

    h3 {
        font-size: 40px;
        font-weight: 600;
        line-height: 1.21;
        letter-spacing: -1.2px;
    }

    p {
        font-size: 16px;
        line-height: 1.5;
        color: $text-note;
    }

    @include compact {
        h3 {
            font-size: 32px;
        }
    }

    @include phone {
        li {
            display: block;
            padding-block: 18px;
        }

        h3 {
            font-size: 24px;
            line-height: 1.08;
            letter-spacing: -0.6px;
        }

        p {
            margin-top: 6px;
            font-size: 15px;
        }
    }
}
</style>
