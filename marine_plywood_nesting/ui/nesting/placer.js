import { rotate } from './geometry.js';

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
  const cursors = new Map();
  const placements = [];

  for (const part of parts) {
    if (isCancelled?.()) throw new Error(`job ${request.jobId} cancelled`);
    const spec = request.sheets.find((sheet) => sheet.thickness === part.thickness);
    if (!spec) throw new Error(`no sheet for thickness ${part.thickness}`);

    const candidate = bestOrientation(part, spec, request.mode);
    if (!candidate) throw new Error(`part ${part.id} is larger than usable sheet`);

    let sheetIndex = findOpenSheet(sheets, spec.thickness);
    if (sheetIndex === -1) sheetIndex = createSheet(sheets, cursors, spec);
    let placement = tryPlaceOnSheet(part, candidate, spec, sheets[sheetIndex], cursors.get(sheetIndex), request.spacing);
    if (!placement) {
      sheetIndex = createSheet(sheets, cursors, spec);
      placement = tryPlaceOnSheet(part, candidate, spec, sheets[sheetIndex], cursors.get(sheetIndex), request.spacing);
    }
    if (!placement) throw new Error(`part ${part.id} is larger than usable sheet`);

    placement.sheetIndex = sheetIndex;
    placements.push(placement);
    progress?.({ jobId: request.jobId, placed: placements.length, total: request.parts.length });
  }

  return {
    schemaVersion: 1,
    jobId: request.jobId,
    placements: placements.sort((a, b) => a.partId.localeCompare(b.partId)),
    sheets: sheets.map((sheet, index) => ({ ...sheet, index, usedArea: usedArea(placements, index, request.parts) }))
  };
}

function sortedParts(parts) {
  return [...parts].sort((a, b) => (area(b.outer) - area(a.outer)) || a.id.localeCompare(b.id));
}

function bestOrientation(part, spec, mode) {
  return candidateRotations(part.outer, mode).map((rotation) => {
    const path = rotate(part.outer, rotation);
    const box = bounds(path);
    return { rotation, minX: box.minX, minY: box.minY, width: box.maxX - box.minX, height: box.maxY - box.minY };
  }).find((candidate) => (
    candidate.width <= spec.width - (spec.margin * 2) &&
    candidate.height <= spec.height - (spec.margin * 2)
  ));
}

function tryPlaceOnSheet(part, candidate, spec, sheet, cursor, spacing) {
  if (cursor.x + candidate.width > spec.width - spec.margin) {
    cursor.x = spec.margin;
    cursor.y += cursor.rowHeight + spacing;
    cursor.rowHeight = 0;
  }
  if (cursor.y + candidate.height > spec.height - spec.margin) return null;

  const placement = {
    partId: part.id,
    sheetIndex: sheet.index,
    x: cursor.x - candidate.minX,
    y: cursor.y - candidate.minY,
    rotation: candidate.rotation,
    mirrored: false
  };
  cursor.x += candidate.width + spacing;
  cursor.rowHeight = Math.max(cursor.rowHeight, candidate.height);
  return placement;
}

function findOpenSheet(sheets, thickness) {
  return sheets.findIndex((sheet) => sheet.thickness === thickness);
}

function createSheet(sheets, cursors, spec) {
  const index = sheets.length;
  sheets.push({ index, thickness: spec.thickness, width: spec.width, height: spec.height, margin: spec.margin });
  cursors.set(index, { x: spec.margin, y: spec.margin, rowHeight: 0 });
  return index;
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
