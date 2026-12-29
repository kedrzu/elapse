<script setup lang="ts">
import { computed } from 'vue';

export type PillState = 'work' | 'paused' | 'break';

export interface PillColumn {
    label: string;
    value: string;
    /** Folded to nothing while true, so the column can slide in and out (the hero). */
    folded?: boolean;
    /** Folded on phones while the tile shows: the whole pill does not fit there at a readable size. */
    foldedOnPhone?: boolean;
}

/**
 * The app's pill, in its own metrics (`HUDContentView.Metrics`): every one of them is a multiple of the text size, so
 * the caller sets the pill's size with `font-size` and it stays sharp at any. A session at work shows no tile.
 */
const {
    state,
    main,
    sides = [],
    readable = false,
} = defineProps<{
    state: PillState;
    /** The main number and its label, in the colour of the state. */
    main: PillColumn;
    /** The quieter columns after it. */
    sides?: PillColumn[];
    /** For a pill that is read and not looked at: labels bright enough to pass as text, which the app's are not. */
    readable?: boolean;
}>();

const mainWidth = computed(() => width(main, 1));

/**
 * A column's width in the pill's text size. Set rather than left to the text, so that it can move from one state to
 * the next. A digit of JetBrains Mono is 0.6 wide less the tracking; a letter of the label averages 0.32.
 */
function width(column: PillColumn, scale: number): string {
    return `${(Math.max(column.value.length * 0.575 * scale, column.label.length * 0.32) + 0.03).toFixed(3)}em`;
}
</script>

<template>
    <span :class="[css.root, css[state], { [css.readable!]: readable }]" data-pill>
        <span :class="css.tile">
            <svg viewBox="0 0 24 24" :class="css.pauseGlyph">
                <rect x="14" y="3" width="5" height="18" rx="1" />
                <rect x="5" y="3" width="5" height="18" rx="1" />
            </svg>
            <svg viewBox="0 0 24 24" :class="css.cupGlyph">
                <path
                    d="M10 2v2M14 2v2M6 2v2M16 8a1 1 0 0 1 1 1v8a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4V9a1 1 0 0 1 1-1h14a4 4 0 1 1 0 8h-1"
                />
            </svg>
        </span>
        <span :class="css.main" :style="{ width: mainWidth }">
            <span :class="css.label">{{ main.label }}</span>
            <span :class="css.value">{{ main.value }}</span>
        </span>
        <span
            v-for="column in sides"
            :key="column.label"
            :class="[css.side, { [css.folded!]: column.folded, [css.foldedOnPhone!]: column.foldedOnPhone }]"
        >
            <span :class="css.rule" />
            <span :class="css.column" :style="{ width: width(column, 0.65) }">
                <span :class="css.label">{{ column.label }}</span>
                <span :class="css.value">{{ column.value }}</span>
            </span>
        </span>
    </span>
</template>

<style lang="scss" module="css">
$move: 480ms cubic-bezier(0.45, 0.05, 0.2, 1);

.root {
    display: inline-flex;
    align-items: center;
    height: 3.25em;
    padding-inline: 0.9em;
    border-radius: 0.7em;
    background: $glass;
    box-shadow:
        inset 0 0 0 1px $hairline,
        0 0.5em 1.4em #0000008c,
        0 0.1em 0.3em #00000059;
    white-space: nowrap;
    transition: padding $move;
}

.work {
    --state: #{$session};
}

.paused {
    --state: #{$paused};
}

.break {
    --state: #{$rest};
}

.paused,
.break {
    padding-left: 0.7em;
}

.tile {
    position: relative;
    flex: none;
    width: 0;
    height: 2em;
    overflow: hidden;
    border-radius: 0.6em;
    background: color-mix(in srgb, var(--state) 12%, transparent);
    color: var(--state);
    opacity: 0;
    transition:
        width $move,
        margin $move,
        opacity 260ms ease,
        background-color 380ms ease;

    .paused &,
    .break & {
        width: 2em;
        margin-right: 0.7em;
        opacity: 1;
    }

    svg {
        position: absolute;
        inset: 0.375em;
        width: 1.25em;
        height: 1.25em;
        fill: none;
        stroke: currentColor;
        stroke-width: 2;
        stroke-linecap: round;
        stroke-linejoin: round;
        opacity: 0;
        transition: opacity 260ms ease;
    }
}

.paused .pauseGlyph,
.break .cupGlyph {
    opacity: 1;
}

.main,
.column {
    flex: none;
    overflow: hidden;
    transition: width $move;
}

.main {
    color: var(--state);
}

.label {
    display: block;
    font-size: 0.425em;
    font-weight: 600;
    line-height: 1.2;
    letter-spacing: 0.1em;
    color: color-mix(in srgb, var(--state) 75%, transparent);

    .side & {
        color: #ffffff59;
    }
}

.readable .label {
    color: var(--state);
}

.readable .side .label {
    color: $text-body;
}

.value {
    display: block;
    margin-top: 0.25em;
    font-family: $font-mono;
    font-weight: 500;
    line-height: 1.12;
    letter-spacing: -0.025em;
    font-variant-ligatures: none;

    .side & {
        margin-top: 0.385em;
        font-size: 0.65em;
        font-weight: 400;
        line-height: 1.72;
        color: $text-body;
    }
}

.side {
    display: flex;
    align-items: center;
    transition:
        opacity 260ms ease,
        visibility 260ms;
}

.rule {
    flex: none;
    width: 1px;
    height: 1.5em;
    margin-inline: 0.7em;
    background: #ffffff14;
    transition: margin $move;
}

@mixin folded {
    opacity: 0;
    visibility: hidden;

    .rule {
        width: 0;
        margin-inline: 0;
    }

    .column {
        // Over the inline width of the open column.
        width: 0 !important;
    }
}

.folded {
    @include folded;
}

@include phone {
    .paused .foldedOnPhone,
    .break .foldedOnPhone {
        @include folded;
    }
}

@media (prefers-reduced-motion: reduce) {
    .root,
    .root * {
        transition: none;
    }
}
</style>
