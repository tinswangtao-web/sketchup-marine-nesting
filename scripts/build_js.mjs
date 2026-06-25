import { mkdir, copyFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';

const require = createRequire(import.meta.url);
const source = require.resolve('clipper-lib/clipper.js');
const target = join('marine_plywood_nesting', 'ui', 'nesting', 'vendor', 'clipper.js');

await mkdir(dirname(target), { recursive: true });
await copyFile(source, target);
console.log(`built ${target}`);
