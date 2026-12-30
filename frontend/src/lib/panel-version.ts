export function formatPanelVersion(version: string | undefined | null): string {
  const v = (version || '').trim();
  if (!v) return '';
  const normalized = v.replace(/^v/i, '');
  return /^\d/.test(normalized) ? `v${normalized}` : v;
}

// Keep the accepted labels aligned with internal/util/version.ValidProductRelease.
const productRelease = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-rc\.(0|[1-9]\d*))?$/;

export function isNewerProductRelease(latest: string, current: string): boolean {
  const next = productRelease.exec(latest);
  const installed = productRelease.exec(current);
  if (!next || !installed) return false;
  for (let i = 1; i <= 3; i++) {
    if (next[i] !== installed[i]) return BigInt(next[i]) > BigInt(installed[i]);
  }
  return (
    installed[4] !== undefined && (next[4] === undefined || BigInt(next[4]) > BigInt(installed[4]))
  );
}
