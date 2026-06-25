import { nest } from './nesting/engine.js';

export function createApp({ sketchup = globalThis.sketchup, engine = defaultEngine } = {}) {
  let activeJobId = null;
  const cancelledJobs = new Set();

  return {
    async start(request) {
      activeJobId = request.jobId;
      try {
        const result = await engine.start(request, {
          progress: (payload) => sketchup?.nesting_progress?.(JSON.stringify(payload))
        });
        if (activeJobId === request.jobId) {
          activeJobId = null;
          sketchup?.nesting_complete?.(JSON.stringify(result));
        }
      } catch (error) {
        const cancelled = cancelledJobs.has(request.jobId);
        cancelledJobs.delete(request.jobId);
        if (activeJobId === request.jobId) activeJobId = null;
        sketchup?.nesting_failed?.(JSON.stringify({ jobId: request.jobId, message: cancelled ? 'cancelled' : error.message }));
      }
    },

    cancel(jobId) {
      if (activeJobId === jobId) {
        cancelledJobs.add(jobId);
        engine.cancel?.(jobId);
      }
    },

    activeJobId() {
      return activeJobId;
    }
  };
}

const defaultEngine = {
  async start(request, callbacks) {
    const result = nest(request, { onProgress: callbacks.progress });
    return result;
  },
  cancel() {}
};

const app = createApp();
globalThis.MarineNesting = {
  start: (request) => app.start(request),
  cancel: (jobId) => app.cancel(jobId)
};

globalThis.sketchup?.dialog_ready?.();
