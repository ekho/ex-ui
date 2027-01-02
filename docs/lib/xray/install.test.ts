import { execFileSync } from 'node:child_process';
import { describe, expect, it } from 'vitest';
import { buildInstallCommand } from './install';

const base = { method: 'compose', database: 'sqlite', port: '2053' } as const;

describe('ex-ui source installation', () => {
  it('only starts the fork Compose project after a successful clone', () => {
    expect(buildInstallCommand(base)).toEqual({
      command:
        'git clone https://github.com/ekho/ex-ui.git &&\ncd ex-ui/deploy/compose &&\ndocker compose up -d --build',
    });
  });

  it.each(['0', '65536', '02053', '-2', '1.2', '80\necho test', '$(id)', ''])(
    'rejects invalid port %j',
    (port) => {
      expect(buildInstallCommand({ ...base, port })).toEqual({ error: 'invalidPort' });
    },
  );

  it.each(['', 'abc1234', 'v3.13.5', 'a'.repeat(39) + ';', 'f'.repeat(40) + '\n'])(
    'rejects invalid commit %j',
    (commit) => {
      expect(buildInstallCommand({ ...base, commit })).toEqual({ error: 'invalidCommit' });
    },
  );

  it('pins the checkout before writing the Postgres configuration and generates the password locally', () => {
    const { command } = buildInstallCommand({
      ...base,
      commit: 'a'.repeat(40),
      port: '65535',
      database: 'postgres',
    });
    expect(command).toMatch(/git checkout --detach a{40} &&\ncd deploy\/compose/);
    expect(command).toContain('openssl rand -hex 32');
    expect(command).toContain('COMPOSE_FILE=compose.yaml:compose.postgres.yaml');
    expect(command).toContain('EX_UI_PORT=65535');
    execFileSync('bash', ['-n'], { input: command });
  });

  it('keeps SQLite when changing only the host port', () => {
    const { command } = buildInstallCommand({ ...base, port: '12053' });
    expect(command).toContain('EX_UI_PORT=12053');
    expect(command).not.toContain('postgres');
  });

  it('ignores inactive Compose fields and starts the native panel next to its Xray binary', () => {
    const { command } = buildInstallCommand({
      ...base,
      method: 'native',
      database: 'postgres',
      port: '',
    });
    expect(command).not.toMatch(/postgres|\.env|docker compose/);
    expect(command).toMatch(
      /npm run build[\s\S]*CGO_ENABLED=1 go build -o build\/x-ui \.[\s\S]*\.\/DockerInit.sh arm64 &&\ncd build &&[\s\S]*\.\/x-ui$/,
    );
    execFileSync('bash', ['-n'], { input: command });
  });
});

describe('published image installation', () => {
  it.each(['sqlite', 'postgres'] as const)('pins the RC without building for %s', (database) => {
    const { command } = buildInstallCommand({
      method: 'image',
      database,
      port: '12553',
      commit: 'inactive',
    });
    expect(command).toContain('ghcr.io/ekho/ex-ui:0.1.0-rc.1');
    expect(command).toContain('EX_UI_PORT=12553');
    expect(command).toContain('docker compose up -d --no-build');
    expect(command).not.toMatch(/git clone|--build|:(latest|stable)\b/);
    if (database === 'postgres') {
      expect(command).toContain('compose.postgres.yaml');
      expect(command).toContain('openssl rand -hex 32');
    } else {
      expect(command).not.toContain('postgres');
    }
    execFileSync('bash', ['-n'], { input: command });
  });
});
