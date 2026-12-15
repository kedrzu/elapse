/// <reference types="bun" />
import { describe, expect, test } from 'bun:test';

import { findLastReleaseTag, planRelease, renderNotes } from './releasePlan.js';

function plan(subjects: string[], tags: string[]) {
    const result = planRelease({ subjects, tags });
    return result.kind === 'release' ? result.tag : 'nothing';
}

describe('findLastReleaseTag', () => {
    test('compares numerically, ignores prereleases and unknown tags', () => {
        const tags = ['v0.9.0', 'v0.10.0', 'v0.11.0-rc.1', 'v1.0', 'latest', 'v0.10.0-beta', 'xv0.12.0'];
        expect(findLastReleaseTag(tags)).toBe('v0.10.0');
    });
});

describe('planRelease bump', () => {
    test.each([
        { base: 'v0.3.1', subjects: ['fix: a'], tag: 'v0.3.2' },
        { base: 'v0.3.1', subjects: ['perf: a'], tag: 'v0.3.2' },
        { base: 'v0.3.1', subjects: ['feat: a'], tag: 'v0.4.0' },
        { base: 'v0.3.1', subjects: ['feat(ui): a'], tag: 'v0.4.0' },
        { base: 'v0.3.1', subjects: ['fix!: a'], tag: 'v0.4.0' },
        { base: 'v0.3.1', subjects: ['chore!: a'], tag: 'v0.4.0' },
        { base: 'v1.2.3', subjects: ['feat!: a'], tag: 'v2.0.0' },
        { base: 'v0.3.1', subjects: ['fix: a', 'feat: b', 'fix: c'], tag: 'v0.4.0' },
        { base: 'v1.2.3', subjects: ['fix: a', 'feat!: b', 'feat: c'], tag: 'v2.0.0' },
        { base: 'v0.3.1', subjects: ['feat: a (#45)'], tag: 'v0.4.0' },
        { base: 'v1.0.0', subjects: ['feat!: a (#45)'], tag: 'v2.0.0' },
    ])('$base with $subjects gives $tag', ({ base, subjects, tag }) => {
        expect(plan([...subjects], ['v0.1.0', base])).toBe(tag);
    });

    test('a BREAKING CHANGE footer line as its own subject is not a breaking marker', () => {
        expect(plan(['fix: a', 'BREAKING CHANGE: b'], ['v1.2.3'])).toBe('v1.2.4');
    });

    test('the version grows from the highest tag whatever the order, so it never goes back or repeats a tag', () => {
        const tags = ['v0.2.0', 'v0.10.0', 'v0.9.5', 'v0.10.0-rc.1'];
        expect(plan(['fix: a'], tags)).toBe('v0.10.1');
        expect(plan(['feat: a'], tags)).toBe('v0.11.0');
        expect(plan(['fix: a'], [...tags].reverse())).toBe('v0.10.1');
    });
});

describe('planRelease exclusions', () => {
    test.each(['chore', 'docs', 'refactor', 'test', 'ci', 'build', 'style'])('%s releases nothing', type => {
        expect(plan([`${type}: x`, `${type}(scope): y (#3)`], ['v0.3.1'])).toBe('nothing');
        expect(plan([`${type}: x`], [])).toBe('nothing');
    });

    test.each([['Add the context menu (#26)'], ['Merge branch main'], ['feat:no space'], ['Feat: x']])(
        'the non-conventional subject %p counts for nothing',
        subject => {
            expect(plan([subject], ['v0.3.1'])).toBe('nothing');
        },
    );

    test('no subjects is nothing to release', () => {
        expect(plan([], ['v0.3.1'])).toBe('nothing');
    });

    test('a releasable subject among excluded ones still releases', () => {
        expect(plan(['chore: a', 'docs: b (#2)', 'fix: c'], ['v0.3.1'])).toBe('v0.3.2');
    });
});

describe('planRelease first release', () => {
    test.each(['feat: a', 'fix: a', 'feat!: a'])('%p gives v0.1.0 with no tag', subject => {
        expect(plan([subject], [])).toBe('v0.1.0');
        expect(plan([subject], ['v0.1.0-dev.4', 'nightly'])).toBe('v0.1.0');
    });
});

describe('renderNotes', () => {
    test('groups in order, strips the type, capitalises, keeps the pull request, leaves out the rest', () => {
        const notes = renderNotes([
            'perf: load the list faster (#5)',
            'fix: keep the focus (#4)',
            'chore: tidy (#8)',
            'Add the context menu (#26)',
            'feat(ui): add the menu (#3)',
            'chore!: drop the old store (#2)',
            'fix: second fix',
        ]);
        expect(notes).toBe(
            [
                '## Breaking changes\n\n- Drop the old store (#2)',
                '## Features\n\n- Add the menu (#3)',
                '## Fixes\n\n- Keep the focus (#4)\n- Second fix',
                '## Performance\n\n- Load the list faster (#5)',
            ].join('\n\n') + '\n',
        );
    });

    test('with nothing user-visible the notes are empty', () => {
        expect(renderNotes(['chore: a'])).toBe('');
    });
});
