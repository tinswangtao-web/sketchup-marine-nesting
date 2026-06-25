import test from 'node:test';
import assert from 'node:assert/strict';
import { rotate, scalePath, unscalePath, offset, overlaps, withinSheet, distanceBetween } from '../../marine_plywood_nesting/ui/nesting/geometry.js';

test('scales millimetres to integer clipper units and back', () => {
  const path = [[1.2345, 2.5], [3, 4]];

  assert.deepEqual(scalePath(path), [{ X: 12345, Y: 25000 }, { X: 30000, Y: 40000 }]);
  assert.deepEqual(unscalePath(scalePath(path)), path);
});

test('rotates arbitrary-angle polygons around origin', () => {
  const rotated = rotate([[10, 0]], 90);

  assert.ok(Math.abs(rotated[0][0]) < 1e-9);
  assert.ok(Math.abs(rotated[0][1] - 10) < 1e-9);
});

test('offset expands polygon bounds and remains inside sheet margin', () => {
  const expanded = offset([[10, 10], [20, 10], [20, 20], [10, 20]], 3);

  assert.deepEqual(expanded, [[7, 7], [23, 7], [23, 23], [7, 23]]);
  assert.equal(withinSheet(expanded, { width: 100, height: 100, margin: 2 }), true);
});

test('detects true polygon overlap beyond bounding boxes', () => {
  const concaveL = [[0, 0], [40, 0], [40, 10], [10, 10], [10, 40], [0, 40]];
  const squareInMissingCorner = [[20, 20], [35, 20], [35, 35], [20, 35]];
  const intersectingSquare = [[5, 5], [15, 5], [15, 15], [5, 15]];

  assert.equal(overlaps(concaveL, squareInMissingCorner), false);
  assert.equal(overlaps(concaveL, intersectingSquare), true);
});

test('computes zero and positive polygon separation', () => {
  const a = [[0, 0], [10, 0], [10, 10], [0, 10]];
  const b = [[15, 0], [25, 0], [25, 10], [15, 10]];
  const c = [[5, 5], [12, 5], [12, 12], [5, 12]];

  assert.equal(distanceBetween(a, c), 0);
  assert.equal(distanceBetween(a, b), 5);
});
