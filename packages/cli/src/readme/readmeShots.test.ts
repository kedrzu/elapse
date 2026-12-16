/// <reference types="bun" />
import { expect, test } from 'bun:test';

import type { PenDocument } from '@nzyme/pen/PenDocument.js';

import { findReadmeShots } from './readmeShots.js';

function doc(children: PenDocument['children']): PenDocument {
    return { version: '2.26', children: [{ id: 'page', type: 'page', children }] };
}

test('exports every R screen of the README frame under its title in kebab-case', () => {
    const shots = findReadmeShots(
        doc([
            { id: 'h', type: 'frame', name: 'HUD', children: [{ id: 'x', type: 'frame', name: 'R9 · Elsewhere' }] },
            {
                id: 'r',
                type: 'frame',
                name: 'README',
                children: [
                    { id: 'hd', type: 'frame', name: 'Header' },
                    { id: 'a', type: 'frame', name: 'R1 · Hero' },
                    {
                        id: 'slot',
                        type: 'frame',
                        name: 'R3 · History window — slot',
                        children: [{ id: 'b', type: 'frame', name: 'R3 · History window' }],
                    },
                ],
            },
        ]),
    );

    expect(shots).toEqual([
        { id: 'a', file: 'hero.png' },
        { id: 'b', file: 'history-window.png' },
    ]);
});

test('fails when the file has no README frame', () => {
    expect(() => findReadmeShots(doc([{ id: 'h', type: 'frame', name: 'HUD' }]))).toThrow('no top-level `README` frame');
});
