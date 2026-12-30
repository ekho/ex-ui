import { useState } from 'react';
import { useTranslation } from 'react-i18next';
import { Button, Segmented } from 'antd';
import { AndroidOutlined, AppleOutlined } from '@ant-design/icons';

import type { AppPlatform, SubApp } from './subPageModel';

interface SubAppsTabProps {
  apps: Record<AppPlatform, SubApp[]>;
  initialPlatform: AppPlatform;
  onOpen: (url: string) => void;
}

const PLATFORM_OPTIONS = [
  { value: 'android' as const, label: 'Android', icon: <AndroidOutlined aria-hidden /> },
  { value: 'ios' as const, label: 'iOS', icon: <AppleOutlined aria-hidden /> },
];

export default function SubAppsTab({ apps, initialPlatform, onOpen }: SubAppsTabProps) {
  const { t } = useTranslation();
  const [platform, setPlatform] = useState<AppPlatform>(initialPlatform);

  return (
    <div className="sub-apps">
      <Segmented<AppPlatform> value={platform} onChange={setPlatform} options={PLATFORM_OPTIONS} />
      <div className="sub-app-grid">
        {apps[platform].map((app) => (
          <div key={app.name} className="sub-row">
            <span className="sub-app-name">{app.name}</span>
            <Button type="primary" size="small" onClick={() => onOpen(app.url)}>
              {t('add')}
            </Button>
          </div>
        ))}
      </div>
    </div>
  );
}
