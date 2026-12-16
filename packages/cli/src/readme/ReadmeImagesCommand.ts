import { execFileSync } from 'node:child_process';
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';

import { Option } from '@nzyme/cli-core';
import { Command } from '@nzyme/cli-core/Command.js';
import { parsePen } from '@nzyme/pen/PenDocument.js';

import { findReadmeShots } from './readmeShots.js';

/** `readme images`: exports the screens of `design.pen`'s `README` frame to the PNGs `README.md` shows. */
export class ReadmeImagesCommand extends Command {
    static override paths = [['readme', 'images']];

    static override usage = Command.Usage({
        category: 'Design',
        description: "Render the README's images from design.pen",
        details: `
            Renders every \`R<n> · <title>\` screen of the \`README\` frame in \`design.pen\` through \`pen render\` and
            writes it to \`docs/images/<title in kebab-case>.png\`. Run from the repo root.
        `,
        examples: [['Render the README images', 'readme images']],
    });

    scale = Option.String('--scale', '2', { description: 'Image scale factor' });

    override async run() {
        const shots = findReadmeShots(parsePen(readFileSync('design.pen', 'utf8')));
        const rendered = mkdtempSync(path.join(os.tmpdir(), 'readme-images-'));
        try {
            const ids = shots.map(shot => shot.id);
            execFileSync('bun', ['pen', 'render', 'design.pen', ...ids, '--out', rendered, '--scale', this.scale], {
                stdio: ['ignore', 'ignore', 'inherit'],
            });
            mkdirSync('docs/images', { recursive: true });
            for (const shot of shots) {
                const target = path.join('docs/images', shot.file);
                copyFileSync(path.join(rendered, `${shot.id}.png`), target);
                this.context.stdout.write(`${target}\n`);
            }
        } finally {
            rmSync(rendered, { recursive: true, force: true });
        }
        return 0;
    }
}
