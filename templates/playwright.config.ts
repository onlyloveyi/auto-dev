// auto-dev 标准 Playwright 配置
// 复制到项目根目录或 e2e/ 目录后即用
// 含：trace / screenshot / video / HTML 报告

import { defineConfig, devices } from '@playwright/test';

export default defineConfig({
  testDir: './tests',
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 2 : 0,
  workers: process.env.CI ? 1 : undefined,

  reporter: [
    ['html', { outputFolder: 'artifacts/e2e/playwright-report', open: 'never' }],
    ['json', { outputFile: 'artifacts/e2e/results.json' }],
    ['list'],
  ],

  outputDir: 'artifacts/e2e/test-results',

  use: {
    baseURL: process.env.BASE_URL || 'http://localhost:5173',

    // 全程录 trace（含失败）— 可用 npx playwright show-trace 打开
    trace: 'on',

    // 每步截图
    screenshot: 'on',

    // 失败用例必录视频
    video: 'retain-on-failure',

    // 网络日志
    actionTimeout: 10_000,
    navigationTimeout: 30_000,
  },

  projects: [
    {
      name: 'chromium',
      use: { ...devices['Desktop Chrome'] },
    },
    // 需要的话开 firefox / webkit
    // { name: 'firefox', use: { ...devices['Desktop Firefox'] } },
  ],

  // 如果项目是前后端在 repos.yaml 已配，建议在 globalSetup/Teardown 里调 up-all.sh / down-all.sh
  // globalSetup: require.resolve('./global-setup'),
  // globalTeardown: require.resolve('./global-teardown'),
});
