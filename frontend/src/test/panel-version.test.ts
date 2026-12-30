import { describe, it, expect } from 'vitest';
import { formatPanelVersion, isNewerProductRelease } from '@/lib/panel-version';

describe('formatPanelVersion', () => {
  it('adds a single v prefix to bare semantic versions', () => {
    expect(formatPanelVersion('3.4.0')).toBe('v3.4.0');
    expect(formatPanelVersion('2.6.5')).toBe('v2.6.5');
  });

  it('does not double up the v on already-prefixed tags', () => {
    expect(formatPanelVersion('v3.4.0')).toBe('v3.4.0');
    expect(formatPanelVersion('V3.4.0')).toBe('v3.4.0');
  });

  it('shows dev builds verbatim without a v prefix', () => {
    expect(formatPanelVersion('dev+1a2b3c4d')).toBe('dev+1a2b3c4d');
    expect(formatPanelVersion('dev')).toBe('dev');
  });

  it('returns empty for blank input and leaves unknown markers untouched', () => {
    expect(formatPanelVersion('')).toBe('');
    expect(formatPanelVersion(undefined)).toBe('');
    expect(formatPanelVersion('?')).toBe('?');
  });
});

it.each([
  ['0.10.0', '0.9.9', true],
  ['0.1.0-rc.12', '0.1.0-rc.2', true],
  ['1.0.0', '1.0.0-rc.5', true],
  ['1.0.0-rc.5', '1.0.0', false],
  ['0.1.1-rc.1', '0.1.0', true],
  ['0.1.0', '0.1.0', false],
  ['0.1.0', '0.1.0-dev', false],
  ['0.1.0', '0.0.1-rc.01', false],
  ['0.1.0', '00.0.1', false],
  ['1.0.0+build', '0.1.0', false],
  ['1.0.0', '', false],
] as const)(
  'compares ex-ui release %s against %s without treating dev or unknown labels as older',
  (latest, current, expected) => {
    expect(isNewerProductRelease(latest, current)).toBe(expected);
  },
);
