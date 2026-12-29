<script setup lang="ts">
import { useTemplateRef } from 'vue';

import { homebrewCommands } from '../content/homebrew';
import { releasesUrl } from '../content/links';
import { useReveal } from '../motion/useReveal';
import ActionLink from '../ui/ActionLink.vue';
import CopyButton from '../ui/CopyButton.vue';

defineProps<{ downloadUrl: string }>();

const section = useTemplateRef<HTMLElement>('section');
const reveal = useReveal(section);
</script>

<template>
    <section id="install" ref="section" :data-reveal="reveal" :class="css.root">
        <div :class="css.heading">
            <h2>Install.</h2>
            <p>Elapse needs macOS 26 (Tahoe) or later.</p>
        </div>
        <div :class="css.ways">
            <div :class="css.way">
                <h3 :class="css.kicker">Download</h3>
                <ActionLink kind="primary" icon="download" :href="downloadUrl" :class="css.download">
                    Download for Mac
                </ActionLink>
                <p :class="css.note">Unzip it and move Elapse.app to Applications before you open it.</p>
                <ActionLink kind="quiet" :href="releasesUrl" :class="css.releases">All releases</ActionLink>
            </div>
            <div id="homebrew" :class="css.way">
                <h3 :class="css.kicker">Homebrew</h3>
                <div :class="css.terminal">
                    <div :class="css.bar">
                        <span>Terminal</span>
                        <CopyButton :text="homebrewCommands" what="the Homebrew commands" />
                    </div>
                    <pre :class="css.commands"><code data-homebrew>{{ homebrewCommands }}</code></pre>
                </div>
            </div>
        </div>
        <div :class="css.first">
            <h3>First launch</h3>
            <p>Elapse opens Settings. Turn on Launch at login there and it counts every day from then on.</p>
        </div>
    </section>
</template>

<style lang="scss" module="css">
.root {
    @include gutter;

    padding-block: 160px 200px;
    background: linear-gradient(
        #151a2a,
        #1d2236 25%,
        #2c2e46 50%,
        #433a57 68%,
        #5e4761 82%,
        #7a5261 93%,
        #865861
    );

    @include phone {
        padding-block: 96px 120px;
    }
}

.heading {
    @include reveal;

    text-align: center;

    h2 {
        font-size: 96px;
        font-weight: 600;
        line-height: 1;
        letter-spacing: -4px;
    }

    p {
        margin-top: 20px;
        font-size: 18px;
        line-height: 1.21;
        color: $text-body;
    }

    @include phone {
        text-align: left;

        h2 {
            font-size: 56px;
            line-height: 1.08;
            letter-spacing: -1px;
        }

        p {
            margin-top: 24px;
            font-size: 16px;
            line-height: 1.5;
        }
    }
}

.ways {
    @include reveal(80ms);

    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: 24px;
    max-width: 1080px;
    margin: 64px auto 0;

    @include compact {
        grid-template-columns: minmax(0, 1fr);
    }

    @include phone {
        margin-top: 24px;
    }
}

.way {
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    gap: 20px;
    padding: 32px;
    border: 1px solid $hairline;
    border-radius: 20px;
    background: #ffffff08;
    // Clear of the bar when a link leads here.
    scroll-margin-top: 96px;

    @include phone {
        gap: 24px;
        padding: 0;
        border: 0;
        background: none;
    }
}

.kicker {
    font-size: 14px;
    font-weight: 600;
    line-height: 1.21;
    color: $text-body;

    // The button and the terminal say it on their own there.
    @include phone {
        @include visually-hidden;
    }
}

.download {
    @include phone {
        width: 100%;
    }
}

.note {
    font-size: 15px;
    line-height: 1.5;
    color: $text-body;
}

.releases {
    height: 24px;
}

.terminal {
    width: 100%;
    overflow: hidden;
    border: 1px solid $hairline;
    border-radius: 14px;
    background: #0e0e11;
}

.bar {
    display: flex;
    align-items: center;
    justify-content: space-between;
    min-height: 53px;
    padding: 10px 10px 10px 18px;
    border-bottom: 1px solid $hairline;
    font-size: 13px;
    font-weight: 500;
    color: #ffffff94;
}

.commands {
    padding: 13px 18px 15px;
    font-family: $font-mono;
    font-size: 14px;
    line-height: 2.05;
    color: #ffffffe6;
    white-space: pre-wrap;
    overflow-wrap: anywhere;

    code {
        font: inherit;
        font-variant-ligatures: none;
    }

    @include phone {
        font-size: 12px;
        line-height: 2.16;
    }
}

.first {
    @include reveal(160ms);

    max-width: 640px;
    margin: 80px auto 0;
    text-align: center;

    h3 {
        font-size: 14px;
        font-weight: 600;
        line-height: 1.21;
        color: #ffffffcc;
    }

    p {
        margin-top: 8px;
        font-size: 22px;
        line-height: 1.45;
        letter-spacing: -0.3px;
    }

    @include phone {
        margin-top: 24px;
        text-align: left;

        p {
            margin-top: 24px;
            font-size: 19px;
            line-height: 1.4;
            letter-spacing: 0;
        }
    }
}
</style>
