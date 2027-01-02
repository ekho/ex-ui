import { productRepoUrl } from '../shared';

export const imageVersion = '0.1.0-rc.1';

export interface InstallOptions {
  method: 'image' | 'compose' | 'native';
  database: 'sqlite' | 'postgres';
  port: string;
  commit?: string;
}

type Result =
  | { command: string; error?: never }
  | { command?: never; error: 'invalidPort' | 'invalidCommit' };

export function buildInstallCommand({ method, database, port, commit }: InstallOptions): Result {
  const image = method === 'image';
  if (!image && commit !== undefined && !/^[0-9a-f]{40}$/i.test(commit))
    return { error: 'invalidCommit' };
  const native = method === 'native';
  if (!native && (!/^[1-9]\d{0,4}$/.test(port) || Number(port) > 65535))
    return { error: 'invalidPort' };

  const pg = database === 'postgres';
  const steps: string[] = [];
  if (image) {
    steps.push(
      'mkdir ex-ui',
      'mkdir -p ex-ui/deploy/compose',
      'cd ex-ui/deploy/compose',
      `base=https://raw.githubusercontent.com/ekho/ex-ui/ex-v${imageVersion}/deploy/compose`,
      'curl -fsSLo template.yaml "$base/compose.yaml"',
      "sed 's|^    build: ../..$|    image: ${EX_UI_IMAGE:?Set EX_UI_IMAGE}|' template.yaml > compose.yaml",
      "grep -q '^    image:' compose.yaml",
    );
    if (pg) steps.push('curl -fsSLO "$base/compose.postgres.yaml"');
  } else {
    steps.push('git clone ' + productRepoUrl + '.git');
    if (commit || native) steps.push('cd ex-ui');
    if (commit) steps.push('git checkout --detach ' + commit);
  }

  if (native) {
    steps.push(
      'sudo apt-get update',
      'sudo apt-get install -y build-essential git curl ca-certificates unzip xz-utils',
      '(cd frontend && npm ci && npm run build)',
      'go mod download',
      'CGO_ENABLED=1 go build -o build/x-ui .',
      './DockerInit.sh arm64',
      'cd build',
      'umask 077',
      'export XUI_DB_FOLDER="$HOME/ex-ui-data" XUI_LOG_FOLDER="$HOME/ex-ui-logs"',
      'mkdir -p "$XUI_DB_FOLDER" "$XUI_LOG_FOLDER"',
      './x-ui',
    );
  } else {
    if (!image) steps.push(commit ? 'cd deploy/compose' : 'cd ex-ui/deploy/compose');
    if (image || pg || port !== '2053') {
      const env = ['(', '  set -eC', '  umask 077'];
      if (pg) env.push('  password=$(openssl rand -hex 32) || exit 1');
      env.push('  {');
      if (image) env.push('    echo EX_UI_IMAGE=ghcr.io/ekho/ex-ui:' + imageVersion);
      if (pg)
        env.push(
          '    echo COMPOSE_FILE=compose.yaml:compose.postgres.yaml',
          '    echo "EX_UI_POSTGRES_PASSWORD=$password"',
        );
      if (port !== '2053') env.push('    echo EX_UI_PORT=' + port);
      env.push('  } > .env', ')');
      steps.push(env.join('\n'));
    }
    if (image) steps.push('docker compose pull', 'docker compose up -d --no-build');
    else steps.push('docker compose up -d --build');
  }
  return { command: steps.join(' &&\n') };
}
