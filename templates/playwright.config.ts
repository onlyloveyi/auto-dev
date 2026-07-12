// auto-dev 标准 Playwright 配置（v0.5.6+）
// 位置：.auto-dev/e2e/playwright.config.ts
// 含：trace / screenshot / video / HTML 报告 + storageState 复用登录态

import { defineConfig, devices } from '@playwright/test';
import * as fs from 'fs';
import * as path from 'path';

// storageState 路径（相对项目根，在 .auto-dev/state/ 下）
const AUTH_FILE = path.resolve(__dirname, '../state/auth.json');
const HAS_AUTH = fs.existsSync(AUTH_FILE);

// 任务档案夹：从环境变量 AUTODEV_TASK_DIR 读（v0.10 任务档案制，用例/报告不再写死 docs 固定路径）
const PROJECT_ROOT = path.resolve(__dirname, '../..');
const TASK_DIR_ENV = process.env.AUTODEV_TASK_DIR;
if (!TASK_DIR_ENV) {
  throw new Error(
    '缺少环境变量 AUTODEV_TASK_DIR（任务档案夹，如 docs/tasks/20260711-xxx）。' +
    '运行前先：export AUTODEV_TASK_DIR=<TASK_DIR>（相对项目根或绝对路径）'
  );
}
const TASK_DIR = path.isAbsolute(TASK_DIR_ENV) ? TASK_DIR_ENV : path.resolve(PROJECT_ROOT, TASK_DIR_ENV);

export default defineConfig({
  // ⭐ spec 文件在 ${TASK_DIR}/测试/E2E用例/（任务档案，项目交付物）
  testDir: path.join(TASK_DIR, '测试/E2E用例'),

  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 2 : 0,
  workers: process.env.CI ? 1 : undefined,

  reporter: [
    // HTML 报告归到 ${TASK_DIR}/测试/E2E报告/（任务档案，项目交付物）
    ['html', { outputFolder: path.join(TASK_DIR, '测试/E2E报告'), open: 'never' }],
    // 过程产物归 .auto-dev/artifacts/e2e/（机房，可清）
    ['json', { outputFile: path.resolve(__dirname, '../artifacts/e2e/results.json') }],
    ['list'],
  ],

  outputDir: path.resolve(__dirname, '../artifacts/e2e/test-results'),

  use: {
    // 默认与 playwright-login.mjs / visual-check.mjs / login.config.example.json 对齐（3300）；
    // 项目端口不同时用 BASE_URL 环境变量覆盖，勿只改这里（否则与登录/视觉链不一致）
    baseURL: process.env.BASE_URL || 'http://localhost:3300',

    // 全程录 trace（含失败）— 可用 npx playwright show-trace 打开
    trace: 'on',
    // 每步截图
    screenshot: 'on',
    // 失败用例必录视频
    video: 'retain-on-failure',

    actionTimeout: 10_000,
    navigationTimeout: 30_000,

    // ⭐ 登录态复用：如果 .auto-dev/state/auth.json 存在就自动注入
    //   由 fullstack-implementer Step 3 联调 / e2e-engineer Step 2 重建 写入
    ...(HAS_AUTH ? { storageState: AUTH_FILE } : {}),
  },

  projects: [
    {
      name: 'chromium',
      use: { ...devices['Desktop Chrome'] },
    },
    // { name: 'firefox', use: { ...devices['Desktop Firefox'] } },
    // { name: 'webkit',  use: { ...devices['Desktop Safari'] } },
  ],

  // globalSetup 用来在跑前自动验证 / 重建 storageState
  // e2e-engineer agent 可以选择性启用
  // globalSetup: require.resolve('./global-setup'),
});
