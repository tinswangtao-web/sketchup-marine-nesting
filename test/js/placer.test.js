import test from 'node:test';
import assert from 'node:assert/strict';
import { candidateRotations, placeParts } from '../../marine_plywood_nesting/ui/nesting/placer.js';
import { validateRequest, validateResult } from '../../marine_plywood_nesting/ui/nesting/validator.js';

function request(overrides = {}) {
  return validateRequest({
    schemaVersion: 1,
    jobId: 'job-place',
    mode: 'fast',
    seed: 7,
    cancellationToken: 'cancel-place',
    sheets: [{ thickness: 18, width: 70, height: 50, margin: 2 }],
    spacing: 6,
    parts: [
      { id: 'B', thickness: 18, outer: [[0, 0], [25, 0], [25, 20], [0, 20]], holes: [], dogboneEnvelope: 0 },
      { id: 'A', thickness: 18, outer: [[0, 0], [20, 0], [20, 20], [0, 20]], holes: [], dogboneEnvelope: 0 }
    ],
    ...overrides
  });
}

test('generates stable edge-direction rotations without mirroring', () => {
  assert.deepEqual(candidateRotations([[0, 0], [30, 0], [30, 10], [0, 10]], 'fast'), [0, 90]);
  assert.ok(candidateRotations([[0, 0], [30, 0], [30, 10], [0, 10]], 'fine').includes(5));
});

test('places rectangles deterministically with valid spacing', () => {
  const input = request();
  const first = placeParts(input);
  const second = placeParts(input);

  assert.deepEqual(first, second);
  assert.deepEqual(validateResult(input, first), []);
  assert.equal(new Set(first.placements.map((placement) => placement.partId)).size, input.parts.length);
  assert.equal(first.placements.some((placement) => placement.mirrored), false);
});

test('creates additional sheets on overflow and keeps thickness groups separate', () => {
  const input = request({
    sheets: [
      { thickness: 18, width: 36, height: 36, margin: 2 },
      { thickness: 12, width: 36, height: 36, margin: 2 }
    ],
    parts: [
      { id: 'A', thickness: 18, outer: [[0, 0], [20, 0], [20, 20], [0, 20]], holes: [], dogboneEnvelope: 0 },
      { id: 'B', thickness: 18, outer: [[0, 0], [20, 0], [20, 20], [0, 20]], holes: [], dogboneEnvelope: 0 },
      { id: 'C', thickness: 12, outer: [[0, 0], [20, 0], [20, 20], [0, 20]], holes: [], dogboneEnvelope: 0 }
    ]
  });

  const result = placeParts(input);

  assert.equal(result.sheets.length, 3);
  assert.equal(result.sheets.filter((sheet) => sheet.thickness === 18).length, 2);
  assert.deepEqual(validateResult(input, result), []);
});

test('uses maxrect free rectangles to backfill usable space on one sheet', () => {
  const input = request({
    sheets: [{ thickness: 18, width: 100, height: 100, margin: 0 }],
    spacing: 0,
    parts: [
      { id: 'A', thickness: 18, outer: [[0, 0], [60, 0], [60, 60], [0, 60]], holes: [], dogboneEnvelope: 0 },
      { id: 'C', thickness: 18, outer: [[0, 0], [60, 0], [60, 40], [0, 40]], holes: [], dogboneEnvelope: 0 },
      { id: 'B', thickness: 18, outer: [[0, 0], [40, 0], [40, 50], [0, 50]], holes: [], dogboneEnvelope: 0 }
    ]
  });

  const result = placeParts(input);

  assert.equal(result.sheets.length, 1);
  assert.deepEqual(validateResult(input, result), []);
});

test('throws when a part is larger than every usable sheet rotation', () => {
  const input = request({
    parts: [
      { id: 'HUGE', thickness: 18, outer: [[0, 0], [200, 0], [200, 20], [0, 20]], holes: [], dogboneEnvelope: 0 }
    ]
  });

  assert.throws(() => placeParts(input), /larger than usable sheet/);
});
