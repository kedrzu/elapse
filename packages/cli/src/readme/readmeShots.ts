import type { PenDocument, PenNode } from '@nzyme/pen/PenDocument.js';

/** A screen of the `README` frame and the file it is exported to. */
export interface ReadmeShot {
    id: string;
    file: string;
}

/** `R<n> · <title>`, the title in plain words: a wrapper named `R1 · Hero — slot` is not the screen. */
const SCREEN_NAME = /^R\d+ · ([A-Za-z0-9 ]+)$/;

/**
 * The screens of `design.pen`'s top-level `README` frame — nodes named `R<n> · <title>` — each exported to the title
 * in kebab-case: `R3 · History window` → `history-window.png`. Found by name, so a redesign that replaces a screen
 * keeps its file as long as it keeps its title.
 */
export function findReadmeShots(doc: PenDocument): ReadmeShot[] {
    const frame = topLevelFrames(doc).find(node => node.name === 'README');
    if (!frame) {
        throw new Error('design.pen has no top-level `README` frame');
    }

    const shots: ReadmeShot[] = [];
    const visit = (node: PenNode) => {
        const match = typeof node.name === 'string' ? SCREEN_NAME.exec(node.name) : null;
        if (match?.[1]) {
            shots.push({ id: node.id, file: `${kebabCase(match[1])}.png` });
            return;
        }
        node.children?.forEach(visit);
    };
    frame.children?.forEach(visit);
    return shots;
}

/** The frames on the canvas: Pen nests them under a `page` node, older files keep them at the top. */
function topLevelFrames(doc: PenDocument): PenNode[] {
    return doc.children.flatMap(node => (node.type === 'page' ? (node.children ?? []) : [node]));
}

function kebabCase(title: string): string {
    return title
        .toLowerCase()
        .replace(/[^a-z0-9]+/g, '-')
        .replace(/^-|-$/g, '');
}
