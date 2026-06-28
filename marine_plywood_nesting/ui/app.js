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
          globalThis.MarineNesting?.nestingComplete?.(result);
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
      if (activeJobId && result.jobId !== activeJobId) return false;
      mode = 'nested';
      activeJobId = null;
      exportReady = false;
      return true;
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

export function initializeDialog({ document = globalThis.document, state = createDialogState(), sketchup = globalThis.sketchup } = {}) {
  const nodes = {
    analyze: document.getElementById('analyze'),
    quick: document.getElementById('quick'),
    fine: document.getElementById('fine'),
    export: document.getElementById('export'),
    edgeMargin: document.getElementById('edge-margin'),
    partSpacing: document.getElementById('part-spacing'),
    progress: document.getElementById('progress'),
    result: document.getElementById('result')
  };

  function refresh() {
    nodes.quick.disabled = !state.quickEnabled();
    nodes.fine.disabled = !state.fineEnabled();
    nodes.export.disabled = !state.exportEnabled();
  }

  nodes.analyze?.addEventListener('click', () => {
    nodes.progress.textContent = '正在分析当前选择...';
    sketchup?.analyze_selection?.(JSON.stringify({
      edgeMargin: Number(nodes.edgeMargin.value),
      partSpacing: Number(nodes.partSpacing.value)
    }));
  });

  nodes.quick?.addEventListener('click', () => {
    nodes.progress.textContent = '正在启动快速排版...';
    sketchup?.start_nesting?.(JSON.stringify({ mode: 'fast' }));
  });

  nodes.fine?.addEventListener('click', () => {
    nodes.progress.textContent = '正在启动精细排版...';
    sketchup?.start_nesting?.(JSON.stringify({ mode: 'fine' }));
  });

  nodes.export?.addEventListener('click', () => {
    nodes.progress.textContent = '正在导出 DXF...';
    sketchup?.export_dxf?.(JSON.stringify({}));
  });

  function analysisResult(payload) {
    if (payload.status === 'ready') {
      state.analysisReady(payload);
      nodes.progress.textContent = `分析完成：${payload.parts.length} 个板件`;
      nodes.result.innerHTML = renderParts(payload.parts);
    } else {
      state.analysisBlocked(payload);
      nodes.progress.textContent = '分析发现阻断问题';
      nodes.result.innerHTML = state.issueReport();
    }
    refresh();
  }

  function nestingStarted(request) {
    state.nestingStarted(request.jobId);
    nodes.progress.textContent = '正在排版...';
    refresh();
  }

  function nestingComplete(result) {
    if (!state.nestingComplete(result)) return;
    nodes.progress.textContent = '排版完成，正在生成审核预览...';
    sketchup?.build_preview?.(JSON.stringify({ jobId: result.jobId }));
    refresh();
  }

  function previewBuilt(payload) {
    state.previewBuilt(payload);
    nodes.progress.textContent = '预览已生成，可以导出 DXF';
    nodes.result.innerHTML = renderPreview(payload);
    refresh();
  }

  function exportResult(payload) {
    if ((payload.issues || []).length > 0) {
      state.exportFailed(payload);
      nodes.progress.textContent = '导出被阻断';
      nodes.result.innerHTML = state.issueReport();
    } else if (payload.written_files > 0 || payload.writtenFiles > 0) {
      nodes.progress.textContent = 'DXF 已导出';
    } else {
      nodes.progress.textContent = '已取消导出';
    }
    refresh();
  }

  globalThis.MarineNesting = {
    ...(globalThis.MarineNesting || {}),
    analysisResult,
    nestingStarted,
    nestingComplete,
    previewBuilt,
    exportResult
  };

  refresh();
  return { state, analysisResult, nestingComplete, previewBuilt, exportResult, refresh };
}

function renderParts(parts = []) {
  return parts.map((part) => [
    '<article class="part">',
    `<strong>${escapeHtml(part.id)}</strong>`,
    part.name ? `<span>${escapeHtml(part.name)}</span>` : '',
    `<span>${escapeHtml(part.thickness)}mm</span>`,
    '</article>'
  ].join('')).join('');
}

function renderPreview(preview = {}) {
  const sheets = preview.sheets || [];
  return [
    '<article class="preview">',
    preview.name ? `<strong>${escapeHtml(preview.name)}</strong>` : '',
    `<span>${escapeHtml(sheets.length)} 张板</span>`,
    '</article>'
  ].join('');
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
const dialog = globalThis.document ? initializeDialog() : null;
globalThis.MarineNesting = {
  ...(globalThis.MarineNesting || {}),
  start: (request) => {
    dialog?.state?.nestingStarted?.(request.jobId);
    globalThis.MarineNesting?.nestingStarted?.(request);
    return app.start(request);
  },
  cancel: (jobId) => app.cancel(jobId),
  analysisResult: (payload) => dialog?.analysisResult(payload),
  nestingComplete: (payload) => dialog?.nestingComplete(payload),
  previewBuilt: (payload) => dialog?.previewBuilt(payload),
  exportResult: (payload) => dialog?.exportResult(payload)
};

globalThis.sketchup?.dialog_ready?.();
