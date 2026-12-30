import { fireEvent, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';

import { StatusSchema } from '@/schemas/status';
import { Status } from '@/models/status';
import { usePanelUpdateInfo } from '@/api/queries/usePanelUpdateInfo';
import { HttpUtil, Msg } from '@/utils';
import PanelUpdateModal from '@/pages/index/PanelUpdateModal';
import { renderWithProviders } from './test-utils';

const info = {
  channel: 'stable',
  currentVersion: '0.1.0',
  upstreamVersion: '3.13.5',
  currentCommit: 'abc123456789',
  buildDate: '2026-12-30T00:00:00Z',
  latestVersion: '0.2.0',
  releaseUrl: 'https://github.com/ekho/ex-ui/releases/tag/ex-v0.2.0',
  updateAvailable: true,
  dockerImage: false,
  state: 'available',
} as const;

describe('manual panel updates', () => {
  it('distinguishes the build, upstream and running core, and links to the ex-ui release without offering installation', () => {
    renderWithProviders(
      <PanelUpdateModal
        open
        info={info}
        status={new Status({ xray: { version: '26.9.4' } })}
        onCheck={vi.fn()}
        onClose={vi.fn()}
      />,
    );
    for (const value of [
      'v0.1.0',
      'v3.13.5',
      'v26.9.4',
      info.buildDate,
      info.currentCommit,
      'v0.2.0',
    ]) {
      expect(screen.getByText(value).textContent).toBe(value);
    }
    expect(screen.getByRole('link').getAttribute('href')).toBe(info.releaseUrl);
    expect(screen.getByText(/manually/).textContent).toContain('ex-ui');
    expect(screen.queryByRole('button', { name: 'Update Panel' })).toBeNull();
    expect(screen.getByRole('switch').getAttribute('aria-checked')).toBe('false');
  });

  it.each([
    ['dev', '0.1.0-dev', 'Development build'],
    ['ahead', '0.3.0', 'Installed version is newer than the latest release'],
    ['current', '0.2.0', 'Panel is up to date'],
  ] as const)(
    'shows release notes but no update prompt for %s builds',
    (state, currentVersion, text) => {
      renderWithProviders(
        <PanelUpdateModal
          open
          info={{ ...info, state, currentVersion, updateAvailable: false }}
          status={new Status()}
          onCheck={vi.fn()}
          onClose={vi.fn()}
        />,
      );
      expect(screen.getByText(text).textContent).toBe(text);
      expect(screen.queryByText('Update available')).toBeNull();
      expect(screen.getByRole('link').getAttribute('href')).toBe(info.releaseUrl);
    },
  );

  it.each([
    ['empty', 'No releases in this channel'],
    ['unavailable', 'Could not check for releases'],
  ] as const)('does not report %s as current or offer stale downloads', (state, text) => {
    const onCheck = vi.fn();
    renderWithProviders(
      <PanelUpdateModal
        open
        info={{
          ...info,
          state,
          channel: 'rc',
          dockerImage: true,
          updateAvailable: false,
          latestVersion: '',
          releaseUrl: '',
        }}
        status={new Status()}
        onCheck={onCheck}
        onClose={vi.fn()}
      />,
    );
    expect(screen.getByText(text).textContent).toBe(text);
    expect(screen.queryByText('Panel is up to date')).toBeNull();
    expect(screen.queryByRole('link')).toBeNull();
    expect(screen.getByText(/Docker image/).textContent).toContain('recreate');
    const toggle = screen.getByRole('switch', { name: /RC/ });
    expect(toggle.getAttribute('aria-checked')).toBe('true');
    fireEvent.click(toggle);
    expect(onCheck).toHaveBeenLastCalledWith(false);
  });
});

it('uses the saved RC preference and drops a release notification when a forced check fails', async () => {
  vi.mocked(HttpUtil.get)
    .mockResolvedValueOnce(new Msg(true, '', info))
    .mockResolvedValueOnce(
      new Msg(true, '', {
        ...info,
        channel: 'rc',
        latestVersion: '0.3.0-rc.1',
        releaseUrl: 'https://github.com/ekho/ex-ui/releases/tag/ex-v0.3.0-rc.1',
      }),
    )
    .mockResolvedValueOnce(new Msg(false, 'network failure'));
  function Panel() {
    const { info, check, checking } = usePanelUpdateInfo();
    return (
      <PanelUpdateModal
        open
        info={info}
        checking={checking}
        status={new Status({ xray: { version: '26.9.4' } })}
        onCheck={check}
        onClose={vi.fn()}
      />
    );
  }
  renderWithProviders(<Panel />);
  await screen.findByText('v0.2.0');
  fireEvent.click(screen.getByRole('switch'));
  await screen.findByText('v0.3.0-rc.1');
  expect(screen.getByRole('switch').getAttribute('aria-checked')).toBe('true');
  expect(vi.mocked(HttpUtil.post).mock.calls).toEqual([
    ['/panel/api/server/setUpdateChannel', { rc: true }],
  ]);
  fireEvent.click(screen.getByRole('button', { name: 'Refresh' }));
  await screen.findByText('Could not check for releases');
  expect(vi.mocked(HttpUtil.get).mock.calls.at(-1)?.[0]).toBe(
    '/panel/api/server/getPanelUpdateInfo?refresh=true',
  );
  expect(screen.queryByRole('link')).toBeNull();
  expect(screen.queryByText('v0.3.0-rc.1')).toBeNull();
});

it('shows live build metadata even if the release endpoint is unreachable', () => {
  const status = new Status(
    StatusSchema.parse({
      product: 'ex-ui',
      productVersion: '0.3.0-dev',
      revision: 'dade11223344',
      buildDate: '2026-12-30',
      panelVersion: '3.13.5',
      xray: { version: '26.9.9' },
    }),
  );
  renderWithProviders(
    <PanelUpdateModal open info={null} status={status} onClose={vi.fn()} onCheck={vi.fn()} />,
  );
  for (const value of ['v0.3.0-dev', 'dade11223344', '2026-12-30', 'v3.13.5', 'v26.9.9']) {
    expect(screen.getByText(value).textContent).toBe(value);
  }
  expect(screen.getByText('Could not check for releases').textContent).toBe(
    'Could not check for releases',
  );
  expect(screen.queryByRole('switch')).toBeNull();
});
