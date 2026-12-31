import { Typography } from 'antd';

const linkStyle = { color: 'inherit', textDecoration: 'underline' };

export default function GeodataAttribution() {
  return (
    <Typography.Paragraph type="secondary">
      GeoIP ©{' '}
      <a style={linkStyle} href="https://db-ip.com/" target="_blank" rel="noreferrer">
        DB-IP
      </a>{' '}
      (CC BY 4.0)
      {' · '}
      <a style={linkStyle} href="https://github.com/v2fly/geoip" target="_blank" rel="noreferrer">
        V2Fly GeoIP
      </a>{' '}
      (CC BY-SA 4.0)
      {' · '}
      <a
        style={linkStyle}
        href="https://github.com/v2fly/domain-list-community"
        target="_blank"
        rel="noreferrer"
      >
        V2Fly DLC
      </a>{' '}
      (MIT)
    </Typography.Paragraph>
  );
}
