import {defineConfig} from '@playwright/test';

// Runs against the Compose stack started by .github/workflows/e2e.yml.
export default defineConfig({
    testDir: '.',
    timeout: 90_000,
    expect: {timeout: 20_000},
    fullyParallel: false,
    workers: 1,
    reporter: [['list'], ['html', {open: 'never'}]],
    use: {
        baseURL: process.env.E2E_BASE_URL || 'http://localhost:5173',
        headless: true,
        trace: 'retain-on-failure'
    }
});
