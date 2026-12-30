import type { Metadata } from 'next';
import { i18n } from './i18n';
import { appName, siteUrl } from './shared';

export function pageUrl(lang: string, path: string) {
  const prefix = lang === i18n.defaultLanguage ? '' : '/' + lang;
  return new URL(prefix + path, siteUrl).href;
}

export function pageMetadata(
  lang: string,
  path: string,
  title: string,
  description: string,
  image = '/social.png',
): Metadata {
  const canonical = pageUrl(lang, path);
  const languages = Object.fromEntries(
    i18n.languages.map((locale) => [locale, pageUrl(locale, path)]),
  );
  return {
    title: { absolute: title },
    description,
    alternates: {
      canonical,
      languages: { ...languages, 'x-default': languages[i18n.defaultLanguage] },
    },
    openGraph: {
      type: 'website',
      siteName: appName,
      url: canonical,
      title,
      description,
      images: image,
    },
  };
}

export function docsPath(slugs: string[]) {
  return ['/docs', ...slugs, ''].join('/');
}
