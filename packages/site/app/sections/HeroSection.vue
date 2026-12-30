<script setup lang="ts">
import { downloadUrl } from '../content/links';
import HeroScene from '../hero/HeroScene.vue';
import ActionLink from '../ui/ActionLink.vue';

defineEmits<{ sceneInView: [inView: boolean] }>();
</script>

<template>
    <section id="top" :class="css.root">
        <div :class="css.screen">
            <span :class="css.notch" data-notch />
            <HeroScene @in-view="$emit('sceneInView', $event)" />
            <div :class="css.copy">
                <h1 :class="css.title">Be mindful of your time at the desk.</h1>
                <p :class="css.lead">
                    Elapse quietly counts how long you’ve been working without a real break, and shows it only once it’s
                    been too long.
                </p>
                <div :class="css.actions">
                    <ActionLink kind="primary" :href="downloadUrl" :class="css.download">Download for Mac</ActionLink>
                    <ActionLink kind="quiet" href="#homebrew" :class="css.homebrew">or install with Homebrew</ActionLink>
                </div>
                <p :class="css.facts">Free · Open source · No tracking · macOS 26 or later</p>
            </div>
        </div>
    </section>
</template>

<style lang="scss" module="css">
// The page is the Mac's screen: a black bezel over it, the navigation as its menu bar, the notch in the middle.
.root {
    padding-top: 10px;
    background: linear-gradient(#000 40px, #1b1625 40px);

    @include phone {
        padding-top: 0;
    }
}

// One evening, from the dusk of the screen into the page's night.
.screen {
    position: relative;
    height: 918px;
    overflow: hidden;
    border-radius: 16px 16px 0 0;
    background: linear-gradient(
        #1c202c 0,
        #242a3b 150px,
        #343653 338px,
        #4e3f5e 538px,
        #8a5660 728px,
        #704752 752px,
        #593a46 776px,
        #462f3c 799px,
        #372634 823px,
        #2b1f2d 847px,
        #221a29 871px,
        #1d1726 894px,
        #1b1625 918px
    );

    @include phone {
        height: auto;
        min-height: 844px;
        border-radius: 0;
        background: linear-gradient(
            #1c202c 0,
            #242a3b 150px,
            #343653 404px,
            #4e3f5e 604px,
            #8a5660 724px,
            #704752 739px,
            #593a46 754px,
            #462f3c 769px,
            #372634 784px,
            #2b1f2d 799px,
            #221a29 814px,
            #1d1726 829px,
            #1b1625 844px
        );
    }
}

.notch {
    position: absolute;
    z-index: 1;
    top: -1px;
    left: 50%;
    width: 212px;
    height: 40px;
    transform: translateX(-50%);
    border-radius: 0 0 13px 13px;
    background: #000;

    // The bezel curves into the notch on both sides.
    &::before,
    &::after {
        content: '';
        position: absolute;
        top: 1px;
        width: 9px;
        height: 9px;
    }

    &::before {
        right: 100%;
        background: radial-gradient(circle at 0 100%, transparent 8.5px, #000 9px);
    }

    &::after {
        left: 100%;
        background: radial-gradient(circle at 100% 100%, transparent 8.5px, #000 9px);
    }

    @include phone {
        // Below the navigation, which is the bezel here.
        top: 59px;
        width: 118px;
        height: 20px;
        border-radius: 0 0 10px 10px;
    }
}

.copy {
    position: relative;
    padding: 42px 20px 0;
    text-align: center;

    @include phone {
        padding: 42px $gutter-phone 0;
        text-align: left;
    }
}

.title {
    max-width: 900px;
    margin-inline: auto;
    font-size: 72px;
    font-weight: 600;
    line-height: 1.04;
    letter-spacing: -0.045em;
    text-wrap: balance;

    @include phone {
        font-size: 46px;
    }
}

.lead {
    max-width: 600px;
    margin: 22px auto 0;
    font-size: 19px;
    line-height: 1.5;
    color: #ffffffd0;

    @include phone {
        margin-top: 16px;
        font-size: 17px;
    }
}

.actions {
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 24px;
    margin-top: 28px;

    @include phone {
        flex-direction: column;
        gap: 16px;
    }
}

.download {
    @include phone {
        width: 100%;
    }
}

.homebrew {
    color: $text;
}

.facts {
    margin-top: 20px;
    font-size: 13.5px;
    text-align: center;
    color: #ffffffe6;
}
</style>
