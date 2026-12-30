# Build ex-ui locally with Docker Compose

Run these commands from `deploy/compose` in a clean checkout with Docker Compose v2 or later.
Choose one database before the first start. The upstream Compose file at the
repository root is a separate deployment.

## SQLite (default)

```sh
docker compose up -d --build
```

## PostgreSQL 16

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
- Before an update, back up the database, panel volume, certificates, ACME state
  and local configuration. Record the current Git revision. Update the checkout
  to the desired revision, then run `docker compose up -d --build` from this
  directory with the same project and environment. Check login, data and Xray
  again. The built-in updater still targets upstream 3x-ui.
- `docker compose down` keeps named volumes. Adding `-v` deletes them.
  After a schema change, rollback may also require restoring the matching backup.
