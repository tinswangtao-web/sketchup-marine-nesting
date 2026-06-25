import { nest } from './engine.js';

export function createWorkerEngine() {
  let activeJobId = null;
  let cancelled = false;
  let progressCallback = () => {};
  let promise = null;

  return {
    onProgress(callback) {
      progressCallback = callback;
    },

    start(request) {
      activeJobId = request.jobId;
      cancelled = false;
      promise = Promise.resolve().then(() => {
        progressCallback({ jobId: request.jobId, placed: 0, total: request.parts.length });
        const result = nest(request, {
          onProgress: progressCallback,
          isCancelled: () => cancelled
        });
        if (cancelled) throw new Error(`job ${activeJobId} cancelled`);
        activeJobId = null;
        return result;
      });
      return promise;
    },

    cancel(jobId) {
      if (jobId === activeJobId) cancelled = true;
    },

    result() {
      return promise;
    }
  };
}
