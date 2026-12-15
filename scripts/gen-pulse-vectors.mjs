// Regenerates the stage-pulse parity vectors shared by the JS and Swift tests.
//
//   node scripts/gen-pulse-vectors.mjs
//
// Writes the same JSON to test/pulse-vectors.json (checked by
// test/pulse.test.js) and to the Swift fixtures (checked by StagePulseTests).
// Run it after any deliberate change to lyricPulse or smoothPulse, then make
// the Swift port match.

import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { buildPulseVectors } from '../test/pulse-vectors-build.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const json = JSON.stringify(buildPulseVectors(), null, 2) + '\n';
for (const rel of ['test/pulse-vectors.json', 'tvos/Bar4BarCore/Tests/Bar4BarCoreTests/Fixtures/pulse-vectors.json']) {
  writeFileSync(join(root, rel), json);
  console.log('wrote', rel);
}
