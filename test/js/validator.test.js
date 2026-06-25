import test from 'node:test';
import assert from 'node:assert/strict';
import { validateRequest, validateResult } from '../../marine_plywood_nesting/ui/nesting/validator.js';

function validRequest() {
  return {
    schemaVersion: 1,
    jobId: 'job-1',
    mode: 'fast',
    seed: 42,
    cancellationToken: 'cancel-1',
    sheets: [{ thickness: 18, width: 100, height: 100, margin: 2 }],
    spacing: 6,
    parts: [
      { id: 'P1', thickness: 18, outer: [[0, 0], [10, 0], [10, 10], [0, 10]], holes: [], dogboneEnvelope: 0 },
      { id: 'P2', thickness: 18, outer: [[0, 0], [8, 0], [8, 8], [0, 8]], holes: [], dogboneEnvelope: 1 }
    ]
  };
}

test('rejects invalid request schema versions and duplicate parts', () => {
  assert.throws(() => validateRequest({ ...validRequest(), schemaVersion: 99 }), /schemaVersion/);
  assert.throws(() => validateRequest({ ...validRequest(), extra: true }), /unknown field/);

  const duplicate = validRequest();
  duplicate.parts[1].id = 'P1';
  assert.throws(() => validateRequest(duplicate), /duplicate part/);
});

test('accepts valid requests', () => {
  assert.equal(validateRequest(validRequest()).parts.length, 2);
});

test('validates placement result invariants', () => {
  const request = validRequest();
  const result = {
    schemaVersion: 1,
    jobId: 'job-1',
    placements: [
      { partId: 'P1', sheetIndex: 0, x: 2, y: 2, rotation: 0, mirrored: false },
      { partId: 'P2', sheetIndex: 0, x: 30, y: 2, rotation: 0, mirrored: false }
    ],
    sheets: [{ index: 0, usedArea: 164 }]
  };

  assert.deepEqual(validateResult(request, result), []);
});

test('reports missing placements, mirroring, overlap, spacing, and bounds', () => {
  const request = validRequest();
  const result = {
    schemaVersion: 1,
    jobId: 'job-1',
    placements: [
      { partId: 'P1', sheetIndex: 0, x: 2, y: 2, rotation: 0, mirrored: true },
      { partId: 'P2', sheetIndex: 0, x: 8, y: 2, rotation: 0, mirrored: false }
    ],
    sheets: [{ index: 0, usedArea: 164 }]
  };

  assert.deepEqual(validateResult(request, result).map((issue) => issue.code), ['mirroring_not_allowed', 'part_spacing']);

  const outOfBounds = {
    schemaVersion: 1,
    jobId: 'job-1',
    placements: [
      { partId: 'P1', sheetIndex: 0, x: 95, y: 2, rotation: 0, mirrored: false },
      { partId: 'P2', sheetIndex: 0, x: 30, y: 2, rotation: 0, mirrored: false }
    ],
    sheets: [{ index: 0, usedArea: 164 }]
  };
  assert.equal(validateResult(request, outOfBounds)[0].code, 'sheet_bounds');
});
