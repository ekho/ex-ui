import { useTranslation } from 'react-i18next';
import { Alert, Button, Descriptions, Modal, Switch } from 'antd';
import { ReloadOutlined } from '@ant-design/icons';

import type { Status } from '@/models/status';
import { formatPanelVersion } from '@/lib/panel-version';
import type { PanelUpdateInfo } from '@/api/queries/usePanelUpdateInfo';
import './VersionModal.css';

interface PanelUpdateModalProps {
  open: boolean;
  info?: PanelUpdateInfo | null;
  checking?: boolean;
  status: Status;
  onCheck: (rc?: boolean) => void;
  onClose: () => void;
}

const stateKeys = {
  current: 'pages.index.panelUpToDate',
  available: 'pages.index.panelAvailable',
  ahead: 'pages.index.panelAhead',
  empty: 'pages.index.panelEmpty',
  unavailable: 'pages.index.panelUnavailable',
  dev: 'pages.index.panelDev',
} as const;

export default function PanelUpdateModal({
  open,
  info,
  checking,
  status,
  onCheck,
  onClose,
}: PanelUpdateModalProps) {
  const { t } = useTranslation();
  const upstreamVersion = status.panelVersion || info?.upstreamVersion;
  const revision = status.revision || info?.currentCommit;
  const buildDate = status.buildDate || info?.buildDate;
  const state = info?.state ?? 'unavailable';
  const latest = state !== 'empty' && state !== 'unavailable' && info?.latestVersion;
  return (
    <Modal open={open} title={t('pages.index.updatePanel')} footer={null} onCancel={onClose}>
      <Descriptions size="small" column={1} className="mb-12">
        <Descriptions.Item label={status.product || 'ex-ui'}>
          <bdi>
            {formatPanelVersion(
              status.productVersion || info?.currentVersion || window.X_UI_CUR_VER,
            ) || '—'}
          </bdi>
        </Descriptions.Item>
        {upstreamVersion && (
          <Descriptions.Item label="3x-ui">
            <bdi>{formatPanelVersion(upstreamVersion)}</bdi>
          </Descriptions.Item>
        )}
        {revision && (
          <Descriptions.Item label={t('pages.index.currentCommit')}>
            <bdi style={{ overflowWrap: 'anywhere' }}>{revision}</bdi>
          </Descriptions.Item>
        )}
        {buildDate && (
          <Descriptions.Item label={t('pages.index.buildDate')}>
            <bdi>{buildDate}</bdi>
          </Descriptions.Item>
        )}
        <Descriptions.Item label="Xray">
          <bdi>{formatPanelVersion(status.xray.version) || '—'}</bdi>
        </Descriptions.Item>
        {latest && (
          <Descriptions.Item label={t('pages.index.latestPanelVersion')}>
            <bdi>{formatPanelVersion(latest)}</bdi>
          </Descriptions.Item>
        )}
        {info && (
          <Descriptions.Item label={t('pages.index.rcChannel')}>
            <Switch
              aria-label={t('pages.index.rcChannel')}
              checked={info.channel === 'rc'}
              disabled={checking}
              onChange={(rc) => onCheck(rc)}
            />
          </Descriptions.Item>
        )}
      </Descriptions>
      <Alert
        type={state === 'unavailable' && !checking ? 'warning' : 'info'}
        title={checking ? t('loading') : t(stateKeys[state])}
        description={
          info &&
          t(
            info.dockerImage
              ? 'pages.index.panelUpdateDockerNotice'
              : 'pages.index.panelUpdateDesc',
          )
        }
        showIcon
      />
      <div className="actions-row">
        {latest &&
          info?.releaseUrl?.startsWith('https://github.com/ekho/ex-ui/releases/tag/ex-v') && (
            <Button href={info.releaseUrl} target="_blank" rel="noopener noreferrer">
              {t('pages.index.releaseNotes')}
            </Button>
          )}
        <Button
          type="primary"
          icon={<ReloadOutlined aria-hidden />}
          loading={checking}
          onClick={() => onCheck()}
        >
          {t('refresh')}
        </Button>
      </div>
    </Modal>
  );
}
