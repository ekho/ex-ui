import assert from 'node:assert/strict';
import { chromium } from 'playwright';
import { createRequire } from 'node:module';

const browser = await chromium.launch();
const context = await browser.newContext({
  baseURL: process.argv[2] ?? 'http://127.0.0.1:4186',
  permissions: ['clipboard-read', 'clipboard-write'],
});
const page = await context.newPage();
page.setDefaultTimeout(12000);
const errors = [];
page.on('pageerror', (e) => errors.push(page.url() + ' ' + e.message));
page.on('console', (msg) => {
  if (msg.type() === 'error' && /hydration|#418/i.test(msg.text()))
    errors.push(page.url() + ' ' + msg.text());
});
await page.addInitScript(() => {
  window.layoutRemoved = false;
  new MutationObserver((records) => {
    for (const r of records)
      for (const n of r.removedNodes)
        if (n.id === 'nd-docs-layout' || n.querySelector?.('#nd-docs-layout'))
          window.layoutRemoved = true;
  }).observe(document, { subtree: true, childList: true });
});

async function checkLayout() {
  await page.locator('#nd-docs-layout').waitFor();
  if (await page.evaluate(() => window.layoutRemoved))
    errors.push(page.url() + ' replaced server layout');
}
try {
  for (const prefix of ['', '/en']) {
    for (const slug of ['installation', 'first-login']) {
      await page.goto(prefix + '/docs/guide/' + slug + '/', { waitUntil: 'networkidle' });
      await checkLayout();
      await page.reload({ waitUntil: 'networkidle' });
      await checkLayout();
      if (slug === 'installation') {
        const builder = page.locator('section.not-prose');
        await builder.getByRole('button', { name: 'Copy', exact: true }).click();
        await page.waitForFunction(async () =>
          (await navigator.clipboard.readText()).includes('ghcr.io/ekho/ex-ui:'),
        );
        assert.equal(
          await page.evaluate(() => navigator.clipboard.readText()),
          await builder.locator('pre').textContent(),
        );
      }
    }
  }
  const queries = { en: 'Install', ru: 'Установка', fa: 'نصب', zh: '安装' };
  for (const [lang, query] of Object.entries(queries)) {
    const prefix = lang === 'en' ? '' : '/' + lang;
    await page.goto(prefix + '/docs/guide/installation/', { waitUntil: 'networkidle' });
    await page.keyboard.press('Control+k');
    await page.locator('[role=dialog] input').fill(query);
    const option = page.getByRole('option').first();
    await option.waitFor();
    const id = await option.getAttribute('id');
    const target = id.split(':').slice(1).join(':').split('#')[0];
    assert.ok(target.startsWith(prefix + '/docs/'), id);
    await page.keyboard.press('Enter');
    await page.waitForURL((u) => u.pathname.replace(/\/$/, '') === target);
    await page.locator('article h1').waitFor();
    console.log(lang, query, target);
  }
  await page.goto('/en/docs/guide/installation/', { waitUntil: 'networkidle' });
  await page.getByRole('button', { name: /English/ }).click();
  await page.getByText('Русский', { exact: true }).filter({ visible: true }).first().click();
  await page.waitForURL('**/ru/docs/guide/installation/');
  await page.getByRole('heading', { name: 'Установка ex-ui', exact: true }).waitFor();
  const axePath = createRequire(import.meta.url).resolve('axe-core/axe.min.js');
  for (const lang of Object.keys(queries)) {
    for (const width of [360, 1280]) {
      await page.setViewportSize({ width, height: 800 });
      await page.emulateMedia({ colorScheme: width === 360 ? 'dark' : 'light' });
      for (const path of ['/', '/docs/guide/installation/', '/docs/guide/first-login/']) {
        await page.goto((lang === 'en' ? '' : '/' + lang) + path, { waitUntil: 'networkidle' });
        await page.evaluate(() => document.fonts.ready);
        const metrics = await page.evaluate(() => ({
          lang: document.documentElement.lang,
          dir: document.documentElement.dir,
          dark: document.documentElement.classList.contains('dark'),
          overflow: document.documentElement.scrollWidth > innerWidth,
        }));
        assert.deepEqual(
          metrics,
          { lang, dir: lang === 'fa' ? 'rtl' : 'ltr', dark: width === 360, overflow: false },
          page.url(),
        );
        await page.addScriptTag({ path: axePath });
        const issues = await page.evaluate(async () => {
          const report = await window.axe.run({
            runOnly: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa'],
          });
          return report.violations.map((v) => [v.id, v.nodes[0].target, v.nodes[0].failureSummary]);
        });
        if (issues.length) errors.push([page.url(), width, issues]);
      }
    }
  }
  assert.deepEqual(errors, []);
} finally {
  await browser.close();
}
