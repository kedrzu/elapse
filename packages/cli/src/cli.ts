#!/usr/bin/env -S bun --conditions=source
/**
 * The elapse CLI, `bun elapse …` from the repo root: the `pen` commands for `design.pen` (the merge driver, the
 * check in `lint`, diff and render; the `ui-design` skill). Run as `bun pen …` through the root wrapper.
 */
import { execute } from '@nzyme/cli-core/execute.js';
import { definePenCommands } from '@nzyme/pen/definePenCommands.js';

await execute({
    name: 'elapse',
    commands: [...definePenCommands()],
});
