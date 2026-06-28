import { distanceBetween, transformPath, withinSheet } from './geometry.js';

const REQUEST_FIELDS = ['schemaVersion', 'jobId', 'mode', 'seed', 'cancellationToken', 'sheets', 'spacing', 'parts'];
const EPSILON = 1e-7;

export function validateRequest(request) {
  rejectUnknown(request, REQUEST_FIELDS);
  if (request.schemaVersion !== 1) throw new Error('schemaVersion must be 1');
  if (!['fast', 'fine'].includes(request.mode)) throw new Error('mode must be fast or fine');
  assertFiniteNumber(request.spacing, 'spacing');
  const seen = new Set();
  for (const part of request.parts || []) {
    if (seen.has(part.id)) throw new Error(`duplicate part ${part.id}`);
    seen.add(part.id);
    assertPolygon(part.outer, `part ${part.id} outer`);
  }
  for (const sheet of request.sheets || []) {
    ['thickness', 'width', 'height', 'margin'].forEach((field) => assertFiniteNumber(sheet[field], `sheet ${field}`));
  }
  return request;
}

export function validateResult(request, result) {
  validateRequest(request);
  const issues = [];
  if (result.schemaVersion !== 1) issues.push(issue('schema_version', 'Result schemaVersion must be 1'));
  if (result.jobId !== request.jobId) issues.push(issue('job_id', 'Result jobId does not match request'));

  const partById = new Map(request.parts.map((part) => [part.id, part]));
  const placements = result.placements || [];
  const placementById = new Map(placements.map((placement) => [placement.partId, placement]));
  for (const part of request.parts) {
    if (!placementById.has(part.id)) issues.push(issue('missing_placement', `Missing placement for ${part.id}`));
  }

  const transformed = [];
  for (const placement of placements) {
    const part = partById.get(placement.partId);
    if (!part) {
      issues.push(issue('unknown_part', `Unknown part ${placement.partId}`));
      continue;
    }
    if (placement.mirrored) issues.push(issue('mirroring_not_allowed', `Mirroring is not allowed for ${placement.partId}`));
    const resultSheet = (result.sheets || [])[placement.sheetIndex];
    const sheet = hasSheetGeometry(resultSheet) ? resultSheet : request.sheets[placement.sheetIndex];
    if (!sheet) {
      issues.push(issue('unknown_sheet', `Unknown sheet ${placement.sheetIndex}`));
      continue;
    }
    const envelope = part.dogboneEnvelope || 0;
    const placed = transformPath(part.outer, placement);
    const boundsPath = envelope > 0
      ? placed.map(([x, y]) => [x + Math.sign(x - placement.x) * envelope, y + Math.sign(y - placement.y) * envelope])
      : placed;
    if (!withinSheet(boundsPath, sheet)) issues.push(issue('sheet_bounds', `${placement.partId} violates sheet bounds`));
    transformed.push({ partId: placement.partId, path: placed, sheetIndex: placement.sheetIndex });
  }

  for (let i = 0; i < transformed.length; i += 1) {
    for (let j = i + 1; j < transformed.length; j += 1) {
      if (transformed[i].sheetIndex !== transformed[j].sheetIndex) continue;
      if (distanceBetween(transformed[i].path, transformed[j].path) + EPSILON < request.spacing) {
        issues.push(issue('part_spacing', `${transformed[i].partId} and ${transformed[j].partId} are too close`));
      }
    }
  }

  return issues;
}

function rejectUnknown(object, allowed) {
  for (const key of Object.keys(object)) {
    if (!allowed.includes(key)) throw new Error(`unknown field ${key}`);
  }
}

function assertPolygon(path, label) {
  if (!Array.isArray(path) || path.length < 3) throw new Error(`${label} must have at least three points`);
  for (const point of path) {
    if (!Array.isArray(point) || point.length !== 2) throw new Error(`${label} point must be [x,y]`);
    assertFiniteNumber(point[0], `${label} x`);
    assertFiniteNumber(point[1], `${label} y`);
  }
}

function assertFiniteNumber(value, label) {
  if (typeof value !== 'number' || !Number.isFinite(value)) throw new Error(`${label} must be finite`);
}

function issue(code, message) {
  return { code, message };
}

function hasSheetGeometry(sheet) {
  return sheet &&
    typeof sheet.width === 'number' &&
    typeof sheet.height === 'number' &&
    typeof sheet.margin === 'number';
}
