import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';

const require = createRequire(import.meta.url);
const source = require.resolve('clipper-lib/clipper.js');
const target = join('marine_plywood_nesting', 'ui', 'nesting', 'vendor', 'clipper.js');

await mkdir(dirname(target), { recursive: true });
const sourceText = await readFile(source, 'utf8');
const offlineText = sourceText.replaceAll(/https?:\/\/\S+/g, '[offline reference removed]');
await writeFile(target, offlineText);
console.log(`built ${target}`);
