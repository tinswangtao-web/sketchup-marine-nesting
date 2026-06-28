export const SCALE = 10000;
const EPSILON = 1e-7;

export function scalePath(path) {
  return path.map(([x, y]) => ({ X: Math.round(x * SCALE), Y: Math.round(y * SCALE) }));
}

export function unscalePath(path) {
  return path.map(({ X, Y }) => [X / SCALE, Y / SCALE]);
}

export function rotate(path, degrees) {
  const radians = degrees * Math.PI / 180;
  const cos = Math.cos(radians);
  const sin = Math.sin(radians);
  return path.map(([x, y]) => [normal((x * cos) - (y * sin)), normal((x * sin) + (y * cos))]);
}

export function translate(path, dx, dy) {
  return path.map(([x, y]) => [x + dx, y + dy]);
}

export function offset(path, distance) {
  const box = bounds(path);
  return [
    [box.minX - distance, box.minY - distance],
    [box.maxX + distance, box.minY - distance],
    [box.maxX + distance, box.maxY + distance],
    [box.minX - distance, box.maxY + distance]
  ];
}

export function withinSheet(path, sheet) {
  const box = bounds(path);
  return box.minX >= sheet.margin - EPSILON &&
    box.minY >= sheet.margin - EPSILON &&
    box.maxX <= sheet.width - sheet.margin + EPSILON &&
    box.maxY <= sheet.height - sheet.margin + EPSILON;
}

export function overlaps(a, b) {
  if (!boundsOverlap(bounds(a), bounds(b))) return false;
  if (a.some((point) => pointInPolygon(point, b, true))) return true;
  if (b.some((point) => pointInPolygon(point, a, true))) return true;
  return edges(a).some(([a1, a2]) => edges(b).some(([b1, b2]) => segmentsIntersect(a1, a2, b1, b2)));
}

export function distanceBetween(a, b) {
  if (overlaps(a, b)) return 0;
  let best = Infinity;
  for (const [a1, a2] of edges(a)) {
    for (const [b1, b2] of edges(b)) {
      best = Math.min(best, segmentDistance(a1, a2, b1, b2));
    }
  }
  return normal(best);
}

export function transformPath(path, placement) {
  return translate(rotate(path, placement.rotation || 0), placement.x || 0, placement.y || 0);
}

function bounds(path) {
  return path.reduce((box, [x, y]) => ({
    minX: Math.min(box.minX, x),
    minY: Math.min(box.minY, y),
    maxX: Math.max(box.maxX, x),
    maxY: Math.max(box.maxY, y)
  }), { minX: Infinity, minY: Infinity, maxX: -Infinity, maxY: -Infinity });
}

function boundsOverlap(a, b) {
  return a.minX <= b.maxX && a.maxX >= b.minX && a.minY <= b.maxY && a.maxY >= b.minY;
}

function edges(path) {
  return path.map((point, index) => [point, path[(index + 1) % path.length]]);
}

function pointInPolygon(point, polygon, boundaryInside = false) {
  let inside = false;
  for (const [a, b] of edges(polygon)) {
    if (pointOnSegment(point, a, b)) return boundaryInside;
    const crosses = (a[1] > point[1]) !== (b[1] > point[1]);
    if (crosses) {
      const x = ((b[0] - a[0]) * (point[1] - a[1]) / (b[1] - a[1])) + a[0];
      if (point[0] < x) inside = !inside;
    }
  }
  return inside;
}

function segmentsIntersect(a, b, c, d) {
  const o1 = orientation(a, b, c);
  const o2 = orientation(a, b, d);
  const o3 = orientation(c, d, a);
  const o4 = orientation(c, d, b);

  if (o1 !== o2 && o3 !== o4) return true;
  return pointOnSegment(c, a, b) || pointOnSegment(d, a, b) || pointOnSegment(a, c, d) || pointOnSegment(b, c, d);
}

function orientation(a, b, c) {
  const value = ((b[1] - a[1]) * (c[0] - b[0])) - ((b[0] - a[0]) * (c[1] - b[1]));
  if (Math.abs(value) < 1e-9) return 0;
  return value > 0 ? 1 : 2;
}

function pointOnSegment(p, a, b) {
  const cross = ((p[1] - a[1]) * (b[0] - a[0])) - ((p[0] - a[0]) * (b[1] - a[1]));
  if (Math.abs(cross) > 1e-9) return false;
  return p[0] >= Math.min(a[0], b[0]) - 1e-9 &&
    p[0] <= Math.max(a[0], b[0]) + 1e-9 &&
    p[1] >= Math.min(a[1], b[1]) - 1e-9 &&
    p[1] <= Math.max(a[1], b[1]) + 1e-9;
}

function segmentDistance(a, b, c, d) {
  return Math.min(
    pointSegmentDistance(a, c, d),
    pointSegmentDistance(b, c, d),
    pointSegmentDistance(c, a, b),
    pointSegmentDistance(d, a, b)
  );
}

function pointSegmentDistance(point, a, b) {
  const dx = b[0] - a[0];
  const dy = b[1] - a[1];
  if (dx === 0 && dy === 0) return Math.hypot(point[0] - a[0], point[1] - a[1]);
  const t = Math.max(0, Math.min(1, (((point[0] - a[0]) * dx) + ((point[1] - a[1]) * dy)) / ((dx * dx) + (dy * dy))));
  return Math.hypot(point[0] - (a[0] + (t * dx)), point[1] - (a[1] + (t * dy)));
}

function normal(value) {
  return Object.is(value, -0) || Math.abs(value) < 1e-12 ? 0 : value;
}
