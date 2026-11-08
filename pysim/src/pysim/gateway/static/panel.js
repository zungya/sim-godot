'use strict';
const $ = id => document.getElementById(id);
const make = (tag, text, cls) => { const node = document.createElement(tag); if (text !== undefined) node.textContent = typeof text === 'object' ? JSON.stringify(text) : String(text); if (cls) node.className = cls; return node; };
let live = {records: [], sessions: [], cursor: 0, status: null}, offline = null, savedReplay = null, selected = null;
let indexedRecords = null, knownTypes = [], formKey = '', shownPort = null;
let changingPort = false, sendingTransfer = false;
const searchTexts = new WeakMap();
let timelineRows = new Map();
const data = () => offline || live;
const contexts = () => data().sessions.filter(context => !$('session').value || context.id === $('session').value);
const rowKey = row => `${row.session}/${row.seq}/${row.timestamp}`;
function failure(error) { $('error').hidden = false; $('error').textContent = error.message; }
function details(value) { const wrapper = make('details'); wrapper.append(make('summary', '查看 JSON'), make('pre', JSON.stringify(value, null, 2))); return wrapper; }
function table(headers, rows) { const element = make('table'), head = make('thead'), tr = make('tr'), body = make('tbody'); headers.forEach(label => tr.append(make('th', label))); head.append(tr); rows.forEach(values => { const row = make('tr'); values.forEach(value => row.append(make('td', value))); body.append(row); }); element.append(head, body); return element; }
async function post(path, body, type = 'application/json') {
  const response = await fetch(path, {method: 'POST', headers: {'Content-Type': type}, body: type === 'application/json' ? JSON.stringify(body) : body});
  const result = await response.json();
  if (!response.ok) throw new Error([result.code, result.path, result.message].filter(Boolean).join(' · '));
  $('error').hidden = true;
  live.status = result;
  render();
  return result;
}
function renderHub() {
  const status = live.status, locked = !!offline || !status;
  if (!status) return;
  $('sim-state').textContent = status.sim ? `已接入 · ${status.scene || '场景'}` : '等待仿真接入';
  $('sim-port').textContent = `仿真端口 127.0.0.1:${status.sim_port}`;
  $('session-state').textContent = status.session;
  $('session-detail').textContent = status.session_detail;
  $('external-state').textContent = status.external ? '已连接' : '未连接';
  $('external-port').textContent = `外部程序端口 127.0.0.1:${status.port}`;
  if (shownPort !== status.port) {
    shownPort = status.port;
    $('port-input').value = shownPort;
  }
  $('port-input').disabled = $('port-apply').disabled = locked || changingPort || !!status.port_settings.reason;
  $('port-hint').textContent = offline ? '请返回实时视图修改端口。' : status.port_settings.reason;
  $('port-message').textContent = status.port_settings.message;
  $('port-warnings').textContent = status.port_settings.warnings.join(' · ');
  ['manual', 'external'].forEach(mode => { const button = $(`mode-${mode}`); button.setAttribute('aria-pressed', status.mode === mode); button.classList.toggle('active', status.mode === mode); button.disabled = locked; });
  $('mode-hint').textContent = status.mode === 'manual' ? '人工输入：外部程序的消息只记录，不转发。' : '外部程序：切换之后到达的内核输出转发给外部程序，外部消息原样转给内核。';
  Object.entries(status.controls).forEach(([kind, enabled]) => $(`control-${kind}`).disabled = locked || !enabled);
  $('world-state').disabled = locked || !status.controls.start;
  renderForm(status.form, locked || status.mode !== 'manual');
  $('pysim-start').disabled = locked || !$('pysim-file').files.length || !!status.sim || status.pysim.running;
  $('pysim-state').textContent = status.pysim.file ? `${status.pysim.file} · ${status.pysim.message}` : (status.sim ? '已有仿真接入，结束后才能启动 pysim。' : '');
}
function renderForm(form, disabled) {
  const root = $('manual-agents'), key = form ? JSON.stringify(form.agents) + form.episode + form.tick : '';
  if (key !== formKey) {
    formKey = key; root.replaceChildren();
    if (!form) root.append(make('p', '没有待回复的 request。', 'empty-inline'));
    else form.agents.forEach(agent => {
      const group = make('fieldset'); group.append(make('legend', `${agent.name}（${agent.character}）`));
      const first = agent.actions.find(action => action.enabled);
      agent.actions.forEach(action => {
        const label = make('label', undefined, 'choice'), input = make('input');
        input.type = 'radio'; input.name = agent.character; input.value = action.name; input.disabled = !action.enabled; input.checked = action === first;
        label.append(input, make('span', `${action.name}${action.cost === null || action.cost === undefined ? '' : ` · ${action.cost} quota`}`));
        if (!action.enabled) label.append(make('small', `不可用：${action.reason || '—'}`));
        group.append(label);
      });
      root.append(group);
    });
  }
  const available = !!form && form.available && !disabled;
  root.querySelectorAll('input').forEach(input => input.closest('fieldset').disabled = !available);
  $('manual-submit').disabled = !available;
  $('manual-hint').textContent = !form ? '' : form.rejection ? `内核拒绝：${form.rejection}` : form.answered ? '已回复，等待内核推进。' : disabled ? '外部程序模式下不能人工提交；切回人工输入后可回答当前 request。' : `回合 ${form.episode} · tick ${form.tick}`;
}
function render() {
  const state = data(), previous = $('session').value;
  if (!selected) showDetails(null);
  $('session').replaceChildren(new Option('全部会话', ''));
  state.sessions.forEach(context => $('session').add(new Option(`${context.scene || context.id} · ${context.status}`, context.id)));
  if (state.sessions.some(context => context.id === previous)) $('session').value = previous;
  renderHub();
  renderTransfer();
  renderView(contexts());
}
function renderView(items = contexts()) {
  if (!$('timeline').hidden) renderTimeline();
  else if (!$('agents').hidden) renderAgents(items);
  else if (!$('events').hidden) renderEvents(items);
  else renderSignals(items);
}
function requestMark(row) {
  if (offline || !live.status || !row || row.session !== live.status.sim || !row.kernel_line || row.view.type !== 'request') return '';
  const transfer = live.status.transfer;
  return row.kernel_line === transfer.request_line ? transfer.current_label : transfer.previous_label;
}
function showDetails(row) {
  selected = row;
  $('detail-hint').textContent = row ? `${row.session || '面板'} · ${row.timestamp}` : '选择一条消息，查看完整 JSON 与原始记录。';
  $('detail').textContent = row ? row.view.json || JSON.stringify(row, null, 2) : '';
  renderTransfer();
}
function renderTransfer() {
  const transfer = live.status?.transfer;
  let reason = '';
  if (offline) reason = '离线回放不能手动转发。';
  else if (!transfer) reason = '正在连接面板。';
  else if (transfer.reason) reason = transfer.reason;
  else if (!selected) reason = '选择当前仿真接入中的一条内核消息。';
  else {
    const key = rowKey(selected);
    const retained = (live.pinned && rowKey(live.pinned) === key) || live.records.some(row => rowKey(row) === key);
    if (selected.session !== live.status.sim || !selected.kernel_line || !retained) reason = '只能转发当前仿真接入中仍保留的完整内核消息。';
  }
  $('transfer').disabled = !!reason || sendingTransfer;
  $('transfer-hint').textContent = [requestMark(selected), reason].filter(Boolean).join(' · ');
}
function renderTimeline() {
  const state = data(), previous = $('type').value;
  if (indexedRecords !== state.records) {
    indexedRecords = state.records;
    knownTypes = [...new Set(state.records.map(row => row.view.type))].sort();
    state.records.forEach(row => { if (!searchTexts.has(row)) searchTexts.set(row, row.view.search.toLocaleLowerCase()); });
    $('type').replaceChildren(new Option('全部类型', '')); knownTypes.forEach(kind => $('type').add(new Option(kind, kind))); if (knownTypes.includes(previous)) $('type').value = previous;
  }
  const query = $('search').value.toLocaleLowerCase(), session = $('session').value, origin = $('origin').value, forwarded = $('status-filter').value, kind = $('type').value;
  const rows = state.records.filter(row => (!session || row.session === session) && (!origin || row.view.origin === origin) && (!forwarded || row.view.status === forwarded) && (!kind || row.view.type === kind) && (!query || searchTexts.get(row).includes(query))), shown = rows.slice(-2000);
  $('pinned-request').hidden = !state.pinned || requestMark(state.pinned) !== live.status.transfer.current_label || (!!session && session !== state.pinned.session);
  const scroll = $('timeline-scroll').scrollTop, root = $('messages'), kept = new Set(shown), next = new Map();
  timelineRows.forEach((tr, row) => { if (!kept.has(row)) tr.remove(); });
  let anchor = root.firstElementChild;
  shown.forEach(row => {
    let tr = timelineRows.get(row);
    if (!tr) {
      tr = make('tr', undefined, row.view.level); tr.tabIndex = 0; tr.setAttribute('aria-label', `${row.view.type} ${row.view.summary}`);
      [row.timestamp.slice(11, 23), row.view.origin, row.view.status || '—', row.view.type, row.view.summary].forEach(value => tr.append(make('td', value)));
      tr.append(make('td', '', 'request-mark'));
      const select = () => { document.querySelector('#messages tr.selected')?.classList.remove('selected'); tr.classList.add('selected'); showDetails(row); };
      tr.onclick = select; tr.onkeydown = event => { if (event.key === 'Enter') select(); };
    }
    const mark = requestMark(row);
    if (tr.lastElementChild.textContent !== mark) tr.lastElementChild.textContent = mark;
    tr.classList.toggle('selected', !!selected && rowKey(selected) === rowKey(row));
    if (tr === anchor) anchor = anchor.nextElementSibling;
    else root.insertBefore(tr, anchor);
    next.set(row, tr);
  });
  timelineRows = next;
  $('empty').hidden = rows.length > 0; $('empty').textContent = state.records.length ? '没有符合筛选条件的记录。' : '等待仿真进程接入。所有收发会在这里持续显示。'; $('message-count').textContent = `显示 ${shown.length} / 匹配 ${rows.length} / 共 ${state.records.length} 条`;
  $('timeline-scroll').scrollTop = $('scroll').checked ? $('timeline-scroll').scrollHeight : scroll;
}
function renderAgents(items) {
  const root = $('agent-content'), opened = new Set([...root.querySelectorAll('details[open]')].map(item => item.dataset.key)); root.replaceChildren();
  items.forEach(context => { const card = make('div', undefined, 'content-card'); card.append(make('h2', `${context.scene || context.id} · 角色`)); const grid = make('div', undefined, 'agent-grid');
    const observations = make('div'), replies = make('div'); observations.append(make('h3', '最新角色观测')); replies.append(make('h3', '送达内核的动作'));
    Object.values(context.agents).forEach(agent => { const entry = make('details'); entry.dataset.key = `${context.id}/${agent.character}`; entry.open = opened.has(entry.dataset.key); entry.append(make('summary', `${agent.name} (${agent.character})`), make('pre', JSON.stringify(agent.observation, null, 2))); observations.append(entry); });
    if (!Object.keys(context.agents).length) observations.append(make('p', '尚无观测。'));
    replies.append(table(['回合', 'tick', '角色', '动作', '来源'], context.replies.map(row => [row.episode, row.tick, row.name, row.action, row.source]))); grid.append(observations, replies); card.append(grid); root.append(card); });
  if (!items.length) root.append(make('p', '等待角色观测。', 'empty'));
}
function renderEvents(items) {
  const root = $('world-events'), opened = new Set([...root.querySelectorAll('details[open]')].map(item => item.dataset.key)); root.replaceChildren(); let count = 0;
  items.forEach(context => context.events.forEach(row => { const tr = make('tr'); [row.episode, row.tick, row.event.kind, Object.entries(row.labels).map(([key, value]) => `${key}: ${value}`).join(' · ')].forEach(value => tr.append(make('td', value))); const td = make('td'); const entry = details(row.event); entry.dataset.key = `${context.id}/${row.id}`; entry.open = opened.has(entry.dataset.key); td.append(entry); tr.append(td); root.append(tr); count++; })); $('event-empty').hidden = count > 0;
}
function renderSignals(items) {
  const root = $('signal-content'); root.replaceChildren(); let count = 0;
  items.forEach(context => context.signals.forEach(channel => { const card = make('section', undefined, 'content-card'); const heading = make('h2', channel.name); heading.append(make('small', `${channel.id} · ${context.scene}`)); card.append(heading); const wrapper = make('div', undefined, 'signal-table'); wrapper.append(table(['回合', 'tick', '角色', '规则', ...channel.fields], channel.rows.map(row => [row.episode, row.tick, row.actor, row.rule, ...row.values]))); card.append(wrapper); if (!channel.fields.length) card.append(make('p', '此通道没有声明字段。')); if (!channel.rows.length) card.append(make('p', '尚未收到信号。')); root.append(card); count++; }));
  if (!count) root.append(make('p', 'hello 中的对外信号通道将在这里按声明字段分表显示。', 'empty'));
}
const appendTail = (before, patch) => [...before.slice(patch.drop), ...patch.append];
function mergeChannel(before, patch) {
  if (patch.replace) return patch.replace;
  return {...before, ...patch.set, ...(patch.rows ? {rows: appendTail(before.rows, patch.rows)} : {})};
}
function mergeSession(before, patch) {
  if (patch.replace) return patch.replace;
  const value = {...before, ...patch.set};
  if (patch.agents) value.agents = {...before.agents, ...patch.agents};
  ['replies', 'events'].forEach(key => { if (patch[key]) value[key] = appendTail(before[key], patch[key]); });
  if (patch.signals) { const channels = new Map(before.signals.map(channel => [channel.id, channel])); patch.signals.forEach(channel => channels.set(channel.id, mergeChannel(channels.get(channel.id), channel))); value.signals = [...channels.values()]; }
  return value;
}
function merge(value) {
  if (value.delta) value.records.forEach(row => row.view.search = [row.view.summary, row.view.json, row.view.origin, row.view.status, row.session].join(' '));
  const rows = value.reset ? value.records : [...live.records, ...value.records];
  let sessions = value.sessions;
  if (value.delta) {
    const items = new Map((value.replace_sessions ? [] : live.sessions).map(context => [context.id, context]));
    value.removed.forEach(id => items.delete(id));
    value.sessions.forEach(patch => items.set(patch.id, mergeSession(items.get(patch.id), patch)));
    sessions = [...items.values()];
  }
  live = {cursor: value.cursor, records: [...new Map(rows.map(row => [rowKey(row), row])).values()].slice(-2000), sessions, pinned: value.pinned, status: value.status || live.status};
  if (!offline) render();
  else renderHub();
}
['origin', 'status-filter', 'type', 'search', 'scroll'].forEach(id => $(id).addEventListener('input', renderTimeline)); $('session').onchange = render;
document.querySelectorAll('[data-tab]').forEach(button => button.onclick = () => { document.querySelectorAll('[data-tab]').forEach(item => { const active = item === button; item.classList.toggle('active', active); item.setAttribute('aria-selected', active); $(item.dataset.tab).hidden = !active; }); renderView(); });
document.querySelectorAll('[data-mode]').forEach(button => button.onclick = () => post('/api/mode', {mode: button.dataset.mode}).catch(failure));
document.querySelectorAll('[data-control]').forEach(button => button.onclick = () => post('/api/control', button.dataset.control === 'start' ? {type: 'start', world_state: $('world-state').checked} : {type: button.dataset.control}).catch(failure));
$('pinned-request').onclick = () => { showDetails(live.pinned); renderTimeline(); };
$('transfer').onclick = async () => {
  const row = selected, transfer = live.status.transfer;
  const expired = requestMark(row) === transfer.previous_label;
  if (expired && !window.confirm(transfer.confirmation)) return;
  sendingTransfer = true;
  renderTransfer();
  try { await post('/api/transfer', {session: row.session, seq: row.seq, confirmed: expired, view: 'live'}); }
  catch (error) { failure(error); }
  finally { sendingTransfer = false; renderTransfer(); }
};
$('port-form').onsubmit = async event => {
  event.preventDefault();
  const port = $('port-input').valueAsNumber;
  changingPort = true;
  renderHub();
  try { await post('/api/port', {port}); }
  catch (error) { $('port-input').value = live.status.port; failure(error); }
  finally { changingPort = false; renderHub(); }
};
$('manual-form').onsubmit = event => { event.preventDefault(); const actions = {}; $('manual-agents').querySelectorAll('input:checked').forEach(input => actions[input.name] = input.value); post('/api/actions', {actions}).catch(failure); };
$('pysim-file').onchange = () => renderHub();
$('pysim-form').onsubmit = event => { event.preventDefault(); const file = $('pysim-file').files[0]; if (file) post(`/api/pysim?name=${encodeURIComponent(file.name)}`, file, 'application/octet-stream').catch(failure); };
$('open').onclick = () => $('file').click(); $('file').onchange = async () => { const file = $('file').files[0]; if (!file) return; try { const response = await fetch('/api/replay', {method: 'POST', headers: {'Content-Type': 'application/x-ndjson'}, body: file}), result = await response.json(); if (!response.ok) throw new Error(result.message); offline = result.replay; savedReplay = file; selected = null; indexedRecords = null; $('record-mode').textContent = `离线回放 · ${file.name}`; $('live').hidden = false; $('error').hidden = true; render(); } catch (error) { failure(error); } $('file').value = ''; };
$('live').onclick = () => { offline = null; savedReplay = null; selected = null; indexedRecords = null; $('record-mode').textContent = '实时记录'; $('live').hidden = true; render(); };
$('save').onclick = async () => { try { const blob = offline ? savedReplay : await (await fetch('/api/record')).blob(); const url = URL.createObjectURL(blob), anchor = make('a'); anchor.href = url; anchor.download = 'sim-gateway.jsonl'; anchor.click(); setTimeout(() => URL.revokeObjectURL(url), 1000); } catch (error) { failure(error); } };
fetch('/api/state').then(response => response.json()).then(value => { merge(value); const events = new EventSource(`/api/events?after=${live.cursor}`); events.onmessage = event => merge(JSON.parse(event.data)); events.onopen = () => $('transport').textContent = '面板服务已连接 · 转发不依赖此页面'; events.onerror = () => $('transport').textContent = '面板服务连接中断，正在重连…'; }).catch(failure);
