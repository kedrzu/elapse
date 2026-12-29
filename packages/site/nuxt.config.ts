import { defineNuxtConfig } from 'nuxt/config';

import { pageTitle } from './app/content/page';
import { readDownload } from './release/readDownload';

export default defineNuxtConfig({
    compatibilityDate: '2025-12-29',

    modules: ['@nzyme/vite-img/nuxt'],

    // Everything is imported by hand, so a file shows where each name comes from.
    imports: { autoImport: false },
    components: false,

    app: {
        // Served as a project site: https://kedrzu.github.io/elapse/.
        baseURL: '/elapse/',
        // Here and not in app.vue, so that `404.html`, a shell rendered without the app, has them too.
        head: { title: pageTitle, htmlAttrs: { lang: 'en' } },
    },

    css: ['~/styles/global.scss'],

    runtimeConfig: {
        public: { download: readDownload() },
    },

    // One prerendered page: nothing to check for a newer build of, and no payload another page would fetch.
    experimental: { appManifest: false, payloadExtraction: false },

    nitro: {
        // A page that fails to render fails the build instead of going missing from the output.
        prerender: { failOnError: true },
    },

    typescript: {
        strict: true,
        nodeTsConfig: {
            compilerOptions: { types: ['bun'] },
            include: ['../release/**/*', '../e2e/**/*', '../playwright.config.ts'],
        },
    },

    vite: {
        server: {
            watch: {
                // `@nzyme/vite-img` refreshes the mtime of a cached variant on every hit. Vite 8 takes that for an
                // edit and hot-updates the importer, which hits the cache again: an endless loop.
                ignored: ['**/.cache/nzyme-img/**'],
            },
        },
        css: {
            preprocessorOptions: {
                scss: { additionalData: '@use "~/styles/tokens" as *;\n' },
            },
        },
    },

    telemetry: false,
});
