// Playwright 登录脚本模板（auto-dev 0.5.7+，已端到端验证通过）
//
// 用途：
//   1. 跑到登录页 → 截验证码图
//   2. 等外部（agent / 人）把识别结果写入 .auto-dev/state/captcha-input.txt
//   3. 填表提交 → ctx.storageState() 导出 .auto-dev/state/auth.json（含 cookies + localStorage）
//   4. 用 storageState 起新 ctx 验证免登录访问首页
//
// 验证过的项目：JeecgBoot 3.9.1（Vue3 + AntDV4 + AES 加密密码 + base64 验证码图 + localStorage token）
//
// 用法（agent 跑）：
//   1. 写配置 .auto-dev/state/login.config.json（参考 login.config.example.json）
//   2. cd .auto-dev/e2e && node playwright-login.mjs <project-root>
//   3. 从 stdout 看到 "WAITING_FOR_CAPTCHA_INPUT" 后：
//      - Read .auto-dev/state/captcha.png
//      - 多模态识别 → 写到 .auto-dev/state/captcha-input.txt
//   4. 等 stdout 出现 "STORAGESTATE_VALID: YES ✅" 即成功

import { chromium } from 'playwright';
import * as fs from 'fs';
import * as path from 'path';

const PROJECT_ROOT = process.argv[2];
if (!PROJECT_ROOT) { console.error('USAGE: node playwright-login.mjs <project-root>'); process.exit(2); }

const STATE_DIR = path.join(PROJECT_ROOT, '.auto-dev/state');
const CONFIG_FILE = path.join(STATE_DIR, 'login.config.json');
const CAPTCHA_PNG = path.join(STATE_DIR, 'captcha.png');
const CAPTCHA_INPUT = path.join(STATE_DIR, 'captcha-input.txt');
const LOGIN_PAGE_PNG = path.join(STATE_DIR, 'login-page.png');
const AFTER_LOGIN_PNG = path.join(STATE_DIR, 'after-login-page.png');
const AUTH_FILE = path.join(STATE_DIR, 'auth.json');

// ==== 加载配置（不存在则用默认 jeecg-friendly）====
let cfg;
if (fs.existsSync(CONFIG_FILE)) {
  cfg = JSON.parse(fs.readFileSync(CONFIG_FILE, 'utf-8'));
  console.log('LOADED_CONFIG:', CONFIG_FILE);
} else {
  console.log('NO_CONFIG_USING_DEFAULTS');
  cfg = {};
}
cfg = {
  url_base: 'http://localhost:3300',
  login_path: '/login',
  home_path: '/',
  captcha_img_selector: 'img[src^="data:image"]',
  input_selector: 'form input:not([type=checkbox]):not([type=hidden]):not([type=button]):not([type=submit]):not([type=radio])',
  input_order: ['username', 'password', 'captcha'],   // 顺序
  username: 'admin',
  password: '123456',
  submit_selector: 'button:has-text("登"), button[type=submit]',
  fail_indicator: '失败|错误|incorrect|invalid|wrong|不正确|过期',
  captcha_min_len: 4,
  captcha_wait_timeout_sec: 300,
  ...cfg,
};

try { fs.unlinkSync(CAPTCHA_INPUT); } catch {}

const browser = await chromium.launch({ headless: true });
const ctx = await browser.newContext();
const page = await ctx.newPage();

const consoleErrs = [];
page.on('console', msg => msg.type() === 'error' && consoleErrs.push(msg.text()));
const netErrs = [];
page.on('response', resp => resp.status() >= 400 && netErrs.push(`${resp.status()} ${resp.url()}`));

const loginUrl = cfg.url_base + cfg.login_path;
console.log('NAV:', loginUrl);
await page.goto(loginUrl, { waitUntil: 'networkidle', timeout: 30000 });

// 等验证码图
await page.waitForFunction((sel) => !!document.querySelector(sel), cfg.captcha_img_selector, { timeout: 15000 })
  .catch(() => console.log('WARN: captcha img selector did not match in 15s'));

await page.locator(cfg.captcha_img_selector).first().screenshot({ path: CAPTCHA_PNG });
console.log('CAPTCHA_SAVED:', CAPTCHA_PNG);

await page.screenshot({ path: LOGIN_PAGE_PNG, fullPage: true });
console.log('LOGIN_PAGE_SAVED');

// 等外部识别结果
console.log('WAITING_FOR_CAPTCHA_INPUT...');
let captcha = null;
const deadline = Date.now() + cfg.captcha_wait_timeout_sec * 1000;
while (Date.now() < deadline) {
  await new Promise(r => setTimeout(r, 2000));
  if (fs.existsSync(CAPTCHA_INPUT)) {
    const t = fs.readFileSync(CAPTCHA_INPUT, 'utf-8').trim();
    if (t.length >= cfg.captcha_min_len) { captcha = t; break; }
  }
}
if (!captcha) { console.error('TIMEOUT waiting for captcha-input.txt'); process.exit(3); }
console.log('GOT_CAPTCHA:', captcha);

// 填表
const editable = page.locator(cfg.input_selector);
const count = await editable.count();
console.log('EDITABLE_INPUT_COUNT:', count);
if (count < cfg.input_order.length) { console.error('表单 input 数量不足'); process.exit(5); }

const fieldMap = { username: cfg.username, password: cfg.password, captcha: captcha };
for (let i = 0; i < cfg.input_order.length; i++) {
  const field = cfg.input_order[i];
  const value = fieldMap[field] || '';
  await editable.nth(i).fill(value);
  console.log(`FILLED[${i}] ${field}=${field === 'password' ? '***' : value}`);
}

// 提交
const submitBtn = page.locator(cfg.submit_selector).first();
const navPromise = page.waitForURL(u => !u.toString().includes(cfg.login_path), { timeout: 15000 })
  .catch(e => { console.log('URL_WAIT:', e.message); return null; });
await submitBtn.click();
await navPromise;
await page.waitForTimeout(3000);

console.log('CURRENT_URL:', page.url());
if (consoleErrs.length) console.log('CONSOLE_ERRORS:', JSON.stringify(consoleErrs.slice(0, 5)));
if (netErrs.length) console.log('NETWORK_ERRORS:', JSON.stringify(netErrs.slice(0, 5)));

const failTexts = await page.locator(`text=/${cfg.fail_indicator}/`).count();
console.log('FAIL_INDICATOR_COUNT:', failTexts);

if (page.url().includes(cfg.login_path) && failTexts > 0) {
  console.error('LOGIN_FAILED');
  await page.screenshot({ path: AFTER_LOGIN_PNG, fullPage: true });
  await browser.close();
  process.exit(4);
}

// 导出 storageState（含全部 cookies 含 httpOnly + 全部 localStorage）
await ctx.storageState({ path: AUTH_FILE });
console.log('AUTH_SAVED:', AUTH_FILE);

const authData = JSON.parse(fs.readFileSync(AUTH_FILE, 'utf-8'));
console.log('COOKIE_COUNT:', authData.cookies.length);
console.log('COOKIES:', authData.cookies.map(c => `${c.name}(httpOnly=${c.httpOnly})`).join(', '));
console.log('LOCAL_STORAGE_COUNT:', (authData.origins[0]?.localStorage || []).length);
console.log('LOCAL_STORAGE_KEYS:', (authData.origins[0]?.localStorage || []).map(o => o.name).join(', '));

// 验证：用 storageState 起新 ctx，访问首页看是否免登录
const ctx2 = await browser.newContext({ storageState: AUTH_FILE });
const page2 = await ctx2.newPage();
await page2.goto(cfg.url_base + cfg.home_path, { waitUntil: 'networkidle', timeout: 15000 }).catch(() => {});
await page2.waitForTimeout(3000);
const url2 = page2.url();
console.log('VERIFY_URL_AFTER_RESTORE:', url2);
const ok = !url2.includes(cfg.login_path);
console.log('STORAGESTATE_VALID:', ok ? 'YES ✅' : 'NO ❌');

await page2.screenshot({ path: AFTER_LOGIN_PNG, fullPage: true });

await browser.close();
console.log('DONE');
