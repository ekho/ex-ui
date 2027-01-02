# Install ex-ui with Docker Compose

## Published image

The only published version is [0.1.0-rc.1](https://github.com/ekho/ex-ui/releases/tag/ex-v0.1.0-rc.1), a **prerelease** for testing on Linux amd64
and arm64. For production wait for a stable release and use its explicit image tag.
There are no `stable` or `latest` tags. Git tags use the `ex-v` prefix, image tags omit it.

Choose **one** block on a fresh host in an empty directory. Use Compose v2+, curl,
sed and grep, plus OpenSSL for PostgreSQL. Check for existing `ex-ui` and
`ex-ui-postgres` projects and volumes first. The commands adapt the release's
Compose template to use `EX_UI_IMAGE` from a private `.env` instead of building.
Use the [generator](https://ex-ui.ekho.name/docs/guide/installation/) for a custom port.

### SQLite

```sh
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

### PostgreSQL 16

```sh
mkdir ex-ui &&
mkdir -p ex-ui/deploy/compose &&
cd ex-ui/deploy/compose &&
base=https://raw.githubusercontent.com/ekho/ex-ui/ex-v0.1.0-rc.1/deploy/compose &&
curl -fsSLo template.yaml "$base/compose.yaml" &&
sed 's|^    build: ../..$|    image: ${EX_UI_IMAGE:?Set EX_UI_IMAGE}|' template.yaml > compose.yaml &&
grep -q '^    image:' compose.yaml &&
curl -fsSLO "$base/compose.postgres.yaml" &&
(
  set -eC
  umask 077
  password=$(openssl rand -hex 32) || exit 1
  {
    echo EX_UI_IMAGE=ghcr.io/ekho/ex-ui:0.1.0-rc.1
    echo COMPOSE_FILE=compose.yaml:compose.postgres.yaml
    echo "EX_UI_POSTGRES_PASSWORD=$password"
  } > .env
) &&
docker compose pull &&
docker compose up -d --no-build
```

Continue with [first login and updates](#first-login-and-updates).

## Alternative – build from source

Run these commands from `deploy/compose` in a clean checkout with Docker Compose v2 or later.
Choose one database before the first start. The upstream Compose file at the
repository root is a separate deployment.

### SQLite (default)

```sh
docker compose up -d --build
```

### PostgreSQL 16

On Linux or macOS, create a private `.env` once. The command refuses to overwrite
an existing file. If you have one already, add the two settings to it manually.

```sh
(
  set -eC
  umask 077
  password=$(openssl rand -hex 32)
  printf 'COMPOSE_FILE=compose.yaml:compose.postgres.yaml\nEX_UI_POSTGRES_PASSWORD=%s\n' "$password" > .env
)
```

Check that `docker compose config --services` lists both `postgres` and `ex-ui`
before running `docker compose up -d --build`. The database has no published
port. Keep the password across rebuilds. Changing the environment file alone
does not rotate an existing database password. Keep the file and rendered
Compose configuration private. The panel uses the bootstrap role of this
dedicated PostgreSQL cluster. Do not share it with other applications.

The panel image does not include `pg_dump`. Run it in the database container
and save the dump outside the checkout. Verify the archive before relying on it.

```sh
(umask 077 && docker compose exec -T postgres pg_dump -U exui -Fc exui > "$HOME/ex-ui-$(date +%Y%m%d-%H%M%S).dump")
```

## First login and updates

- Read the first login credentials in `docker compose logs ex-ui`. Keep the logs
  private. Sign in at http://127.0.0.1:2053/ and check that Xray is running.
- Set `EX_UI_PORT` in `.env` to change the host port. Use an SSH tunnel for remote
  access. Only the panel port is published. Add mappings for your own inbound
  or subscription ports separately.
- Compose keeps panel data, certificates and ACME state in named volumes.
  PostgreSQL has its own data volume. The projects are named `ex-ui` and
  `ex-ui-postgres`. Switching projects does not migrate data.
- Follow [backup, update and rollback](https://ex-ui.ekho.name/docs/guide/update-uninstall/)
  to save the running image, configuration and matching data before changing versions.
  For GHCR change only `EX_UI_IMAGE` in `.env` to the release tag and optional index
  digest, then run `docker compose pull ex-ui && docker compose up -d --no-build ex-ui`.
  For source builds update the checkout and run `docker compose up -d --build`.
  Restore the saved image with its database in a separate project for rollback.
- `docker compose down` keeps named volumes. Adding `-v` deletes them.

Both generators were tested with ex-ui 0.1.0-rc.1, Xray 26.12.22, SQLite and
PostgreSQL 16.16 on Linux arm64 (OrbStack on macOS, Compose 5.8.1). Login, Xray,
data retention after recreating the same version and restoration were checked.
The commands were not tested on amd64 or across different releases.
