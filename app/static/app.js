/* ===================================================================
   旅游问数 · 前端逻辑
   - 调用 POST /api/query（SSE 流式）
   - 实时渲染 12 个节点的执行进度
   - 结果表格渲染 / SQL 展示 / 历史记录
   =================================================================== */

const API = '/api/query';
const HISTORY_KEY = 'travel-agent-history';
const MAX_HISTORY = 8;

const EXAMPLES = [
  '本月订单量是多少',
  '最近30天收入如何',
  '退款率最高的前十个商品',
  '哪个目的地订单量最多',
  '本月和上月机票销量对比',
  '支付转化率是多少',
];

// DOM
const $ = (id) => document.getElementById(id);
const form = $('askForm');
const input = $('query');
const submitBtn = $('submitBtn');
const progressBox = $('progress');
const stepsEl = $('steps');
const progressLabel = $('progressLabel');
const timerEl = $('timer');
const resultBox = $('result');
const resultMeta = $('resultMeta');
const tableWrap = $('tableWrap');
const sqlText = $('sqlText');
const sqlBlock = $('sqlBlock');
const copySqlBtn = $('copySql');
const errorBox = $('error');
const emptyBox = $('empty');
const historyEl = $('history');
const examplesEl = $('examples');

let startTime = 0;
let timerHandle = null;
let stageOrder = [];

/* ---------------- 初始化 ---------------- */
function init() {
  EXAMPLES.forEach((q) => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'chip';
    btn.textContent = q;
    btn.addEventListener('click', () => {
      input.value = q;
      autoResize();
      input.focus();
    });
    examplesEl.appendChild(btn);
  });

  renderHistory();
  autoResize();
  input.focus();
}

/* ---------------- 交互 ---------------- */
input.addEventListener('input', autoResize);
input.addEventListener('keydown', (e) => {
  if (e.key === 'Enter' && !e.shiftKey) {
    e.preventDefault();
    form.requestSubmit();
  }
});

form.addEventListener('submit', (e) => {
  e.preventDefault();
  const q = input.value.trim();
  if (!q) return;
  runQuery(q);
});

copySqlBtn.addEventListener('click', async () => {
  try {
    await navigator.clipboard.writeText(sqlText.textContent);
    copySqlBtn.textContent = '已复制';
    setTimeout(() => (copySqlBtn.textContent = '复制'), 1400);
  } catch {
    copySqlBtn.textContent = '复制失败';
    setTimeout(() => (copySqlBtn.textContent = '复制'), 1400);
  }
});

function autoResize() {
  input.style.height = 'auto';
  input.style.height = Math.min(input.scrollHeight, 130) + 'px';
}

/* ---------------- 主流程 ---------------- */
async function runQuery(query) {
  resetUI();
  setLoading(true);
  startTimer();
  pushHistory(query);

  try {
    const resp = await fetch(API, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ query }),
    });

    if (!resp.ok || !resp.body) {
      throw new Error(`服务返回异常（HTTP ${resp.status}）`);
    }

    const reader = resp.body.getReader();
    const decoder = new TextDecoder('utf-8');
    let buffer = '';

    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      buffer += decoder.decode(value, { stream: true });

      let idx;
      while ((idx = buffer.indexOf('\n\n')) >= 0) {
        const raw = buffer.slice(0, idx).trim();
        buffer = buffer.slice(idx + 2);
        if (!raw) continue;
        const payload = raw.startsWith('data:') ? raw.slice(5).trim() : raw;
        if (!payload) continue;
        try {
          handleEvent(JSON.parse(payload));
        } catch {
          /* 忽略无法解析的片段 */
        }
      }
    }
  } catch (err) {
    showError(err.message || String(err));
  } finally {
    stopTimer();
    setLoading(false);
    markAllDone();
  }
}

function handleEvent(data) {
  if (data.stage) {
    progressBox.hidden = false;
    emptyBox.hidden = true;
    markStage(data.stage);
    progressLabel.textContent = data.stage;
    return;
  }

  if (data.error) {
    showError(data.error);
    return;
  }

  if (data.result) {
    renderResult(data.result, data.sql || '');
  }
}

/* ---------------- 进度 ---------------- */
function markStage(stage) {
  let li = stepsEl.querySelector(`[data-stage="${CSS.escape(stage)}"]`);
  if (!li) {
    li = document.createElement('li');
    li.dataset.stage = stage;
    li.innerHTML = `<span class="mk"></span><span class="tx"></span>`;
    li.querySelector('.tx').textContent = stage;
    stepsEl.appendChild(li);
    stageOrder.push(stage);
  }

  const current = stageOrder.indexOf(stage);
  Array.from(stepsEl.children).forEach((el, i) => {
    el.classList.remove('active', 'done');
    if (i < current) el.classList.add('done');
    else if (i === current) el.classList.add('active');
  });
}

function markAllDone() {
  Array.from(stepsEl.children).forEach((el) => {
    el.classList.remove('active');
    el.classList.add('done');
  });
}

/* ---------------- 计时 ---------------- */
function startTimer() {
  startTime = performance.now();
  timerEl.textContent = '0.0s';
  timerHandle = setInterval(() => {
    timerEl.textContent = ((performance.now() - startTime) / 1000).toFixed(1) + 's';
  }, 100);
}

function stopTimer() {
  if (timerHandle) clearInterval(timerHandle);
  timerHandle = null;
}

/* ---------------- 结果渲染 ---------------- */
function renderResult(rows, sql) {
  progressBox.hidden = true;
  emptyBox.hidden = true;
  errorBox.hidden = true;

  if (!Array.isArray(rows) || rows.length === 0) {
    showError('查询已执行，但结果为空（0 行）。可以换个问法或放宽条件再试。');
    if (sql) {
      sqlText.textContent = sql;
      sqlBlock.hidden = false;
    }
    return;
  }

  const cols = Object.keys(rows[0]);
  const elapsed = ((performance.now() - startTime) / 1000).toFixed(1);

  resultMeta.innerHTML =
    `<span>共 <b>${rows.length}</b> 行</span>` +
    `<span>耗时 <b>${elapsed}s</b></span>`;

  const table = document.createElement('table');
  const thead = document.createElement('thead');
  const headRow = document.createElement('tr');
  headRow.appendChild(cell('th', '#', 'idx'));
  cols.forEach((c) => headRow.appendChild(cell('th', c)));
  thead.appendChild(headRow);
  table.appendChild(thead);

  const tbody = document.createElement('tbody');
  rows.forEach((row, i) => {
    const tr = document.createElement('tr');
    tr.appendChild(cell('td', i + 1, 'idx'));
    cols.forEach((c) => {
      const v = row[c];
      const numeric = isNumeric(v);
      tr.appendChild(cell('td', formatValue(v), numeric ? 'num' : ''));
    });
    tbody.appendChild(tr);
  });
  table.appendChild(tbody);

  tableWrap.innerHTML = '';
  tableWrap.appendChild(table);

  if (sql) {
    sqlText.textContent = sql;
    sqlBlock.hidden = false;
    sqlBlock.open = false;
  } else {
    sqlBlock.hidden = true;
  }

  resultBox.hidden = false;
}

function cell(tag, text, cls) {
  const el = document.createElement(tag);
  if (cls) el.className = cls;
  el.textContent = text;
  return el;
}

function isNumeric(v) {
  if (typeof v === 'number') return true;
  if (typeof v !== 'string') return false;
  const s = v.trim();
  return s !== '' && /^-?\d+(\.\d+)?$/.test(s);
}

function formatValue(v) {
  if (v === null || v === undefined || v === '') return '—';
  if (typeof v === 'number') return formatNumber(v);
  if (isNumeric(v)) {
    const n = Number(v);
    // 保持原始整数（如订单号）不加千分位会失真，故统一格式化
    return formatNumber(n);
  }
  return String(v);
}

function formatNumber(n) {
  const isInt = Number.isInteger(n);
  return n.toLocaleString('zh-CN', {
    minimumFractionDigits: isInt ? 0 : 2,
    maximumFractionDigits: isInt ? 0 : 2,
  });
}

/* ---------------- 状态辅助 ---------------- */
function resetUI() {
  progressBox.hidden = true;
  resultBox.hidden = true;
  errorBox.hidden = true;
  emptyBox.hidden = false;
  stepsEl.innerHTML = '';
  stageOrder = [];
  resultMeta.innerHTML = '';
  tableWrap.innerHTML = '';
  sqlText.textContent = '';
  sqlBlock.hidden = true;
  progressLabel.textContent = '正在理解问题';
}

function setLoading(v) {
  submitBtn.disabled = v;
  submitBtn.classList.toggle('loading', v);
}

function showError(msg) {
  errorBox.hidden = false;
  errorBox.innerHTML = `<b>查询失败</b>：${escapeHtml(msg)}`;
  progressBox.hidden = true;
}

function escapeHtml(s) {
  return String(s)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

/* ---------------- 历史记录 ---------------- */
function pushHistory(q) {
  let list = loadHistory().filter((x) => x !== q);
  list.unshift(q);
  list = list.slice(0, MAX_HISTORY);
  try {
    localStorage.setItem(HISTORY_KEY, JSON.stringify(list));
  } catch {
    /* 忽略存储异常 */
  }
  renderHistory();
}

function loadHistory() {
  try {
    const raw = localStorage.getItem(HISTORY_KEY);
    const arr = raw ? JSON.parse(raw) : [];
    return Array.isArray(arr) ? arr : [];
  } catch {
    return [];
  }
}

function renderHistory() {
  const list = loadHistory();
  historyEl.innerHTML = '';
  if (!list.length) {
    const li = document.createElement('li');
    li.className = 'history-empty';
    li.textContent = '暂无记录';
    historyEl.appendChild(li);
    return;
  }
  list.forEach((q) => {
    const li = document.createElement('li');
    li.textContent = q;
    li.title = q;
    li.addEventListener('click', () => {
      input.value = q;
      autoResize();
      input.focus();
    });
    historyEl.appendChild(li);
  });
}

init();
