<p align="center">
  <a href="https://ex-ui.ekho.name">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="public/logo-dark.png" />
      <img src="public/logo-light.png" alt="ex-ui" width="180" />
    </picture>
  </a>
</p>

<h1 align="center">ex-ui Documentation</h1>

<p align="center">
  Documentation for
  <a href="https://github.com/ekho/ex-ui"><b>ex-ui</b></a> —
  an independent fork of <a href="https://github.com/MHSanaei/3x-ui">3x-ui</a>.
</p>

<p align="center">
  <a href="https://ex-ui.ekho.name"><img src="https://img.shields.io/badge/docs-ex-ui.ekho.name-22d3ee?style=flat-square" alt="Live site" /></a>
  <a href="https://github.com/ekho/ex-ui/actions/workflows/docs-ci.yml"><img src="https://github.com/ekho/ex-ui/actions/workflows/docs-ci.yml/badge.svg" alt="CI" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue?style=flat-square" alt="License: GPL-3.0" /></a>
  <img src="https://img.shields.io/badge/Next.js-16-black?style=flat-square&logo=next.js" alt="Next.js 16" />
  <img src="https://img.shields.io/badge/Fumadocs-17-0ea5e9?style=flat-square" alt="Fumadocs 17" />
</p>

<p align="center">
  <a href="https://ex-ui.ekho.name"><b>Read the docs →</b></a>
</p>

---

## Overview

This directory (`docs/` in the [ex-ui](https://github.com/ekho/ex-ui) monorepo) contains
the source for [ex-ui.ekho.name](https://ex-ui.ekho.name) — a static-first documentation and
marketing site built with [Fumadocs](https://fumadocs.dev) on Next.js. It has **no backend,
no database, and no auth**: every page is prerendered and every tool runs entirely in the
browser.

## What's inside

The [installation guide](https://ex-ui.ekho.name/docs/guide/installation/) covers ex-ui source builds. The homepage quick start and the full form in the guide share [one command generator](lib/xray/install.ts). It supports Docker Compose with SQLite or PostgreSQL 16 and native SQLite on Debian 13 ARM64.

- **Getting Started** — installation, first login, and updating or uninstalling the panel.
- **Configuration** — the panel, inbounds, REALITY, transports, clients, subscriptions, and share links.
- **Operations** — reverse proxy, multi-node setups, outbounds & routing, backup/restore, Telegram and Discord bots, and security.
- **Reference** — environment variables, the database, ports & firewall, and the HTTP API.
- **Help** — troubleshooting, FAQ, migration, and how to contribute.

## Interactive tools

These tools generate configuration in your browser.

| Tool                         | What it does                                            |
| ---------------------------- | ------------------------------------------------------- |
| **REALITY Config Generator** | Build a valid REALITY inbound configuration.            |
| **Share Link Inspector**     | Decode and inspect `vless://` / `vmess://` share links. |
| **Install Command Builder**  | Assemble the right install command for your setup.      |
| **Reverse Proxy Generator**  | Generate reverse-proxy configs (Nginx / Caddy).         |
| **Protocol Wizard**          | Pick and configure the right protocol for your needs.   |
| **Firewall Rules Generator** | Produce firewall rules for your ports.                  |

## Tech stack

| Layer     | Technology                                                  |
| --------- | ----------------------------------------------------------- |
| Framework | [Next.js 16](https://nextjs.org) (App Router) · React 19    |
| Docs      | [Fumadocs](https://fumadocs.dev) (`-ui` / `-core` / `-mdx`) |
| Styling   | [Tailwind CSS v4](https://tailwindcss.com)                  |
| Search    | [Orama](https://orama.com) static index                     |
| Language  | TypeScript (strict)                                         |
| Tests     | [Vitest](https://vitest.dev) for the pure `lib/xray` logic  |
| Tooling   | pnpm · oxlint · oxfmt                                       |

## Quick start

Use Node.js 26 and the [pnpm](https://pnpm.io) version in `docs/package.json`. Start at the repository root.

```bash
cd docs
pnpm install --frozen-lockfile
pnpm dev        # http://localhost:3000
```

Useful scripts:

| Script           | Description                                 |
| ---------------- | ------------------------------------------- |
| `pnpm dev`       | Start the dev server                        |
| `pnpm build`     | Production build (also typechecks)          |
| `pnpm typecheck` | Generate MDX/route types and `tsc --noEmit` |
| `pnpm lint`      | Run oxlint (`.oxlintrc.json`)               |
| `pnpm test`      | Run unit tests (Vitest)                     |

See [`CONTRIBUTING.md`](./CONTRIBUTING.md) for the full list and project conventions.

## Project structure

```
app/             # Next.js App Router — layouts, home, docs, OG images, search, llms.txt
components/      # React components — interactive tools, home sections, MDX bindings
content/docs/    # MDX documentation, one folder per locale (en · fa · ru · zh)
lib/             # source config, i18n, installation messages, and the unit-tested lib/xray logic
public/          # static assets — logos, favicon, openapi.json, CNAME
scripts/         # build-time scripts (API reference generation)
next.config.mjs  # Next.js config (static-export gating)
proxy.ts         # i18n middleware
```

## Internationalization

Documentation is authored in **English**. Persian (`fa`, RTL), Russian (`ru`), and
Chinese (`zh`) locales are wired up; untranslated pages fall back to English so they
never 404. English URLs are unprefixed; other locales live under `/fa`, `/ru`, `/zh`.

## Deployment

The site builds for two targets:

- **Vercel / Node** — `pnpm build` (static search index + prerendered OG images).
- **GitHub Pages (static export)** — `DEPLOY_TARGET=static pnpm build` → `out/`.

The [deployment workflow](../.github/workflows/docs-deploy.yml) mirrors `out/en/` into `out/`, adds Storybook at `/storybook/` and publishes to [ex-ui.ekho.name](https://ex-ui.ekho.name/).

## Contributing

Contributions are welcome! Setup, scripts, and project conventions live in
[`CONTRIBUTING.md`](./CONTRIBUTING.md).

## License

Licensed under [GPL-3.0](./LICENSE).
