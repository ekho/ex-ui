# Contributing to the ex-ui documentation

For panel development, see the [repository guide](../CONTRIBUTING.md). Report documentation problems in [ex-ui issues](https://github.com/ekho/ex-ui/issues).

## Prerequisites

Use Node.js 26 and the pnpm version pinned in [package.json](package.json). Start the development server from the repository root.

```bash
cd docs
pnpm install --frozen-lockfile
pnpm dev
```

Open [localhost:3000](http://localhost:3000). Run the remaining commands from `docs/`.

## Translations

- Use the same relative path under `content/docs/{en,fa,ru,zh}/`. English is the fallback. Translate the frontmatter title, description and prose. Preserve commands, identifiers and MDX components.
- Keep homepage copy in `lib/site-i18n.ts`, installation controls in `lib/install-i18n.ts` and search labels in `lib/i18n-ui.ts`. Check both themes and Persian right-to-left layout. Shell commands must stay left-to-right.
- The homepage and installation guide use `components/tools/install-command-builder.tsx`. Test changes to `lib/xray/install.ts` with `pnpm test`. Compare copied commands with the [Compose configuration](../deploy/compose/) and the seven root README files. Test changed commands in a clean environment before publishing.
- Generate API reference pages from `public/openapi.json`. Keep it identical to `../frontend/public/openapi.json` and run `pnpm gen:api` after updating it.

## Scripts

| Script           | Description                                           |
| ---------------- | ----------------------------------------------------- |
| `pnpm dev`       | Start the dev server                                  |
| `pnpm build`     | Production build                                      |
| `pnpm start`     | Serve the production build                            |
| `pnpm typecheck` | Generate MDX/route types and run `tsc --noEmit`       |
| `pnpm lint`      | oxlint (`.oxlintrc.json`)                             |
| `pnpm format`    | Format with oxfmt (`.oxfmtrc.json`)                   |
| `pnpm test`      | Run unit tests (Vitest) for `lib/xray/*` pure logic   |
| `pnpm gen:api`   | Generate the API reference from `public/openapi.json` |

## Verify the site

```bash
pnpm typecheck
pnpm lint
pnpm format:check
pnpm test
cmp ../frontend/public/openapi.json public/openapi.json
pnpm gen:api
git diff --exit-code -- content/docs/en/reference/api
pnpm build
```

For a local preview of the [GitHub Pages layout](../.github/workflows/docs-deploy.yml), keep both English URL forms. Storybook is added separately in CI.

```bash
DEPLOY_TARGET=static pnpm build
cp -a out/en/. out/
node scripts/check-export.mjs
python3 -m http.server 4186 --bind 127.0.0.1 --directory out
```

The export check compares page paths, navigation and API operations across locales, then checks rendered links, anchors, images, sitemap and metadata. It cannot judge translation quality.

With that server running, use another terminal in `docs/` to test both English URL forms, keyboard search, language switching, copy, layout and accessibility on representative pages.

```bash
pnpm exec playwright install --only-shell chromium
node scripts/check-browser.mjs
```

## License

By contributing, you agree that your contributions will be licensed under the
project's [GPL-3.0](./LICENSE) license.
