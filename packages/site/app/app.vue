<script setup lang="ts">
import { ref, useTemplateRef } from 'vue';

import { useHead, useRuntimeConfig } from '#imports';

import monoFont from '@fontsource-variable/jetbrains-mono/files/jetbrains-mono-latin-wght-normal.woff2?url';
import textFont from '@fontsource-variable/inter/files/inter-latin-wght-normal.woff2?url';

import socialPreview from '../../../docs/images/social-preview.png?url';
import icon from '../../../icon.png?url';
import { siteUrl } from './content/links';
import { useInView } from './motion/useInView';
import DaySection from './sections/DaySection.vue';
import HeroSection from './sections/HeroSection.vue';
import HistorySection from './sections/HistorySection.vue';
import InstallSection from './sections/InstallSection.vue';
import PomodoroSection from './sections/PomodoroSection.vue';
import PrivateSection from './sections/PrivateSection.vue';
import SettingsSection from './sections/SettingsSection.vue';
import SiteFooter from './sections/SiteFooter.vue';
import SiteNav from './sections/SiteNav.vue';
import ThresholdSection from './sections/ThresholdSection.vue';
import VisitorPill from './visitor/VisitorPill.vue';

const downloadUrl = useRuntimeConfig().public.download.url;

const hero = useTemplateRef<HTMLElement>('hero');
const heroInView = useInView(hero);
const sceneInView = ref(true);

const title = 'Elapse: be mindful of your time at the desk';
const description =
    'A free, open source Mac app that quietly counts how long you’ve been working without a real break, and shows it only once it’s been too long. No tracking.';
// Link previews need an absolute address.
const preview = new URL(socialPreview, siteUrl).href;

// Written into the prerendered page once. In the browser the assets' addresses come out absolute, so the same tags
// would be added a second time and both fonts downloaded twice.
if (import.meta.server) {
    useHead({
        title,
        htmlAttrs: { lang: 'en' },
        link: [
            { rel: 'canonical', href: siteUrl },
            { rel: 'icon', type: 'image/png', href: icon },
            // Both are on the first screen; without this the browser learns of them only from the styles.
            ...[textFont, monoFont].map(href => ({
                rel: 'preload' as const,
                as: 'font' as const,
                type: 'font/woff2' as const,
                crossorigin: 'anonymous' as const,
                href,
            })),
        ],
        meta: [
            { name: 'description', content: description },
            { name: 'theme-color', content: '#000000' },
            { property: 'og:type', content: 'website' },
            { property: 'og:url', content: siteUrl },
            { property: 'og:title', content: title },
            { property: 'og:description', content: description },
            { property: 'og:image', content: preview },
            { property: 'og:image:width', content: '1280' },
            { property: 'og:image:height', content: '640' },
            { name: 'twitter:card', content: 'summary_large_image' },
        ],
    });
}
</script>

<template>
    <div>
        <SiteNav :download-url :past-hero="!heroInView" />
        <main>
            <div ref="hero">
                <HeroSection :download-url @scene-in-view="sceneInView = $event" />
            </div>
            <PomodoroSection />
            <ThresholdSection />
            <DaySection />
            <HistorySection />
            <SettingsSection />
            <PrivateSection />
            <InstallSection :download-url />
        </main>
        <SiteFooter />
        <VisitorPill :scene-in-view />
    </div>
</template>
