import test from 'node:test';
import assert from 'node:assert/strict';
import { nest } from '../../marine_plywood_nesting/ui/nesting/engine.js';
import { validateRequest, validateResult } from '../../marine_plywood_nesting/ui/nesting/validator.js';

test('generated rectangle sets either validate or report oversized input', () => {
  for (let seed = 1; seed <= 200; seed += 1) {
    const parts = Array.from({ length: 5 }, (_, index) => {
      const width = 8 + ((seed * (index + 3)) % 22);
      const height = 8 + ((seed * (index + 5)) % 18);
      return { id: `P${index}`, thickness: 18, outer: [[0, 0], [width, 0], [width, height], [0, height]], holes: [], dogboneEnvelope: index % 2 };
    });
    const input = validateRequest({
      schemaVersion: 1,
      jobId: `job-${seed}`,
      mode: seed % 2 === 0 ? 'fast' : 'fine',
      seed,
      cancellationToken: `cancel-${seed}`,
      sheets: [{ thickness: 18, width: 120, height: 120, margin: 2 }],
      spacing: 6,
      parts
    });

    const result = nest(input);
    assert.deepEqual(validateResult(input, result), []);
  }
});
