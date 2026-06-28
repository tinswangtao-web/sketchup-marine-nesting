import { rotate } from './geometry.js';

const EPSILON = 1e-7;

export function candidateRotations(path, mode = 'fast') {
  const base = new Set([0, 90]);
  for (let index = 0; index < path.length; index += 1) {
    const [x1, y1] = path[index];
    const [x2, y2] = path[(index + 1) % path.length];
    const angle = normalizeAngle(Math.atan2(y2 - y1, x2 - x1) * 180 / Math.PI);
    base.add(angle);
    base.add(normalizeAngle(angle + 90));
  }
  const sorted = [...base].sort((a, b) => a - b).slice(0, mode === 'fast' ? 24 : undefined);
  if (mode !== 'fine') return sorted;
  const refined = new Set(sorted);
  for (const angle of sorted) {
    for (const delta of [5, -5, 2, -2, 1, -1, 0.25, -0.25]) {
      refined.add(normalizeAngle(angle + delta));
    }
  }
  return [...refined].sort((a, b) => a - b);
}

export function placeParts(request, order = null, progress = null, isCancelled = null) {
  const parts = order || sortedParts(request.parts);
  const sheets = [];
  const placements = [];

  for (const part of parts) {
    if (isCancelled?.()) throw new Error(`job ${request.jobId} cancelled`);
    const spec = request.sheets.find((sheet) => sheet.thickness === part.thickness);
    if (!spec) throw new Error(`no sheet for thickness ${part.thickness}`);

    const candidates = orientationCandidates(part, spec, request.mode);
    if (candidates.length === 0) throw new Error(`part ${part.id} is larger than usable sheet`);

    let placement = tryPlaceOnExistingSheets(part, candidates, sheets, spec.thickness, request.spacing);
    if (!placement) {
      const sheet = createSheet(sheets, spec);
      placement = tryPlaceOnSheet(part, candidates, sheet, request.spacing);
    }
    if (!placement) throw new Error(`part ${part.id} is larger than usable sheet`);

    placements.push(placement);
    progress?.({ jobId: request.jobId, placed: placements.length, total: request.parts.length });
  }

  return {
    schemaVersion: 1,
    jobId: request.jobId,
    placements: placements.sort((a, b) => a.partId.localeCompare(b.partId)),
    sheets: sheets.map((sheet, index) => ({
      index,
      thickness: sheet.thickness,
      width: sheet.width,
      height: sheet.height,
      margin: sheet.margin,
      usedArea: usedArea(placements, index, request.parts)
    }))
  };
}

function sortedParts(parts) {
  return [...parts].sort((a, b) => (area(b.outer) - area(a.outer)) || a.id.localeCompare(b.id));
}

function orientationCandidates(part, spec, mode) {
  const envelope = part.dogboneEnvelope || 0;
  return candidateRotations(part.outer, mode).map((rotation) => {
    const path = rotate(part.outer, rotation);
    const envelopePath = path.map(([x, y]) => [
      x + (Math.sign(x) * envelope),
      y + (Math.sign(y) * envelope)
    ]);
    const box = bounds(envelopePath);
    return { rotation, minX: box.minX, minY: box.minY, width: box.maxX - box.minX, height: box.maxY - box.minY };
  }).filter((candidate) => (
    candidate.width <= spec.width - (spec.margin * 2) &&
    candidate.height <= spec.height - (spec.margin * 2)
  ));
}

function tryPlaceOnExistingSheets(part, candidates, sheets, thickness, spacing) {
  const sheetIndices = sheets
    .map((sheet, index) => [sheet, index])
    .filter(([sheet]) => sheet.thickness === thickness)
    .map(([, index]) => index);
  let best = null;
  for (const index of sheetIndices) {
    const placement = candidateForSheet(part, candidates, sheets[index], spacing);
    if (!placement) continue;
    if (!best || compareScore(placement.score, best.score) < 0) best = placement;
  }
  if (!best) return null;

  commitPlacement(sheets[best.sheetIndex], best.rect, spacing);
  return placementPayload(part, best);
}

function tryPlaceOnSheet(part, candidates, sheet, spacing) {
  const placement = candidateForSheet(part, candidates, sheet, spacing);
  if (!placement) return null;

  commitPlacement(sheet, placement.rect, spacing);
  return placementPayload(part, placement);
}

function candidateForSheet(part, candidates, sheet, spacing) {
  let best = null;
  for (const freeRect of sheet.freeRects) {
    for (const anchor of ['LB', 'RB', 'LT', 'RT']) {
      for (const candidate of candidates) {
        if (candidate.width > rectWidth(freeRect) + EPSILON || candidate.height > rectHeight(freeRect) + EPSILON) continue;
        const rect = anchorRect(freeRect, candidate.width, candidate.height, anchor);
        const updatedFreeRects = updateFreeRects(sheet.freeRects, rect, spacing);
        const score = placementScore(rect, freeRect, updatedFreeRects, sheet.index);
        const placement = { part, sheetIndex: sheet.index, rect, candidate, score };
        if (!best || compareScore(score, best.score) < 0) best = placement;
      }
    }
  }
  return best;
}

function placementPayload(part, placement) {
  const { rect, candidate } = placement;
  return {
    partId: part.id,
    sheetIndex: placement.sheetIndex,
    x: rect.minX - candidate.minX,
    y: rect.minY - candidate.minY,
    rotation: candidate.rotation,
    mirrored: false
  };
}

function createSheet(sheets, spec) {
  const index = sheets.length;
  const sheet = {
    index,
    thickness: spec.thickness,
    width: spec.width,
    height: spec.height,
    margin: spec.margin,
    freeRects: [{ minX: spec.margin, minY: spec.margin, maxX: spec.width - spec.margin, maxY: spec.height - spec.margin }]
  };
  sheets.push(sheet);
  return sheet;
}

function commitPlacement(sheet, rect, spacing) {
  sheet.freeRects = updateFreeRects(sheet.freeRects, rect, spacing);
}

function updateFreeRects(freeRects, rect, spacing) {
  const blocker = inflateRect(rect, spacing);
  const pieces = [];
  for (const freeRect of freeRects) {
    pieces.push(...splitFreeRect(freeRect, blocker));
  }
  return pruneFreeRects(pieces);
}

function splitFreeRect(freeRect, blocker) {
  if (!rectsOverlap(freeRect, blocker)) return [freeRect];
  return [
    { minX: freeRect.minX, minY: freeRect.minY, maxX: blocker.minX, maxY: freeRect.maxY },
    { minX: blocker.maxX, minY: freeRect.minY, maxX: freeRect.maxX, maxY: freeRect.maxY },
    { minX: freeRect.minX, minY: freeRect.minY, maxX: freeRect.maxX, maxY: blocker.minY },
    { minX: freeRect.minX, minY: blocker.maxY, maxX: freeRect.maxX, maxY: freeRect.maxY }
  ].filter(validRect);
}

function pruneFreeRects(freeRects) {
  return freeRects.filter((rect, index) => validRect(rect) && !freeRects.some((other, otherIndex) => (
    index !== otherIndex && containsRect(other, rect)
  )));
}

function anchorRect(freeRect, width, height, anchor) {
  const x = anchor.includes('R') ? freeRect.maxX - width : freeRect.minX;
  const y = anchor.includes('T') ? freeRect.maxY - height : freeRect.minY;
  return { minX: x, minY: y, maxX: x + width, maxY: y + height };
}

function placementScore(rect, freeRect, updatedFreeRects, sheetIndex) {
  const leftoverWidth = rectWidth(freeRect) - rectWidth(rect);
  const leftoverHeight = rectHeight(freeRect) - rectHeight(rect);
  return [
    sheetIndex,
    rectArea(freeRect) - rectArea(rect),
    Math.min(leftoverWidth, leftoverHeight),
    Math.max(leftoverWidth, leftoverHeight),
    updatedFreeRects.length,
    -largestFreeArea(updatedFreeRects),
    rect.minY,
    rect.minX
  ];
}

function compareScore(left, right) {
  for (let index = 0; index < left.length; index += 1) {
    if (left[index] < right[index]) return -1;
    if (left[index] > right[index]) return 1;
  }
  return 0;
}

function inflateRect(rect, distance) {
  return { minX: rect.minX - distance, minY: rect.minY - distance, maxX: rect.maxX + distance, maxY: rect.maxY + distance };
}

function rectsOverlap(left, right) {
  return left.minX < right.maxX && left.maxX > right.minX && left.minY < right.maxY && left.maxY > right.minY;
}

function containsRect(outer, inner) {
  return outer.minX <= inner.minX && outer.minY <= inner.minY && outer.maxX >= inner.maxX && outer.maxY >= inner.maxY;
}

function validRect(rect) {
  return rectWidth(rect) > EPSILON && rectHeight(rect) > EPSILON;
}

function rectWidth(rect) {
  return rect.maxX - rect.minX;
}

function rectHeight(rect) {
  return rect.maxY - rect.minY;
}

function rectArea(rect) {
  return rectWidth(rect) * rectHeight(rect);
}

function largestFreeArea(freeRects) {
  return freeRects.reduce((largest, rect) => Math.max(largest, rectArea(rect)), 0);
}

function usedArea(placements, sheetIndex, parts) {
  const partById = new Map(parts.map((part) => [part.id, part]));
  return placements
    .filter((placement) => placement.sheetIndex === sheetIndex)
    .reduce((sum, placement) => sum + Math.abs(area(partById.get(placement.partId).outer)), 0);
}

function area(path) {
  return path.reduce((sum, [x1, y1], index) => {
    const [x2, y2] = path[(index + 1) % path.length];
    return sum + ((x1 * y2) - (x2 * y1));
  }, 0) / 2;
}

function bounds(path) {
  return path.reduce((box, [x, y]) => ({
    minX: Math.min(box.minX, x),
    minY: Math.min(box.minY, y),
    maxX: Math.max(box.maxX, x),
    maxY: Math.max(box.maxY, y)
  }), { minX: Infinity, minY: Infinity, maxX: -Infinity, maxY: -Infinity });
}

function normalizeAngle(angle) {
  const normalized = ((angle % 180) + 180) % 180;
  return Math.abs(normalized) < 1e-9 ? 0 : Number(normalized.toFixed(6));
}
