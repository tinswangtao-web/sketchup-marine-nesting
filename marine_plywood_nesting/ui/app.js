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

export function createDialogState() {
  let mode = 'idle';
  let activeJobId = null;
  let preview = null;
  let exportReady = false;
  let issueReport = '';

  return {
    mode: () => mode,
    quickEnabled: () => mode === 'ready' || mode === 'nested' || mode === 'previewed',
    fineEnabled: () => mode === 'ready' || mode === 'nested' || mode === 'previewed',
    exportEnabled: () => mode === 'previewed' && exportReady,
    lastPreview: () => preview,
    issueReport: () => issueReport,

    analysisReady() {
      mode = 'ready';
      activeJobId = null;
      exportReady = false;
      issueReport = '';
    },

    analysisBlocked(payload = {}) {
      mode = 'analysis_blocked';
      activeJobId = null;
      exportReady = false;
      issueReport = renderIssueReport(payload.issues || []);
    },

    nestingStarted(jobId) {
      mode = 'nesting';
      activeJobId = jobId;
      exportReady = false;
    },

    nestingComplete(result) {
      if (result.jobId !== activeJobId) return;
      mode = 'nested';
      activeJobId = null;
      exportReady = false;
    },

    previewBuilt(payload) {
      mode = 'previewed';
      preview = payload;
      exportReady = true;
      issueReport = '';
    },

    cutterChanged() {
      exportReady = false;
    },

    exportFailed(payload = {}) {
      mode = 'previewed';
      exportReady = true;
      issueReport = renderIssueReport(payload.issues || []);
    }
  };
}

export function renderIssueReport(issues = []) {
  return issues.map((issue) => {
    const partId = issue.partId ?? issue.part_id ?? '';
    const instancePath = issue.instancePath ?? issue.instance_path ?? [];
    const pathText = Array.isArray(instancePath) ? instancePath.join('/') : String(instancePath);
    return [
      '<article class="issue"',
      partId ? ` data-part-id="${escapeHtml(partId)}"` : '',
      '>',
      `<strong>${escapeHtml(issue.code ?? 'unknown_issue')}</strong>`,
      `<span>${escapeHtml(issue.severity ?? 'blocking')}</span>`,
      partId ? `<span>${escapeHtml(partId)}</span>` : '',
      issue.name ? `<span>${escapeHtml(issue.name)}</span>` : '',
      pathText ? `<span>${escapeHtml(pathText)}</span>` : '',
      `<p>${escapeHtml(issue.message ?? '')}</p>`,
      issue.suggestion ? `<p>${escapeHtml(issue.suggestion)}</p>` : '',
      '</article>'
    ].join('');
  }).join('');
}

function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, (character) => ({
    '&': '&amp;',
    '<': '&lt;',
    '>': '&gt;',
    '"': '&quot;',
    "'": '&#39;'
  })[character]);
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
