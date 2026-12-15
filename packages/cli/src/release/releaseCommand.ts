import { execFileSync } from 'node:child_process';
import { appendFileSync, writeFileSync } from 'node:fs';

import { Option } from '@nzyme/cli-core';
import { Command } from '@nzyme/cli-core/Command.js';

import { findLastReleaseTag, planRelease, renderNotes } from './releasePlan.js';

/**
 * `release plan`: the next release from the Conventional Commit subjects since the last release tag. Git is spawned with
 * an argument array, never through a shell, so a commit subject stays data.
 */
export class ReleasePlanCommand extends Command {
    static override paths = [['release', 'plan']];

    static override usage = Command.Usage({
        category: 'Release',
        description: 'Compute the next release version and notes from commit subjects',
        details: `
            Reads the commit subjects since the last \`vX.Y.Z\` tag merged into HEAD, writes the Markdown release
            notes to \`--notes\` and prints the next tag. When \`$GITHUB_OUTPUT\` is set and a release is due it
            appends \`tag=vX.Y.Z\` and \`version=X.Y.Z\`. With nothing to release it prints the reason, writes no
            output and exits 0.
        `,
        examples: [['Plan the next release', 'release plan --notes notes.md']],
    });

    notes = Option.String('--notes', { required: true });

    override async run() {
        // The version grows from the highest tag that exists, merged or not, so it never repeats a tag.
        const existingTags = git('tag', '-l', 'v*');
        const mergedTags = git('tag', '-l', 'v*', '--merged', 'HEAD');
        const lastMerged = findLastReleaseTag(mergedTags);
        const subjects = git('log', '--format=%s', lastMerged ? `${lastMerged}..HEAD` : 'HEAD');

        const plan = planRelease({ subjects, tags: existingTags });
        if (plan.kind === 'nothing') {
            this.context.stdout.write(
                'Nothing to release: no feature, fix, performance or breaking change since the last release tag.\n',
            );
            return 0;
        }

        const notes = renderNotes(subjects);
        writeFileSync(this.notes, notes);
        this.context.stdout.write(`Next release: ${plan.tag}\n\n${notes}`);

        const output = process.env.GITHUB_OUTPUT;
        if (output) {
            appendFileSync(output, `tag=${plan.tag}\nversion=${plan.tag.slice(1)}\n`);
        }
        return 0;
    }
}

function git(...args: string[]): string[] {
    const output = execFileSync('git', args, { encoding: 'utf8' });
    return output.split('\n').filter(line => line !== '');
}
