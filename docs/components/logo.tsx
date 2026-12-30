import { appName } from '@/lib/shared';
import { cn } from '@/lib/cn';

// width scales automatically (the artwork is 2:1).
export function Logo({ className }: { className?: string }) {
  return (
    <>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src="/logo-light.png" alt={appName} className={cn('w-auto dark:hidden', className)} />
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img
        src="/logo-dark.png"
        alt={appName}
        className={cn('hidden w-auto dark:block', className)}
      />
    </>
  );
}
