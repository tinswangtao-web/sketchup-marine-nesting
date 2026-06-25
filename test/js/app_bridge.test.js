import test from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../../marine_plywood_nesting/ui/app.js';

test('starts engine and forwards progress/completion to SketchUp callback bridge', async () => {
  const calls = [];
  const app = createApp({
    sketchup: {
      nesting_progress: (payload) => calls.push(['progress', JSON.parse(payload)]),
      nesting_complete: (payload) => calls.push(['complete', JSON.parse(payload)])
    },
    engine: {
      start: async (request, callbacks) => {
        callbacks.progress({ jobId: request.jobId, placed: 1, total: 1 });
        return { schemaVersion: 1, jobId: request.jobId, placements: [], sheets: [] };
      }
    }
  });

  await app.start({ jobId: 'job-1' });

  assert.deepEqual(calls.map(([kind]) => kind), ['progress', 'complete']);
});

test('cancels active job and reports failures', async () => {
  const calls = [];
  let cancelled = false;
  const app = createApp({
    sketchup: {
      nesting_failed: (payload) => calls.push(JSON.parse(payload))
    },
    engine: {
      start: async () => {
        throw new Error(cancelled ? 'cancelled' : 'failed');
      },
      cancel: () => {
        cancelled = true;
      }
    }
  });

  const promise = app.start({ jobId: 'job-2' });
  app.cancel('job-2');
  await promise;

  assert.equal(calls[0].jobId, 'job-2');
  assert.equal(calls[0].message, 'cancelled');
});
