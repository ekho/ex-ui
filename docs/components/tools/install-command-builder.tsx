'use client';

import { useState } from 'react';
import Link from 'next/link';
import { useI18n } from 'fumadocs-ui/contexts/i18n';
import { ArrowRight, Check, Copy, SlidersHorizontal, Terminal } from 'lucide-react';
import { cn } from '@/lib/cn';
import { getInstallMessages } from '@/lib/install-i18n';
import { buildInstallCommand, imageVersion, type InstallOptions } from '@/lib/xray/install';

const accent = 'text-cyan-800 dark:text-cyan-300';
const field =
  'mt-1 block w-full min-w-0 rounded-lg border bg-fd-card p-2 text-sm text-fd-foreground disabled:opacity-60';

export function InstallCommandBuilder({ compact = false }: { compact?: boolean }) {
  const { locale = 'en' } = useI18n();
  const m = getInstallMessages(locale);
  const guide = (locale === 'en' ? '' : '/' + locale) + '/docs/guide/';
  const [expanded, setExpanded] = useState(!compact);
  const [method, setMethod] = useState<InstallOptions['method']>('image');
  const native = method === 'native';
  const image = method === 'image';
  const [postgres, setPostgres] = useState(false);
  const [port, setPort] = useState('2053');
  const [pinned, setPinned] = useState(false);
  const [sha, setSha] = useState('');
  const [feedback, setFeedback] = useState('');
  const { command, error } = buildInstallCommand({
    method,
    database: postgres ? 'postgres' : 'sqlite',
    port,
    commit: pinned ? sha : undefined,
  });

  async function copy() {
    if (!command) return;
    try {
      await navigator.clipboard.writeText(command);
      setFeedback(m.copied);
    } catch {
      setFeedback(m.failed);
    }
    setTimeout(() => setFeedback(''), 2500);
  }

  const fields = expanded && (
    <div
      className={cn(
        'grid min-w-0 grid-cols-2 content-start gap-3 bg-fd-background p-4 text-xs font-medium text-fd-muted-foreground',
        compact
          ? 'border-b sm:grid-cols-[1.35fr_1.15fr_1fr_0.85fr]'
          : 'border-b lg:border-e lg:border-b-0',
      )}
    >
      <label className={cn('max-[410px]:col-span-2', !compact && 'lg:col-span-2')}>
        {m.method}
        <select
          className={field}
          value={method}
          onChange={(e) => setMethod(e.target.value as InstallOptions['method'])}
        >
          <option value="image">{m.image}</option>
          <option value="compose">{m.source}</option>
          <option value="native">{m.native}</option>
        </select>
      </label>
      <label className={cn('max-[410px]:col-span-2', !compact && 'lg:col-span-2')}>
        {m.database}
        <select
          className={field}
          disabled={native}
          value={!native && postgres ? 'postgres' : 'sqlite'}
          onChange={(e) => setPostgres(e.target.value === 'postgres')}
        >
          <option value="sqlite">SQLite</option>
          <option value="postgres">PostgreSQL</option>
        </select>
      </label>
      <label>
        {m.revision}
        <select
          className={field}
          disabled={image}
          value={image ? 'rc' : pinned ? 'commit' : 'main'}
          onChange={(e) => setPinned(e.target.value === 'commit')}
        >
          {image && <option value="rc">{imageVersion}</option>}
          <option value="main">main</option>
          <option value="commit">{m.commit}</option>
        </select>
      </label>
      <label>
        {m.port}
        <input
          dir="ltr"
          className={field}
          disabled={native}
          inputMode="numeric"
          value={native ? '2053' : port}
          onChange={(e) => setPort(e.target.value)}
          aria-invalid={error === 'invalidPort'}
        />
      </label>
      {!image && pinned && (
        <label className="col-span-full">
          SHA
          <input
            className={field}
            dir="ltr"
            spellCheck={false}
            autoComplete="off"
            value={sha}
            onChange={(e) => setSha(e.target.value)}
            aria-invalid={error === 'invalidCommit'}
          />
        </label>
      )}
    </div>
  );

  const footer = (
    <div
      className={cn(
        'flex flex-wrap items-center justify-between gap-2 text-[13px] text-fd-muted-foreground',
        compact ? 'mx-1 mt-3' : 'mt-auto border-t px-4 py-3',
      )}
    >
      <span dir="ltr">
        {native
          ? 'Debian 13 ARM64 · SQLite'
          : 'Docker Compose · ' +
            (postgres ? 'PostgreSQL' : 'SQLite') +
            (!error ? ' · 127.0.0.1:' + port : '')}
      </span>
      <Link
        className={cn(accent, 'inline-flex items-center gap-1 font-medium hover:underline')}
        href={guide + 'first-login'}
      >
        {m.login}
        <ArrowRight className="size-4 rtl:rotate-180" />
      </Link>
    </div>
  );

  const copyButton = (
    <button
      type="button"
      className={cn(
        'inline-flex items-center gap-2 rounded-lg p-2 text-xs font-medium hover:bg-fd-accent disabled:opacity-40',
        compact ? 'text-fd-muted-foreground' : accent + ' bg-brand/10',
      )}
      disabled={!command}
      onClick={copy}
      aria-label={m.copy}
      title={m.copy}
    >
      {feedback === m.copied ? <Check className="size-4" /> : <Copy className="size-4" />}
      {!compact && m.copy}
    </button>
  );

  return (
    <section
      aria-label={m.title}
      className={cn(
        'not-prose w-full min-w-0 text-start text-sm',
        compact ? 'mt-8 max-w-2xl' : 'my-6',
      )}
      onChange={() => setFeedback('')}
    >
      <div
        className={cn(
          'overflow-hidden rounded-2xl border bg-fd-card shadow-sm',
          !compact && 'lg:grid lg:grid-cols-[15rem_minmax(0,1fr)]',
        )}
      >
        {!compact && fields}
        <div className="flex min-w-0 flex-col">
          <div
            className={cn(
              'flex flex-wrap items-center justify-between gap-1 px-4',
              compact ? 'border-b py-2' : 'pt-3',
            )}
          >
            <span className="inline-flex items-center gap-2 font-semibold">
              <Terminal className={cn('size-4', accent)} />
              {compact ? m.quick : m.title}
            </span>
            {compact ? (
              <button
                type="button"
                className={cn(
                  'inline-flex items-center gap-2 rounded-lg p-2 font-medium hover:bg-fd-accent',
                  accent,
                )}
                aria-expanded={expanded}
                onClick={() => setExpanded(!expanded)}
              >
                <SlidersHorizontal className="size-4" />
                {expanded ? m.collapse : m.configure}
              </button>
            ) : (
              copyButton
            )}
          </div>
          {compact && fields}
          {(image || native || postgres) && (
            <p className="mx-4 mt-3 text-[13px] leading-5 text-fd-muted-foreground">
              {image && (
                <>
                  <a
                    href={'https://github.com/ekho/ex-ui/releases/tag/ex-v' + imageVersion}
                    className={cn(accent, 'underline')}
                  >
                    {imageVersion}
                  </a>{' '}
                  {m.preview}{' '}
                </>
              )}
              {native ? m.requirements : postgres && m.postgres}{' '}
              {compact && (
                <Link className={cn(accent, 'underline')} href={guide + 'installation'}>
                  {m.guide}
                </Link>
              )}
            </p>
          )}
          <div className="flex items-start gap-1 px-3 py-4 sm:px-4">
            {error ? (
              <p role="alert" className="flex-1 text-red-700 dark:text-red-300">
                {m[error]}
              </p>
            ) : (
              <pre
                dir="ltr"
                className="min-w-0 flex-1 text-start font-mono text-xs leading-5 whitespace-pre-wrap [overflow-wrap:anywhere] sm:text-sm sm:leading-6"
              >
                <code>{command}</code>
              </pre>
            )}
            {compact && copyButton}
          </div>
          {!compact && footer}
        </div>
      </div>
      {compact && footer}
      <span role="status" className={feedback === m.copied ? 'sr-only' : ''}>
        {feedback}
      </span>
    </section>
  );
}
