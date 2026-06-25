import test from 'node:test';
import assert from 'node:assert/strict';
import { createDialogState } from '../../marine_plywood_nesting/ui/app.js';

test('dialog state enables nesting only after valid analysis', () => {
  const state = createDialogState();

  assert.equal(state.quickEnabled(), false);
  assert.equal(state.exportEnabled(), false);

  state.analysisReady({ parts: [{ id: 'P1' }], issues: [] });
  assert.equal(state.quickEnabled(), true);
  assert.equal(state.fineEnabled(), true);
  assert.equal(state.exportEnabled(), false);
});

test('dialog state blocks analysis issues and preserves preview across new nesting', () => {
  const state = createDialogState();

  state.analysisBlocked({ issues: [{ code: 'unmatched_thickness' }] });
  assert.equal(state.quickEnabled(), false);

  state.analysisReady({ parts: [{ id: 'P1' }], issues: [] });
  state.nestingStarted('job-1');
  state.nestingComplete({ jobId: 'job-1', placements: [] });
  state.previewBuilt({ id: 'preview-1' });
  assert.equal(state.exportEnabled(), true);

  state.nestingStarted('job-2');
  assert.equal(state.exportEnabled(), false);
  assert.deepEqual(state.lastPreview(), { id: 'preview-1' });

  state.nestingComplete({ jobId: 'stale', placements: [] });
  assert.equal(state.mode(), 'nesting');
});

test('cutter-only change invalidates export but not visible preview', () => {
  const state = createDialogState();
  state.analysisReady({ parts: [{ id: 'P1' }], issues: [] });
  state.nestingStarted('job-1');
  state.nestingComplete({ jobId: 'job-1', placements: [] });
  state.previewBuilt({ id: 'preview-1' });

  state.cutterChanged();

  assert.equal(state.exportEnabled(), false);
  assert.deepEqual(state.lastPreview(), { id: 'preview-1' });
});
