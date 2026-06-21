// 原型基线截图脚本（auto-dev 0.5.9+）
//
// 一次性把原型 HTML 用 Playwright 截图，存到 docs/04-测试/视觉对比/原型基线/<page_id>.png
// 后续每个 Phase visual-verify时直接复用这些基线，不再每次重新截原型。
//
// 用法：
//   cd .auto-dev/e2e
//   node baseline-screenshots.mjs <project-root>
//
// 触发时机：init 阶段 / Phase 0 / 用户主动调"刷新原型基线"

import { chromium } from 'playwright';
import * as fs from 'fs';
import * as path from 'path';

const PROJECT_ROOT = process.argv[2];
if (!PROJECT_ROOT) { console.error('USAGE: node baseline-screenshots.mjs <project-root>'); process.exit(2); }

const PROTO_DIR = path.join(PROJECT_ROOT, 'docs/03-原型');
const BASELINE_DIR = path.join(PROJECT_ROOT, 'docs/04-测试/视觉对比/原型基线');
fs.mkdirSync(BASELINE_DIR, { recursive: true });

// 找所有 .html 原型（递归 docs/03-原型/，包括子目录如 原型图/*.html）
function findHtmlFiles(dir) {
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, entry.name);
    if (entry.isDirectory() && !entry.name.startsWith('.')) out.push(...findHtmlFiles(p));
    else if (entry.isFile() && entry.name.endsWith('.html')) out.push(p);
  }
  return out;
}

const htmlFiles = findHtmlFiles(PROTO_DIR);
console.log(`找到 ${htmlFiles.length} 个原型 HTML`);

const browser = await chromium.launch({ headless: true });
const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 } });

let success = 0, fail = 0;
for (const html of htmlFiles) {
  const baseName = path.basename(html, '.html');
  const out = path.join(BASELINE_DIR, `${baseName}.png`);
  try {
    const page = await ctx.newPage();
    await page.goto(`file://${html}`, { waitUntil: 'networkidle', timeout: 15000 });
    await page.waitForTimeout(1500);
    await page.screenshot({ path: out, fullPage: true });
    await page.close();
    console.log(`✅ ${baseName}.png`);
    success++;
  } catch (e) {
    console.error(`❌ ${baseName}: ${e.message}`);
    fail++;
  }
}

await browser.close();
console.log(`\nDONE: ${success} 成功 / ${fail} 失败`);
console.log(`基线目录：${BASELINE_DIR}`);
