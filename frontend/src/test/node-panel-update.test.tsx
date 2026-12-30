import '@testing-library/jest-dom/vitest';
import { fireEvent, screen, waitFor, within } from '@testing-library/react';
import { expect, it, vi } from 'vitest';
import NodesPage from '@/pages/nodes/NodesPage';
import { usePanelUpdateInfo } from '@/api/queries/usePanelUpdateInfo';
import { HttpUtil, Msg } from '@/utils';
import type { NodeRecord } from '@/schemas/node';
import { makeTestQueryClient, renderWithProviders } from './test-utils';

const state = vi.hoisted(() => ({
  nodes: [] as NodeRecord[],
  refetch: vi.fn(),
}));

vi.mock('@/api/queries/useNodesQuery', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@/api/queries/useNodesQuery')>()),
  useNodeOverviewQuery: () => ({
    nodes: state.nodes,
    loading: false,
    fetched: true,
    fetchError: '',
    refetch: state.refetch,
  }),
}));
vi.mock('@/pages/nodes/NodeFormModal', () => ({ default: () => null }));
vi.mock('@/layouts/AppSidebar', () => ({ default: () => null }));

it('shows mixed fleet versions without comparing upstream to ex-ui or offering installation', async () => {
  state.nodes = ['3.4.0', '3.4.1', 'dev+abcdef12', 'custom', '3.13.5'].map((panelVersion, id) => ({
    id: id + 1,
    name: 'node-' + id,
    enable: true,
    status: 'online',
    panelVersion,
    ...(id === 4
      ? { product: 'ex-ui', productVersion: '0.1.0', revision: 'deadbeef12345678' }
      : {}),
  }));
  state.nodes.push(
    { id: 6, name: 'dev', product: 'ex-ui', productVersion: '0.1.0-dev' },
    { id: 7, name: 'other', product: 'other', productVersion: '0.1.0' },
    { id: 8, name: 'current', product: 'ex-ui', productVersion: '0.2.0' },
    { id: 9, name: 'old-unknown', panelVersion: '0.1.0' },
  );
  vi.mocked(HttpUtil.get).mockResolvedValueOnce(
    new Msg(true, '', {
      currentVersion: '0.2.0',
      latestVersion: '0.2.0',
      channel: 'stable',
      state: 'current',
      updateAvailable: false,
      upstreamVersion: '3.13.5',
      buildDate: '',
      currentCommit: '',
      dockerImage: false,
      releaseUrl: 'https://github.com/ekho/ex-ui/releases/tag/ex-v0.2.0',
    }),
  );
  const queryClient = makeTestQueryClient();
  renderWithProviders(<NodesPage />, { queryClient });
  const row = screen.getByText('node-4').closest('tr');
  if (!row) throw new Error('Missing ex-ui row');
  const fork = within(row);
  expect(fork.getByText('ex-ui v0.1.0').textContent).toBe('ex-ui v0.1.0');
  expect(fork.getByText(/3.13.5/).textContent).toContain('3x-ui');
  expect(fork.getByText('deadbeef12345678').textContent).toBe('deadbeef12345678');
  for (const version of ['3.4.0', '3.4.1', 'dev+abcdef12', 'custom']) {
    expect(screen.getByText(version).textContent).toBe(version);
  }
  expect(screen.queryByRole('checkbox')).toBeNull();
  expect(
    screen.queryByRole('button', {
      name: /Update Panel|Update available|Select all|Managed channel/,
    }),
  ).toBeNull();
  expect(await fork.findByText('Update available v0.2.0')).toBeVisible();
  expect(screen.getAllByText('Update available v0.2.0')).toHaveLength(1);
  expect(fork.queryByRole('button', { name: /Update available/ })).toBeNull();

  function Refresh() {
    const { check } = usePanelUpdateInfo();
    return <button onClick={() => check()}>Check again</button>;
  }
  vi.mocked(HttpUtil.get).mockResolvedValueOnce(new Msg(false, 'network failure'));
  renderWithProviders(<Refresh />, { queryClient });
  fireEvent.click(screen.getByText('Check again'));
  await waitFor(() => expect(screen.queryByText('Update available v0.2.0')).toBeNull());
  expect(vi.mocked(HttpUtil.get).mock.calls.map(([url]) => url)).toEqual([
    '/panel/api/server/getPanelUpdateInfo',
    '/panel/api/server/getPanelUpdateInfo?refresh=true',
  ]);
});
