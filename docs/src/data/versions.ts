import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

/** A field of a package's pubspec.yaml in this checkout, read when the site is built from docs/. */
function pubspec(name: 'dartpollo' | 'dartpollo_generator', field: RegExp): string {
  const value = field.exec(readFileSync(resolve('..', 'packages', name, 'pubspec.yaml'), 'utf8'))?.[1];
  if (!value) throw new Error(`packages/${name}/pubspec.yaml has no ${field}`);
  return value;
}

export const generatorVersion = pubspec('dartpollo_generator', /^version:\s*(\S+)/m);
export const runtimeVersion = pubspec('dartpollo', /^version:\s*(\S+)/m);
export const dartConstraint = pubspec('dartpollo_generator', /^\s+sdk:\s*['"]?([^'"\s]+)/m);
