import { fireEvent, screen, within } from '@testing-library/react';
import { expect, it, vi } from 'vitest';

import SubAppsTab from '@/pages/sub/SubAppsTab';
import { buildSubApps } from '@/pages/sub/subPageModel';
import { renderWithProviders } from './test-utils';

it('keeps named app actions without third-party artwork when switching platforms', async () => {
  const apps = buildSubApps({ subUrl: 'https://vpn.example/sub/abc', sId: 'abc', subTitle: '' });
  const open = vi.fn();
  const { container } = renderWithProviders(
    <SubAppsTab apps={apps} initialPlatform="android" onOpen={open} />,
  );
  for (const [name, url] of [
    ['V2RayNG', 'v2rayng://install-config?url=https%3A%2F%2Fvpn.example%2Fsub%2Fabc'],
    ['Streisand', 'streisand://import/https%3A%2F%2Fvpn.example%2Fsub%2Fabc'],
  ] as const) {
    if (name === 'Streisand') fireEvent.click(screen.getByText('iOS'));
    const label = await screen.findByText(name);
    expect(container.querySelector('.sub-app-grid img, .sub-app-grid [style*="url("]')).toBeNull();
    fireEvent.click(within(label.parentElement!).getByRole('button'));
    expect(open).toHaveBeenLastCalledWith(url);
  }
});
