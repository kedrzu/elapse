import { defineConfig } from '@playwright/test';

const port = 4173;

/** Drives the generated site, so `bun run generate` first; `bun run check` does it all in order. */
export default defineConfig({
    testDir: './e2e',
    testMatch: '*.e2e.ts',
    outputDir: './test-results',
    fullyParallel: true,
    forbidOnly: !!process.env.CI,
    reporter: 'list',
    use: {
        baseURL: `http://localhost:${port}/elapse/`,
        trace: 'retain-on-failure',
    },
    projects: [
        { name: 'desktop', use: { viewport: { width: 1440, height: 900 } } },
        { name: 'phone', use: { viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true } },
    ],
    webServer: {
        command: `bun e2e/serve.ts ${port}`,
        url: `http://localhost:${port}/elapse/`,
    },
});
