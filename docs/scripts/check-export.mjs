import assert from 'node:assert/strict';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { dirname } from 'node:path';
import { parse } from 'parse5';

const origin = new URL(process.env.NEXT_PUBLIC_SITE_URL || 'https://ex-ui.ekho.name').origin;
const locales = ['en', 'ru', 'zh', 'fa'];
const read = (path) => readFileSync(path, 'utf8');
const isFile = (path) => statSync('out' + path, { throwIfNoEntry: false })?.isFile();
const pages = new Map();
const urls = new Set();
const routes = new Set(['/']);
const files = (locale) =>
  readdirSync('content/docs/' + locale, { recursive: true })
    .filter((p) => /\.mdx$|meta\.json$/.test(p))
    .sort();
const english = files('en');
for (const lang of locales) {
  assert.deepEqual(files(lang), english, lang + ' missing or extra pages/navigation');
  for (const file of english) {
    const path = 'content/docs/' + lang + '/' + file;
    if (file.endsWith('meta.json')) {
      const children = readdirSync(dirname(path))
        .filter((f) => f !== 'meta.json')
        .map((f) => f.replace(/\.mdx$/, ''));
      assert.deepEqual(JSON.parse(read(path)).pages.sort(), children.sort(), path);
    } else {
      const slug = file.replace(/(?:^|\/)index\.mdx$/, '').replace(/\.mdx$/, '');
      routes.add(slug ? '/docs/' + slug + '/' : '/docs/');
      if (lang !== 'en' && file.startsWith('reference/api/')) {
        const operations = (text) =>
          [...text.matchAll(/"path":"([^"]+)","method":"(\w+)"/g)]
            .map((m) => m[2] + ' ' + m[1])
            .sort();
        assert.deepEqual(operations(read(path)), operations(read('content/docs/en/' + file)), path);
      }
    }
  }
}
function inspect(file) {
  const ids = new Set(),
    links = new Set(),
    meta = new Map();
  function visit(node) {
    const a = Object.fromEntries((node.attrs ?? []).map(({ name, value }) => [name, value]));
    if (a.id) ids.add(a.id);
    if (node.nodeName === 'a' && a.href) links.add(a.href);
    if (node.nodeName === 'img' && a.src) links.add(a.src);
    if (node.nodeName === 'html') meta.set('lang', a.lang);
    if (a.rel === 'canonical' || a.hreflang) meta.set(a.hreflang || 'canonical', a.href);
    if (a.property?.startsWith('og:')) meta.set(a.property, a.content);
    node.childNodes?.forEach(visit);
  }
  visit(parse(read(file)));
  return { ids, links, meta };
}
function url(lang, route) {
  return (lang === 'en' ? '' : '/' + lang) + route;
}
for (const route of routes) {
  for (const lang of [...locales, 'en-alias']) {
    const alias = lang === 'en-alias';
    const path = alias ? '/en' + route : url(lang, route);
    const page = inspect('out' + path + 'index.html');
    pages.set(path, page);
    if (!alias) urls.add(origin + path);
  }
}
let count = 0;
for (const [path, { links }] of pages) {
  for (const link of links) {
    const target = new URL(link, origin + path);
    if (target.origin !== origin || target.pathname === '/storybook/') continue;
    const dest = decodeURIComponent(target.pathname);
    const page = pages.get(dest.endsWith('/') ? dest : dest + '/');
    const message = path + ' → ' + link;
    if (!page) assert.ok(isFile(dest), message);
    else if (target.hash)
      assert.ok(page.ids.has(decodeURIComponent(target.hash.slice(1))), message);
    count++;
  }
}
console.log(pages.size, 'pages including English aliases,', count, 'internal links and images');
for (const route of routes) {
  for (const lang of locales) {
    const path = url(lang, route);
    const { meta } = pages.get(path);
    const canonical = origin + path;
    assert.equal(meta.get('lang'), lang, path);
    assert.equal(meta.get('canonical'), canonical, path);
    if (lang === 'en')
      assert.equal(pages.get('/en' + route).meta.get('canonical'), canonical, path);
    for (const other of locales) assert.equal(meta.get(other), origin + url(other, route), path);
    assert.equal(meta.get('x-default'), origin + route, path);
    assert.equal(meta.get('og:url'), canonical, path);
    assert.ok(meta.get('og:title') && meta.get('og:description'), path);
    assert.ok(isFile(new URL(meta.get('og:image')).pathname), path);
  }
}
const sitemap = [...read('out/sitemap.xml').matchAll(/<loc>(.*?)<\/loc>/g)].map((m) => m[1]);
assert.deepEqual(sitemap.sort(), [...urls].sort());
assert.ok(read('out/robots.txt').includes(origin + '/sitemap.xml'));
