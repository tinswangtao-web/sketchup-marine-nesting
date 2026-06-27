import test from 'node:test';
import assert from 'node:assert/strict';
import { createDialogState, initializeDialog } from '../../marine_plywood_nesting/ui/app.js';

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

test('dialog analyze button calls SketchUp and enables nesting after analysis result', () => {
  const calls = [];
  const document = fakeDocument();
  const state = createDialogState();

  initializeDialog({
    document,
    state,
    sketchup: {
      analyze_selection: (payload) => calls.push(['analyze', JSON.parse(payload)])
    }
  });

  document.nodes.analyze.click();
  assert.equal(calls[0][0], 'analyze');
  assert.equal(document.nodes.quick.disabled, true);

  globalThis.MarineNesting.analysisResult({
    status: 'ready',
    parts: [{ id: 'P1', name: 'Panel', thickness: 18 }],
    issues: []
  });

  assert.equal(document.nodes.quick.disabled, false);
  assert.match(document.nodes.result.innerHTML, /P1/);
});

function fakeDocument() {
  const nodes = {
    analyze: fakeButton(),
    quick: fakeButton(),
    fine: fakeButton(),
    export: fakeButton(),
    edgeMargin: { value: '2' },
    partSpacing: { value: '6' },
    progress: { textContent: '' },
    result: { innerHTML: '' }
  };
  return {
    nodes,
    getElementById(id) {
      return {
        analyze: nodes.analyze,
        quick: nodes.quick,
        fine: nodes.fine,
        export: nodes.export,
        'edge-margin': nodes.edgeMargin,
        'part-spacing': nodes.partSpacing,
        progress: nodes.progress,
        result: nodes.result
      }[id];
    }
  };
}

function fakeButton() {
  return {
    disabled: true,
    listeners: {},
    addEventListener(name, callback) {
      this.listeners[name] = callback;
    },
    click() {
      this.listeners.click?.();
    }
  };
}
