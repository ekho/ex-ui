[English](/README.md) | [فارسی](/README.fa_IR.md) | [العربية](/README.ar_EG.md) | [中文](/README.zh_CN.md) | [Español](/README.es_ES.md) | [Русский](/README.ru_RU.md) | [Türkçe](/README.tr_TR.md)

<p align="center">
  <a href="https://ex-ui.ekho.name/">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="./docs/public/logo-dark.png">
      <img alt="ex-ui" src="./docs/public/logo-light.png" width="180">
    </picture>
  </a>
</p>

<h1 align="center">ex-ui</h1>

<p align="center">
  <a href="https://github.com/ekho/ex-ui/actions/workflows/docs-ci.yml"><img src="https://github.com/ekho/ex-ui/actions/workflows/docs-ci.yml/badge.svg" alt="Docs CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue.svg" alt="GPL-3.0"></a>
</p>

**ex-ui** is an advanced, open-source web control panel for managing [Xray-core](https://github.com/XTLS/Xray-core) servers. It provides a clean, multi-language interface for deploying, configuring, and monitoring a wide range of proxy and VPN protocols — from a single VPS to multi-node deployments.

ex-ui is an independent fork of [3x-ui](https://github.com/MHSanaei/3x-ui). The executable is still named `x-ui`.

[Documentation](https://ex-ui.ekho.name/docs/) · [Compose files](deploy/compose/) · [Report an issue](https://github.com/ekho/ex-ui/issues)

> [!IMPORTANT]
> This project is intended for personal use only. Please do not use it for illegal purposes or in a production environment.

## Quick Start

Only the preview [0.1.0-rc.1](https://github.com/ekho/ex-ui/releases/tag/ex-v0.1.0-rc.1) is available for testing on Linux amd64 and arm64. There is no stable release or native installer archive. The generator also supports source builds.

For **PostgreSQL 16**, a custom port or a specific commit, use the [command generator](https://ex-ui.ekho.name/docs/guide/installation/) **before** starting. PostgreSQL setup requires OpenSSL. Keep `deploy/compose/.env` private. Switching database projects does not migrate data.

For SQLite on a fresh host, start in an empty directory with curl, sed, grep and Docker Compose v2+.

```bash
mkdir ex-ui &&
mkdir -p ex-ui/deploy/compose &&
cd ex-ui/deploy/compose &&
base=https://raw.githubusercontent.com/ekho/ex-ui/ex-v0.1.0-rc.1/deploy/compose &&
curl -fsSLo template.yaml "$base/compose.yaml" &&
sed 's|^    build: ../..$|    image: ${EX_UI_IMAGE:?Set EX_UI_IMAGE}|' template.yaml > compose.yaml &&
grep -q '^    image:' compose.yaml &&
(
  set -eC
  umask 077
  {
    echo EX_UI_IMAGE=ghcr.io/ekho/ex-ui:0.1.0-rc.1
  } > .env
) &&
docker compose pull &&
docker compose up -d --no-build
```

[Native build](https://ex-ui.ekho.name/docs/guide/installation/) tested on Debian 13 ARM64 with SQLite, Node.js 26, Go 1.27.5 and a C compiler. Restrict incoming connections before startup.

### [First login](https://ex-ui.ekho.name/docs/guide/first-login/)

From `deploy/compose`, find the generated username and password next to `No panel user existed` in the logs. Keep them private.

```bash
docker compose logs ex-ui
```

Open [the panel](http://127.0.0.1:2053/) on the same host or use the SSH tunnel in the guide. Change your password and verify that Xray is running. Publish inbound and subscription ports separately.

### [Updates and rollback](https://ex-ui.ekho.name/docs/guide/update-uninstall/)

Save the image, database, volumes and configuration before updating. Keep the same Compose project and environment. Restore the matching image and data in a separate project for rollback. `docker compose down -v` deletes the volumes.

## Features

- **Multi-protocol inbounds** — VLESS, VMess, Trojan, Shadowsocks, WireGuard, AmneziaWG, TUIC v5, Hysteria2, MTProto, HTTP, SOCKS (Mixed), Dokodemo-door / Tunnel, and TUN.
- **Modern transports & security** — TCP (Raw), mKCP, WebSocket, gRPC, HTTPUpgrade, and XHTTP, secured with TLS, XTLS, and REALITY.
- **AmneziaWG built in** — DPI-resistant WireGuard runs inside the panel on a userspace network stack, with no kernel module, DKMS, or extra packages to install.
- **Native TUIC v5 server** — In-process Go QUIC server with Xray routing and per-client traffic accounting; BBR and New Reno are available server-side. CUBIC is preserved in the client profile but currently falls back to New Reno on the server.
- **MTProto proxies** — per-client FakeTLS secrets, ad-tags, and quotas, applied live without dropping existing connections.
- **Fallbacks** — serve multiple protocols on a single port (e.g. VLESS and Trojan on 443) using Xray's fallback support.
- **Per-client management** — traffic quotas, expiry dates, IP limits with trusted-address exemptions, HWID device limits, scheduled renewal cycles, live online status, and one-click share links, QR codes, and subscriptions.
- **Traffic statistics** — per inbound, per client, and per outbound, with reset controls.
- **Multi-node support** — manage and scale across multiple servers from a single panel, including cloning inbounds onto other nodes.
- **Outbound & routing** — WARP, NordVPN, PIA, custom routing rules, load balancers with balancer-to-balancer fallback, and outbound proxy chaining. Bundled geosite and geoip categories are browsable straight from the rule editor.
- **Built-in subscription server** — raw, JSON, and Clash output, auto-selected from the client's User-Agent, plus [custom page templates](docs/custom-subscription-templates.md).
- **Telegram and Discord bots** for remote monitoring and management.
- **RESTful API** with scoped, optionally expiring tokens and an in-panel API reference.
- **Installable panel (PWA)** — pin ex-ui to a desktop or phone home screen.
- **Flexible storage** — SQLite (default) or PostgreSQL.
- **14 UI languages** with dark and light themes.
- **Fail2ban integration** for enforcing per-client IP limits.

## Screenshots

<details>
<summary>Click to expand</summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./media/01-overview-dark.png">
  <img alt="Overview" src="./media/01-overview-light.png">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./media/02-add-inbound-dark.png">
  <img alt="Inbounds" src="./media/02-add-inbound-light.png">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./media/03-add-client-dark.png">
  <img alt="Add client" src="./media/03-add-client-light.png">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./media/05-add-nodes-dark.png">
  <img alt="Configs" src="./media/05-add-nodes-light.png">
</picture>

</details>

## Environment Variables

| Variable | Description | Default |
| --- | --- | --- |
| `EX_UI_PORT` | Host port on `127.0.0.1` for Docker Compose | `2053` |
| `EX_UI_POSTGRES_PASSWORD` | Password for the bundled PostgreSQL 16 service | Required for PostgreSQL |
| `XUI_DB_TYPE` | Database backend: `sqlite` or `postgres` | `sqlite` |
| `XUI_DB_DSN` | PostgreSQL connection string (when `XUI_DB_TYPE=postgres`) | — |
| `XUI_DB_FOLDER` | Directory for the SQLite database file | `/etc/x-ui` |
| `XUI_DB_MAX_OPEN_CONNS` | Maximum open connections (PostgreSQL pool) | — |
| `XUI_DB_MAX_IDLE_CONNS` | Maximum idle connections (PostgreSQL pool) | — |
| `XUI_INIT_WEB_BASE_PATH` | The initial URI path for the web panel | `/` |
| `XUI_ENABLE_FAIL2BAN` | Enable Fail2ban-based IP-limit enforcement | `true` |
| `XUI_LOG_LEVEL` | Log verbosity (`debug`, `info`, `warning`, `error`) | `info` |
| `XUI_DEBUG` | Enable debug mode | `false` |
| `XUI_TUNNEL_HEALTH_MONITOR` | Enable the tunnel health monitor (probes a URL and restarts xray after repeated failures; a restart drops all clients) | `false` |
| `XUI_TUNNEL_HEALTH_PROXY` | Proxy the probe is sent through; point it at a local xray inbound so the probe tests the tunnel (e.g. `socks5://127.0.0.1:1080`). Empty means the probe only checks host connectivity | — |
| `XUI_TUNNEL_HEALTH_URL` | URL probed for tunnel health | `https://www.cloudflare.com/cdn-cgi/trace` |
| `XUI_TUNNEL_HEALTH_INTERVAL` | Interval between probes | `30s` |
| `XUI_TUNNEL_HEALTH_TIMEOUT` | Per-probe timeout | `10s` |
| `XUI_TUNNEL_HEALTH_FAILURES` | Consecutive failures before a restart is triggered | `3` |
| `XUI_TUNNEL_HEALTH_COOLDOWN` | Minimum delay between consecutive restarts | `5m` |
| `NODE_TOKEN_ENCRYPTION` | Encryption at rest for node API tokens: `off`, `migration`, or `required` (note: no `XUI_` prefix) | `off` |
| `XUI_NODE_TOKEN_KEY_FILE` | JSON keyring (mode `0600`) holding the active key id and its base64 32-byte keys | `/etc/x-ui/node_token_key.json` |
| `XUI_NODE_TOKEN_KEY` | A single base64 32-byte key, used only when the key file cannot be loaded | — |

The complete list is on the [environment variables reference](https://ex-ui.ekho.name/docs/reference/env-vars/).

## Supported Languages

The panel UI is available in 14 languages:

English · فارسی · العربية · 中文（简体） · 中文（繁體） · Español · Русский · Українська · Türkçe · Tiếng Việt · 日本語 · Bahasa Indonesia · Português (Brasil) · Slovenčina

## Contributing

Contributions are welcome. Please read the [Contributing Guide](/CONTRIBUTING.md) before opening an issue or pull request.

## A Special Thanks to

- [alireza0](https://github.com/alireza0/)

## Acknowledgment

- [Iran v2ray rules](https://github.com/FDeghy/Iran-v2ray-rules) (License: **GPL-3.0**): _Enhanced v2ray/xray and v2ray/xray-clients routing rules with built-in Iranian domains and a focus on security and adblocking._
- [Russia v2ray rules](https://github.com/runetfreedom/russia-v2ray-rules-dat) (License: **GPL-3.0**): _This repository contains automatically updated V2Ray routing rules based on data on blocked domains and addresses in Russia._

## Community Tools

Tools and integrations built by the community around 3x-ui. Compatibility with ex-ui has not been verified.

- [terraform-provider-3x-ui](https://github.com/batonogov/terraform-provider-threexui) (License: **MIT**): _Manage inbounds, clients, panel settings, and Xray configuration as code with Terraform / OpenTofu._
- [3X-UI Manager](https://github.com/yukh975/3X-UI-Manager) (License: **MIT**): _Native Android client for 3x-ui — dashboard, inbounds, clients with QR sharing, nodes and multi-panel management. Available on F-Droid._
- [3x-ui-exporter](https://github.com/nike38rus/3x-ui-exporter) (License: **MIT**): _Lightweight Prometheus exporter and Grafana dashboard for 3x-ui and Xray Core — real-time traffic throughput, active clients, open sockets, balancers, and latency health._
- [xui-rs](https://github.com/LineGM/xui-rs) (License: **Unlicense**): _Typed async Rust SDK for managing clients and inbounds, with support for WebSocket events._
