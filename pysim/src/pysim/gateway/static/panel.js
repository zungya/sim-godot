'use strict';
const $ = id => document.getElementById(id);
const make = (tag, text, cls) => { const node = document.createElement(tag); if (text !== undefined) node.textContent = typeof text === 'object' ? JSON.stringify(text) : String(text); if (cls) node.className = cls; return node; };
let live = {records: [], connections: [], cursor: 0, status: {source: {kind: 'godot', port: 5577}, active: [], switchable: true}}, offline = null, savedReplay = '', selected = null, sourceDirty = false;
const data = () => offline || live;
const contexts = () => data().connections.filter(context => !$('connection').value || context.id === $('connection').value);
const rowKey = row => `${row.connection}/${row.seq}/${row.timestamp}`;
function failure(error) { $('error').hidden = false; $('error').textContent = error.message; }
function updateSource() { $('godot-field').hidden = $('source-kind').value !== 'godot'; $('python-field').hidden = $('source-kind').value !== 'python'; $('godot-port').required = $('source-kind').value === 'godot'; $('scene-path').required = $('source-kind').value === 'python'; }
function details(value) { const wrapper = make('details'); wrapper.append(make('summary', '查看 JSON'), make('pre', JSON.stringify(value, null, 2))); return wrapper; }
function table(headers, rows) { const element = make('table'), head = make('thead'), tr = make('tr'), body = make('tbody'); headers.forEach(label => tr.append(make('th', label))); head.append(tr); rows.forEach(values => { const row = make('tr'); values.forEach(value => row.append(make('td', value))); body.append(row); }); element.append(head, body); return element; }
function render() {
  const state = data(), status = state.status || live.status, previous = $('connection').value;
  if (!selected) { $('detail-hint').textContent = '选择一条消息，查看完整 JSON 与原始记录。'; $('detail').textContent = ''; }
  $('connection').replaceChildren(new Option('全部会话', ''));
  state.connections.forEach(context => $('connection').add(new Option(`${context.scene || context.id} · ${context.status}`, context.id)));
  if (state.connections.some(context => context.id === previous)) $('connection').value = previous;
  const activeContexts = contexts(), current = activeContexts.find(context => context.status === '已连接' && context.scene) || activeContexts.filter(context => context.scene).at(-1) || activeContexts.at(-1);
  $('connection-count').textContent = offline ? '离线' : status.active.length;
  $('listen').textContent = offline ? '记录文件回放' : `外部客户端连接 127.0.0.1:${status.port || '—'}`;
  $('scene').textContent = current?.scene || '等待 hello'; $('protocol').textContent = current?.protocol ? `sim-protocol v${current.protocol}` : '—';
  $('clock').textContent = current ? `回合 ${current.episode} / ${current.tick}` : '—'; $('connection-state').textContent = current?.status || '尚无会话';
  const shownSource = offline && current ? current.source : status.source;
  if (offline || !sourceDirty) { $('source-kind').value = shownSource.kind; $('godot-port').value = shownSource.port || 5577; if (shownSource.scene) $('scene-path').value = shownSource.scene; updateSource(); }
  const locked = !!offline || !status.switchable;
  ['source-kind', 'godot-port', 'scene-path', 'apply'].forEach(id => $(id).disabled = locked);
  $('source-hint').textContent = offline ? '离线回放：来源设置已停用，实时转发继续运行。' : locked ? '有外部连接，断开后才能切换来源。' : '连接空闲时可切换，下一个外部连接生效。';
  renderTimeline(); renderAgents(activeContexts); renderEvents(activeContexts); renderSignals(activeContexts);
}
function renderTimeline() {
  const state = data(), previous = $('type').value, known = [...new Set(state.records.map(row => row.view.type))].sort();
  $('type').replaceChildren(new Option('全部类型', '')); known.forEach(kind => $('type').add(new Option(kind, kind))); if (known.includes(previous)) $('type').value = previous;
  const query = $('search').value.toLocaleLowerCase(), rows = state.records.filter(row => (!$('connection').value || row.connection === $('connection').value) && (!$('direction').value || (row.direction || 'lifecycle') === $('direction').value) && (!$('type').value || row.view.type === $('type').value) && (!query || row.view.search.toLocaleLowerCase().includes(query)));
  const scroll = $('timeline-scroll').scrollTop, fragment = document.createDocumentFragment();
  rows.forEach(row => { const tr = make('tr', undefined, row.view.level); tr.tabIndex = 0; tr.setAttribute('aria-label', `${row.view.type} ${row.view.summary}`); if (selected && rowKey(selected) === rowKey(row)) tr.classList.add('selected');
    [row.timestamp.slice(11, 23), row.direction === 'client' ? '外部 → 后端' : row.direction === 'server' ? '后端 → 外部' : '连接事件', row.view.type, row.view.summary].forEach(value => tr.append(make('td', value)));
    const select = () => { selected = row; $('detail-hint').textContent = `${row.connection} · ${row.timestamp}`; $('detail').textContent = row.view.json || JSON.stringify(row, null, 2); renderTimeline(); };
    tr.onclick = select; tr.onkeydown = event => { if (event.key === 'Enter') select(); }; fragment.append(tr); });
  $('messages').replaceChildren(fragment); $('empty').hidden = rows.length > 0; $('empty').textContent = state.records.length ? '没有符合筛选条件的记录。' : '等待外部程序连接。已有记录会在这里持续显示。'; $('message-count').textContent = `${rows.length} / ${state.records.length} 条`;
  $('timeline-scroll').scrollTop = $('scroll').checked ? $('timeline-scroll').scrollHeight : scroll;
}
function renderAgents(items) {
  const root = $('agent-content'), opened = new Set([...root.querySelectorAll('details[open]')].map(item => item.dataset.key)); root.replaceChildren();
  items.forEach(context => { const card = make('div', undefined, 'content-card'); card.append(make('h2', `${context.scene || context.id} · 角色`)); const grid = make('div', undefined, 'agent-grid');
    const observations = make('div'), replies = make('div'); observations.append(make('h3', '最新角色观测')); replies.append(make('h3', '外部程序回复的动作'));
    Object.values(context.agents).forEach(agent => { const entry = make('details'); entry.dataset.key = `${context.id}/${agent.character}`; entry.open = opened.has(entry.dataset.key); entry.append(make('summary', `${agent.name} (${agent.character})`), make('pre', JSON.stringify(agent.observation, null, 2))); observations.append(entry); });
    if (!Object.keys(context.agents).length) observations.append(make('p', '尚无观测。'));
    replies.append(table(['回合', 'tick', '角色', '动作'], context.replies.map(row => [row.episode, row.tick, row.name, row.action]))); grid.append(observations, replies); card.append(grid); root.append(card); });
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
function merge(value) { const rows = value.reset ? value.records : [...live.records, ...value.records]; live = {...value, records: [...new Map(rows.map(row => [rowKey(row), row])).values()].slice(-2000)}; if (!offline) render(); }
['direction', 'type', 'search', 'scroll'].forEach(id => $(id).addEventListener('input', renderTimeline)); $('connection').onchange = render;
document.querySelectorAll('[data-tab]').forEach(button => button.onclick = () => { document.querySelectorAll('[data-tab]').forEach(item => { const active = item === button; item.classList.toggle('active', active); item.setAttribute('aria-selected', active); $(item.dataset.tab).hidden = !active; }); });
$('source-kind').onchange = () => { sourceDirty = true; updateSource(); }; ['godot-port', 'scene-path'].forEach(id => $(id).oninput = () => sourceDirty = true);
$('source-form').onsubmit = async event => { event.preventDefault(); try { const source = $('source-kind').value === 'godot' ? {kind: 'godot', port: Number($('godot-port').value)} : {kind: 'python', scene: $('scene-path').value}; const response = await fetch('/api/source', {method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify(source)}), result = await response.json(); if (!response.ok) throw new Error([result.code, result.path, result.message].filter(Boolean).join(' · ')); live.status = result; sourceDirty = false; $('error').hidden = true; render(); } catch (error) { failure(error); } };
$('open').onclick = () => $('file').click(); $('file').onchange = async () => { const file = $('file').files[0]; if (!file) return; try { const response = await fetch('/api/replay', {method: 'POST', headers: {'Content-Type': 'application/x-ndjson'}, body: file}), result = await response.json(); if (!response.ok) throw new Error(result.message); offline = result.replay; savedReplay = result.jsonl; selected = null; $('mode').textContent = `离线回放 · ${file.name}`; $('live').hidden = false; $('error').hidden = true; render(); } catch (error) { failure(error); } $('file').value = ''; };
$('live').onclick = () => { offline = null; selected = null; $('mode').textContent = '实时记录'; $('live').hidden = true; render(); };
$('save').onclick = async () => { try { const blob = offline ? new Blob([savedReplay], {type: 'application/x-ndjson'}) : await (await fetch('/api/record')).blob(); const url = URL.createObjectURL(blob), anchor = make('a'); anchor.href = url; anchor.download = 'sim-gateway.jsonl'; anchor.click(); setTimeout(() => URL.revokeObjectURL(url), 1000); } catch (error) { failure(error); } };
fetch('/api/state').then(response => response.json()).then(value => { merge(value); const events = new EventSource(`/api/events?after=${live.cursor}`); events.onmessage = event => merge(JSON.parse(event.data)); events.onopen = () => $('transport').textContent = '监控服务已连接 · 转发不依赖此页面'; events.onerror = () => $('transport').textContent = '监控服务连接中断，正在重连…'; }).catch(failure);
