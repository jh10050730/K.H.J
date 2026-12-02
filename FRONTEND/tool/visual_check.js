const { chromium } = require(
  'C:/Users/gimye/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright/index.js',
);

(async () => {
  const browser = await chromium.launch({
    headless: true,
    executablePath: 'C:/Program Files/Google/Chrome/Application/chrome.exe',
  });
  const page = await browser.newPage({
    viewport: { width: 393, height: 852 },
    deviceScaleFactor: 1,
  });
  for (const screen of ['home', 'notice', 'my', 'settings']) {
    await page.goto(`http://127.0.0.1:4174/?preview=${screen}&cache=3`, {
      waitUntil: 'domcontentloaded',
    });
    await page.waitForSelector('flt-glass-pane', { state: 'attached', timeout: 20000 });
    await page.waitForTimeout(1500);
    await page.screenshot({ path: `visual-${screen}.png` });
    if (screen === 'home') {
      await page.mouse.click(78, 514);
      await page.waitForTimeout(500);
      await page.screenshot({ path: 'visual-home-detail.png' });
      await page.mouse.click(351, 414);
      await page.mouse.click(197, 208);
      await page.waitForTimeout(300);
      await page.screenshot({ path: 'visual-home-room2.png' });
    }
    if (screen === 'notice') {
      await page.mouse.click(165, 126);
      await page.waitForTimeout(300);
      await page.screenshot({ path: 'visual-alerts.png' });
    }
    if (screen === 'my') {
      await page.mouse.click(34, 66);
      await page.waitForTimeout(300);
      await page.screenshot({ path: 'visual-drawer.png' });
    }
  }
  await browser.close();
})();
