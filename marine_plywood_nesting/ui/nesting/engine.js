import { placeParts } from './placer.js';

export function nest(request, options = {}) {
  if (request.mode === 'fine') {
    const orders = seededOrders(request.parts, request.seed, 4);
    let best = null;
    for (const order of orders) {
      const result = placeParts(request, order, options.onProgress, options.isCancelled);
      if (!best || score(result) < score(best)) best = result;
    }
    return best;
  }
  return placeParts(request, null, options.onProgress, options.isCancelled);
}

function seededOrders(parts, seed, count) {
  const orders = [[...parts].sort((a, b) => a.id.localeCompare(b.id))];
  let state = seed || 1;
  for (let i = 1; i < count; i += 1) {
    const copy = [...parts];
    for (let j = copy.length - 1; j > 0; j -= 1) {
      state = ((state * 1664525) + 1013904223) >>> 0;
      const k = state % (j + 1);
      [copy[j], copy[k]] = [copy[k], copy[j]];
    }
    orders.push(copy);
  }
  return orders;
}

function score(result) {
  const maxSheet = Math.max(...result.placements.map((placement) => placement.sheetIndex));
  const serialized = JSON.stringify(result.placements);
  return `${String(maxSheet).padStart(4, '0')}:${serialized}`;
}
