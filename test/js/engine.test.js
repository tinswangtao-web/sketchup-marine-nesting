import test from 'node:test';
import assert from 'node:assert/strict';
import { nest } from '../../marine_plywood_nesting/ui/nesting/engine.js';
import { createWorkerEngine } from '../../marine_plywood_nesting/ui/nesting/worker.js';
import { validateRequest, validateResult } from '../../marine_plywood_nesting/ui/nesting/validator.js';

function request(mode = 'fast') {
  return validateRequest({
    schemaVersion: 1,
    jobId: `job-${mode}`,
    mode,
    seed: 42,
    cancellationToken: `cancel-${mode}`,
    sheets: [{ thickness: 18, width: 100, height: 100, margin: 2 }],
    spacing: 6,
    parts: [
      { id: 'P1', thickness: 18, outer: [[0, 0], [30, 0], [30, 12], [0, 12]], holes: [[[5, 2], [8, 2], [8, 5], [5, 5]]], dogboneEnvelope: 0 },
      { id: 'P2', thickness: 18, outer: [[0, 0], [20, 0], [20, 20], [0, 20]], holes: [], dogboneEnvelope: 0 },
      { id: 'P3', thickness: 18, outer: [[0, 0], [10, 0], [10, 30], [0, 30]], holes: [], dogboneEnvelope: 0 }
    ]
  });
}

test('fast and fine nesting are deterministic for fixed seeds', () => {
  const fast = request('fast');
  const fine = request('fine');

  assert.deepEqual(nest(fast), nest(fast));
  assert.deepEqual(nest(fine), nest(fine));
  assert.deepEqual(validateResult(fast, nest(fast)), []);
  assert.deepEqual(validateResult(fine, nest(fine)), []);
});

test('worker reports progress and can cancel jobs cooperatively', async () => {
  const worker = createWorkerEngine();
  const progress = [];
  worker.onProgress((event) => progress.push(event));
  worker.start(request('fine'));
  worker.cancel('job-fine');

  await assert.rejects(worker.result(), /cancelled/);
  assert.equal(progress.some((event) => event.jobId === 'job-fine'), true);
});
