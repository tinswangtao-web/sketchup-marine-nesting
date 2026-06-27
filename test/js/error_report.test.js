import test from 'node:test';
import assert from 'node:assert/strict';
import { renderIssueReport, createDialogState } from '../../marine_plywood_nesting/ui/app.js';

test('renders actionable issue fields without raw backtraces', () => {
  const html = renderIssueReport([
    {
      severity: 'blocking',
      code: 'double_sided_pocket',
      partId: 'P-123',
      name: 'Bulkhead',
      instancePath: ['12', '44'],
      message: 'Both faces have pocket geometry',
      suggestion: 'Move machining to one face',
      backtrace: ['secret.rb:1']
    }
  ]);

  assert.match(html, /double_sided_pocket/);
  assert.match(html, /P-123/);
  assert.match(html, /Bulkhead/);
  assert.match(html, /12\/44/);
  assert.match(html, /Move machining to one face/);
  assert.doesNotMatch(html, /secret\.rb/);
  assert.match(html, /data-part-id="P-123"/);
});

test('renders exception summary without stack frames', () => {
  const html = renderIssueReport([
    {
      severity: 'blocking',
      code: 'analysis_failed',
      message: 'Analysis failed: ArgumentError: wrong number of arguments',
      suggestion: 'Open SketchUp Ruby Console for details.',
      backtrace: ['plugin.rb:10:in bad']
    }
  ]);

  assert.match(html, /ArgumentError/);
  assert.doesNotMatch(html, /plugin\.rb:10/);
});

test('export failure leaves preview mode and stores report', () => {
  const state = createDialogState();
  state.analysisReady({ parts: [{ id: 'P1' }], issues: [] });
  state.nestingStarted('job-1');
  state.nestingComplete({ jobId: 'job-1', placements: [] });
  state.previewBuilt({ id: 'preview-1' });

  state.exportFailed({
    issues: [{ code: 'sheet_bounds', message: 'Part violates sheet margin' }]
  });

  assert.equal(state.mode(), 'previewed');
  assert.equal(state.exportEnabled(), true);
  assert.match(state.issueReport(), /sheet_bounds/);
});
