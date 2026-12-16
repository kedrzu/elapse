#!/usr/bin/env -S bun --conditions=source
/**
 * The elapse CLI, `bun elapse …` from the repo root: the `pen` commands for `design.pen` (the merge driver, the
 * check in `lint`, diff and render; the `ui-design` skill), `release plan` and the `secrets` commands
 * (`docs/secrets.md`). Run through the root wrappers (`bun pen …`, `bun secrets …`).
 */
import { execute } from '@nzyme/cli-core/execute.js';
import { definePenCommands } from '@nzyme/pen/definePenCommands.js';

import { defineSecretsCommands } from '@nzyme/secrets/commands/defineSecretsCommands.js';

import { ReleasePlanCommand } from './release/releaseCommand.js';
import { ElapseSecrets } from './secrets/ElapseSecrets.js';
import { definePushGithubCommand } from './secrets/pushGithub.js';

await execute({
    name: 'elapse',
    commands: [
        ...definePenCommands(),
        ReleasePlanCommand,
        ...defineSecretsCommands({ provider: ElapseSecrets }),
        definePushGithubCommand({ provider: ElapseSecrets }),
    ],
});
