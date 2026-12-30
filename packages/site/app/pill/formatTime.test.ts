import { expect, test } from 'bun:test';

import { formatClock, formatTotal } from './formatTime';

test('a running clock gains an hours field only once it needs one', () => {
    expect([0, 9.9, 72, 52 * 60 + 13, 3599, 3600, 4925].map(formatClock)).toEqual([
        '0:00',
        '0:09',
        '1:12',
        '52:13',
        '59:59',
        '1:00:00',
        '1:22:05',
    ]);
});

test('a total wears its units and pads its minutes, so its length holds still', () => {
    expect([48 * 60, 60 * 60, 67 * 60, 100 * 60 + 13].map(formatTotal)).toEqual(['48m', '1h 00m', '1h 07m', '1h 40m']);
});
