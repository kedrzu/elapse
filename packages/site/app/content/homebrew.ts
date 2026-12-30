/** The README's Homebrew commands, one per line; `page.e2e.ts` holds the two together. */
export const homebrewCommands = [
    'brew tap kedrzu/tap',
    'brew trust --cask kedrzu/tap/elapse',
    'brew install --cask kedrzu/tap/elapse',
].join('\n');
