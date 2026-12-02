const { chromium } = require(
  'C:/Users/gimye/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright/index.js',
);

const baseUrl = 'http://127.0.0.1:4174';

async function capture(page, name) {
  await page.screenshot({ path: `tool/${name}.png`, fullPage: true });
}

async function open(page, path) {
  await page.goto(`${baseUrl}/${path}`, { waitUntil: 'networkidle' });
  await page.waitForTimeout(5000);
}

async function repaint(page) {
  await page.setViewportSize({ width: 394, height: 852 });
  await page.waitForTimeout(150);
  await page.setViewportSize({ width: 393, height: 852 });
  await page.waitForTimeout(300);
}

(async () => {
  const browser = await chromium.launch({
    headless: true,
    executablePath: 'C:/Program Files/Google/Chrome/Application/chrome.exe',
  });
  const page = await browser.newPage({ viewport: { width: 393, height: 852 } });
  page.on('console', (message) => console.log(`[browser:${message.type()}] ${message.text()}`));
  page.on('pageerror', (error) => console.error(`[browser:error] ${error.message}`));

  await open(page, '?preview=admin');
  await capture(page, 'visual-admin-home');

  await page.mouse.click(157, 399);
  await page.waitForTimeout(300);
  await repaint(page);
  await capture(page, 'visual-admin-machine');

  await open(page, '?preview=admin-notice');
  await capture(page, 'visual-admin-notice');

  await page.mouse.click(185, 127);
  await page.waitForTimeout(300);
  await repaint(page);
  await capture(page, 'visual-admin-inquiries');
  await page.mouse.click(170, 285);
  await page.waitForTimeout(300);
  await repaint(page);
  await capture(page, 'visual-admin-inquiry-detail');

  await open(page, '?preview=admin-notice');
  await page.mouse.click(331, 127);
  await page.waitForTimeout(300);
  await repaint(page);
  await capture(page, 'visual-admin-write');

  await open(page, '?preview=admin-my');
  await capture(page, 'visual-admin-my');

  await open(page, '?preview=admin-error');
  await page.waitForTimeout(500);
  await capture(page, 'visual-admin-error');

  await browser.close();
})().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
