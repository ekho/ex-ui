import type { MetadataRoute } from 'next';
import { source } from '@/lib/source';
import { i18n } from '@/lib/i18n';
import { docsPath, pageUrl } from '@/lib/metadata';

export const dynamic = 'force-static';

export default function sitemap(): MetadataRoute.Sitemap {
  return i18n.languages.flatMap((lang) => [
    { url: pageUrl(lang, '/') },
    ...source.getPages(lang).map((page) => ({ url: pageUrl(lang, docsPath(page.slugs)) })),
  ]);
}
