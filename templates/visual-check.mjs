// 通用visual-verify脚本（auto-dev 0.5.9+）
//
// 替代每 Phase 自写一个 visual.js — fullstack-implementer Step 2.4 / visual-verify skill 直接调本脚本
//
// 工作流：
//   1. 读 storageState 复用登录态（.auto-dev/state/auth.json）
//   2. 跑到指定路由列表，逐个截图
//   3. 收集 console errors / 4xx-5xx
//   4. 输出汇总到 stdout（路径 / 错误数 / 截图位置）
//
// 用法：
//   cd .auto-dev/e2e
//   export AUTODEV_TASK_DIR=docs/tasks/<YYYYMMDD-中文短名>   # 任务档案夹（相对项目根或绝对路径），缺省报错退出
//   node visual-check.mjs <project-root> --phase 2 --routes "/procurement/plan/list,/procurement/plan/create"
//
// 输出：
//   ${AUTODEV_TASK_DIR}/测试/视觉对比/Phase{N}-真实截图/<route-slug>.png
//   stdout 里有 CONSOLE_ERRORS / NETWORK_ERRORS / SCREENSHOTS 摘要

import { chromium } from 'playwright';
import * as fs from 'fs';
import * as path from 'path';

const args = process.argv.slice(2);
const PROJECT_ROOT = args[0];
if (!PROJECT_ROOT) { console.error('USAGE: node visual-check.mjs <project-root> --phase N --routes "...,..."'); process.exit(2); }

const phase = (() => { const i = args.indexOf('--phase'); return i >= 0 ? args[i+1] : 'X'; })();
const routes = (() => {
  const i = args.indexOf('--routes');
  if (i < 0) { console.error('--routes 必填'); process.exit(2); }
  return args[i+1].split(',').map(s => s.trim()).filter(Boolean);
})();
const baseUrl = (() => {
  const i = args.indexOf('--base-url');
  return i >= 0 ? args[i+1] : 'http://localhost:3300';
})();

// 任务档案夹：从环境变量 AUTODEV_TASK_DIR 读（v0.10 任务档案制，输出不再写死 docs 固定路径）
const TASK_DIR_ENV = process.env.AUTODEV_TASK_DIR;
if (!TASK_DIR_ENV) {
  console.error('❌ 缺少环境变量 AUTODEV_TASK_DIR（任务档案夹，如 docs/tasks/20260711-xxx）');
  console.error('   调用前先：export AUTODEV_TASK_DIR=<TASK_DIR>（相对项目根或绝对路径）');
  process.exit(2);
}
const TASK_DIR = path.isAbsolute(TASK_DIR_ENV) ? TASK_DIR_ENV : path.join(PROJECT_ROOT, TASK_DIR_ENV);

const AUTH_FILE = path.join(PROJECT_ROOT, '.auto-dev/state/auth.json');
const OUT_DIR = path.join(TASK_DIR, `测试/视觉对比/Phase${phase}-真实截图`);
fs.mkdirSync(OUT_DIR, { recursive: true });

const HAS_AUTH = fs.existsSync(AUTH_FILE);
console.log(HAS_AUTH ? `✅ 复用登录态：${AUTH_FILE}` : '⚠️ 没有 auth.json，跑无登录态模式');

const browser = await chromium.launch({ headless: true });
const ctx = await browser.newContext({
  viewport: { width: 1440, height: 900 },
  ...(HAS_AUTH ? { storageState: AUTH_FILE } : {}),
});

const summary = {};

for (const route of routes) {
  const slug = route.replace(/[^a-zA-Z0-9-]+/g, '-').replace(/^-+|-+$/g, '') || 'home';
  const out = path.join(OUT_DIR, `${slug}.png`);

  const page = await ctx.newPage();
  const consoleErrs = [];
  const netErrs = [];
  page.on('console', m => m.type() === 'error' && consoleErrs.push(m.text().slice(0, 200)));
  page.on('response', r => r.status() >= 400 && netErrs.push(`${r.status()} ${r.url()}`));

  try {
    await page.goto(`${baseUrl}${route}`, { waitUntil: 'networkidle', timeout: 30000 });
    await page.waitForTimeout(2000);
    await page.screenshot({ path: out, fullPage: true });
    console.log(`📸 ${route} → ${out}`);
    summary[route] = {
      screenshot: out,
      console_errors: consoleErrs.length,
      network_errors: netErrs.length,
      console_first: consoleErrs[0] || null,
      network_first: netErrs[0] || null,
    };
  } catch (e) {
    console.error(`❌ ${route}: ${e.message}`);
    summary[route] = { error: e.message };
  } finally {
    await page.close();
  }
}

await browser.close();

console.log('\n=== SUMMARY (json) ===');
console.log(JSON.stringify(summary, null, 2));
console.log('\nDONE');
