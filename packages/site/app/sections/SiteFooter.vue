<script setup lang="ts">
import { howItWorksUrl, issuesUrl, licenseUrl, releasesUrl, repositoryUrl } from '../content/links';
import BrandMark from '../ui/BrandMark.vue';

const links = [
    { href: repositoryUrl, label: 'GitHub' },
    { href: releasesUrl, label: 'Releases' },
    { href: howItWorksUrl, label: 'How Elapse works' },
    { href: issuesUrl, label: 'Issues' },
    { href: licenseUrl, label: 'MIT License' },
];
</script>

<template>
    <footer :class="css.root">
        <BrandMark />
        <nav aria-label="More about Elapse" :class="css.links">
            <a v-for="{ href, label } in links" :key="href" :href>{{ label }}</a>
        </nav>
    </footer>
</template>

<style lang="scss" module="css">
.root {
    @include gutter;

    --mark: 22px;

    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 20px;
    padding-block: 37px;
    background: linear-gradient(#865861, #9a6260);

    @include phone {
        flex-direction: column;
        align-items: flex-start;
        padding-block: 32px 40px;
    }
}

.links {
    display: flex;
    flex-wrap: wrap;
    gap: 8px 32px;
    font-size: 14px;

    a {
        @include focus-ring;

        display: inline-flex;
        align-items: center;
        min-height: 24px;
        border-radius: 4px;

        &:hover {
            text-decoration: underline;
            text-underline-offset: 4px;
        }
    }

    @include phone {
        gap: 12px 24px;
    }
}
</style>
