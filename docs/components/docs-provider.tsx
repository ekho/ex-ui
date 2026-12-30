'use client';

import { FrameworkProvider, type Framework } from 'fumadocs-core/framework';
import { RootProvider } from 'fumadocs-ui/provider/base';
import Image from 'next/image';
import Link from 'next/link';
import { useParams, usePathname, useRouter } from 'next/navigation';
import type { ComponentProps } from 'react';

// Pages serves the same /en export at both URLs. Match the unprefixed page tree
// during prerendering, hydration, navigation and language changes.
function useDocsPathname() {
  return usePathname().replace(/^\/en(?=\/|$)/, '') || '/';
}

const DocsLink: Framework['Link'] = ({ href, children, prefetch, ...props }) =>
  href === undefined ? (
    <a {...props}>{children}</a>
  ) : (
    <Link href={href} prefetch={prefetch} {...props}>
      {children}
    </Link>
  );
const DocsImage: Framework['Image'] = ({ src, alt, width, height, ...props }) =>
  src ? (
    <Image
      {...props}
      width={width === undefined ? undefined : Number(width)}
      height={height === undefined ? undefined : Number(height)}
      src={src}
      alt={alt ?? ''}
    />
  ) : null;

export function DocsProvider(props: ComponentProps<typeof RootProvider>) {
  return (
    <FrameworkProvider
      usePathname={useDocsPathname}
      useParams={useParams}
      useRouter={useRouter}
      Link={DocsLink}
      Image={DocsImage}
    >
      <RootProvider {...props} />
    </FrameworkProvider>
  );
}
