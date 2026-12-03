'use strict';
const t = I18n.t, ui = I18n.render;
const $ = id => document.getElementById(id);
const make = (tag, text, cls) => { const node = document.createElement(tag); if (text !== undefined) node.textContent = typeof text === 'object' ? JSON.stringify(text) : String(text); if (cls) node.className = cls; return node; };
let live = {records: [], sessions: [], cursor: 0, status: null}, offline = null, savedReplay = null, selected = null;
let indexedRecords = null, knownTypes = [], formKey = '', shownPort = null;
let changingPort = false, sendingTransfer = false, changingLanguage = false;
let formLanguage = '', transport = 'Connecting to panel service…';
let timelineRows = new Map();
const data = () => offline || live;
const contexts = () => data().sessions.filter(context => !$('session').value || context.id === $('session').value);
const rowKey = row => `${row.session}/${row.seq}/${row.timestamp}`;
function failure(error) { $('error').hidden = false; $('error').textContent = [error.code, error.path, ui(error.text ?? error.message)].filter(Boolean).join(' · '); }
function details(value) { const wrapper = make('details'); wrapper.append(make('summary', t('View JSON')), make('pre', JSON.stringify(value, null, 2))); return wrapper; }
function table(headers, rows) { const element = make('table'), head = make('thead'), tr = make('tr'), body = make('tbody'); headers.forEach(label => tr.append(make('th', label))); head.append(tr); rows.forEach(values => { const row = make('tr'); values.forEach(value => row.append(make('td', value))); body.append(row); }); element.append(head, body); return element; }
async function post(path, body, type = 'application/json') {
  const response = await fetch(path, {method: 'POST', headers: {'Content-Type': type}, body: type === 'application/json' ? JSON.stringify(body) : body});
  const result = await response.json();
  if (!response.ok) throw Object.assign(new Error(result.message), result);
  $('error').hidden = true;
  live.status = result;
  render();
  return result;
}
function renderHub() {
  const status = live.status, locked = !!offline || !status;
  if (!status) return;
  $('language').value = status.language;
  $('language').disabled = changingLanguage;
  $('language-message').textContent = t(status.language_message);
  $('sim-state').textContent = status.sim ? t('Attached · %s', status.scene || t('Scene')) : t('Waiting for a simulation');
  $('sim-port').textContent = t('Simulation port 127.0.0.1:%s', status.sim_port);
  $('session-state').textContent = ui(status.texts.session);
  $('session-detail').textContent = ui(status.texts.session_detail);
  $('external-state').textContent = status.external ? t('Connected') : t('Not connected');
  $('external-port').textContent = t('External program port 127.0.0.1:%s', status.port);
  if (shownPort !== status.port) {
    shownPort = status.port;
    $('port-input').value = shownPort;
  }
  $('port-input').disabled = $('port-apply').disabled = locked || changingPort || !!status.port_settings.reason;
  $('port-hint').textContent = offline ? t('Return to live view to change the port.') : t(status.port_settings.reason);
  $('port-message').textContent = ui(status.port_settings.text);
  $('port-warnings').textContent = status.port_settings.warning_texts.map(ui).join(' · ');
  ['manual', 'external'].forEach(mode => { const button = $(`mode-${mode}`); button.setAttribute('aria-pressed', status.mode === mode); button.classList.toggle('active', status.mode === mode); button.disabled = locked; });
  $('mode-hint').textContent = status.mode === 'manual' ? t('Manual input: external messages are recorded without forwarding.') : t('External mode: new kernel output is forwarded to the external program; external messages are sent unchanged to the kernel.');
  Object.entries(status.controls).forEach(([kind, enabled]) => $(`control-${kind}`).disabled = locked || !enabled);
  $('world-state').disabled = locked || !status.controls.start;
  renderForm(status.form, locked || status.mode !== 'manual');
  $('pysim-filename').textContent = $('pysim-file').files[0]?.name || t('No scene selected.');
  $('pysim-start').disabled = locked || !$('pysim-file').files.length || !!status.sim || status.pysim.running;
  $('pysim-state').textContent = status.pysim.file ? `${status.pysim.file} · ${ui(status.pysim.text)}` : (status.sim ? t('A simulation is attached; end it before starting pysim.') : '');
}
function renderForm(form, disabled) {
  const root = $('manual-agents'), key = form ? JSON.stringify(form.agents) + form.episode + form.tick : '';
  if (key !== formKey || formLanguage !== I18n.language) {
    const kept = key === formKey ? new Map([...root.querySelectorAll('input:checked')].map(input => [input.name, input.value])) : new Map();
    formLanguage = I18n.language;
    formKey = key; root.replaceChildren();
    if (!form) root.append(make('p', t('No pending request.'), 'empty-inline'));
    else form.agents.forEach(agent => {
      const group = make('fieldset'); group.append(make('legend', `${agent.name} (${agent.character})`));
      const first = agent.actions.find(action => action.enabled);
      agent.actions.forEach(action => {
        const label = make('label', undefined, 'choice'), input = make('input');
        input.type = 'radio'; input.name = agent.character; input.value = action.name; input.disabled = !action.enabled; input.checked = kept.has(agent.character) ? kept.get(agent.character) === action.name : action === first;
        label.append(input, make('span', `${action.name}${action.cost === null || action.cost === undefined ? '' : ` · ${action.cost} quota`}`));
        if (!action.enabled) label.append(make('small', t('Unavailable: %s', reason(action.reason))));
        group.append(label);
      });
      root.append(group);
    });
  }
  const available = !!form && form.available && !disabled;
  root.querySelectorAll('input').forEach(input => input.closest('fieldset').disabled = !available);
  $('manual-submit').disabled = !available;
  $('manual-hint').textContent = !form ? '' : form.rejection ? t('Kernel rejected: %s', ui(form.rejection_text)) : form.answered ? t('Answered; waiting for the kernel to advance.') : disabled ? t('Manual submission is unavailable in external mode. Switch back to answer the current request.') : t('Episode %s · tick %s', form.episode, form.tick);
}
function reason(code) {
  const labels = {no_target: 'No target is available.', target_missing: 'The target is no longer available.', not_on_jump: 'The character is not on a jump start.'};
  return labels[code] ? t(labels[code]) : code || '—';
}
function render() {
  I18n.use(live.status.language);
  I18n.apply();
  $('transport').textContent = t(transport);
  $('record-mode').textContent = offline ? t('Offline replay · %s', savedReplay.name) : t('Live recording');
  const state = data(), previous = $('session').value;
  renderDetailHint();
  if (!selected) $('detail').textContent = '';
  $('session').replaceChildren(new Option(t('All sessions'), ''));
  state.sessions.forEach(context => $('session').add(new Option(`${context.scene || context.id} · ${t(context.status)}`, context.id)));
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
function renderDetailHint() {
  const row = selected;
  $('detail-hint').textContent = row ? `${row.session || t('Panel')} · ${row.timestamp}` : t('Select a message to inspect its complete JSON and original record.');
}
function showDetails(row) {
  selected = row;
  renderDetailHint();
  $('detail').textContent = row ? (row.view.type === 'unparseable' ? row.view.json : JsonView.format(row.view.json)) || JSON.stringify(row, null, 2) : '';
  renderTransfer();
}
function renderTransfer() {
  const transfer = live.status?.transfer;
  let reason = '';
  if (offline) reason = t('Offline replay does not support manual transfer.');
  else if (!transfer) reason = t('Connecting to the panel.');
  else if (transfer.reason) reason = t(transfer.reason);
  else if (!selected) reason = t('Select a kernel message from the current simulation.');
  else {
    const key = rowKey(selected);
    const retained = (live.pinned && rowKey(live.pinned) === key) || live.records.some(row => rowKey(row) === key);
    if (selected.session !== live.status.sim || !selected.kernel_line || !retained) reason = t('Only retained complete kernel messages from the current simulation can be transferred.');
  }
  $('transfer').disabled = !!reason || sendingTransfer;
  $('transfer-hint').textContent = [t(requestMark(selected)), reason].filter(Boolean).join(' · ');
}
const searchView = row => ({summary: ui(row.view.text ?? row.view.summary), origin: t(row.view.origin), status: t(row.view.status)});
function renderTimeline() {
  searchView.language = I18n.language;
  const state = data(), previous = $('type').value;
  if (indexedRecords !== state.records) {
    indexedRecords = state.records;
    knownTypes = [...new Set(state.records.map(row => row.view.type))].sort();
    $('type').replaceChildren(new Option(t('All types'), '')); knownTypes.forEach(kind => $('type').add(new Option(kind, kind))); if (knownTypes.includes(previous)) $('type').value = previous;
  }
  $('type').options[0].textContent = t('All types');
  const query = $('search').value.toLocaleLowerCase(), session = $('session').value, origin = $('origin').value, forwarded = $('status-filter').value, kind = $('type').value;
  const rows = state.records.filter(row => (!session || row.session === session) && (!origin || row.view.origin === origin) && (!forwarded || row.view.status === forwarded) && (!kind || row.view.type === kind) && (!query || JsonView.matches(row, query, searchView))), shown = rows.slice(-2000);
  $('pinned-request').hidden = !state.pinned || requestMark(state.pinned) !== live.status.transfer.current_label || (!!session && session !== state.pinned.session);
  const scroll = $('timeline-scroll').scrollTop, root = $('messages'), kept = new Set(shown), next = new Map();
  timelineRows.forEach((tr, row) => { if (!kept.has(row)) tr.remove(); });
  let anchor = root.firstElementChild;
  shown.forEach(row => {
    let tr = timelineRows.get(row);
    if (!tr) {
      tr = make('tr', undefined, row.view.level); tr.tabIndex = 0; tr.setAttribute('aria-label', `${row.view.type} ${ui(row.view.text ?? row.view.summary)}`);
      [row.timestamp.slice(11, 23), row.view.origin, row.view.status || '—', row.view.type, row.view.summary].forEach(value => tr.append(make('td', value)));
      tr.append(make('td', '', 'request-mark'));
      const select = () => { document.querySelector('#messages tr.selected')?.classList.remove('selected'); tr.classList.add('selected'); showDetails(row); };
      tr.onclick = select; tr.onkeydown = event => { if (event.key === 'Enter') select(); };
    }
    const columns = [row.timestamp.slice(11, 23), t(row.view.origin), t(row.view.status) || '—', row.view.type, ui(row.view.text ?? row.view.summary)];
    columns.forEach((value, index) => { if (tr.children[index].textContent !== value) tr.children[index].textContent = value; });
    tr.setAttribute('aria-label', `${row.view.type} ${columns[4]}`);
    const mark = t(requestMark(row));
    if (tr.lastElementChild.textContent !== mark) tr.lastElementChild.textContent = mark;
    tr.classList.toggle('selected', !!selected && rowKey(selected) === rowKey(row));
    if (tr === anchor) anchor = anchor.nextElementSibling;
    else root.insertBefore(tr, anchor);
    next.set(row, tr);
  });
  timelineRows = next;
  $('empty').hidden = rows.length > 0; $('empty').textContent = state.records.length ? t('No records match the filters.') : t('Waiting for a simulation. All traffic will appear here.'); $('message-count').textContent = t('Showing %s / matching %s / total %s records', shown.length, rows.length, state.records.length);
  $('timeline-scroll').scrollTop = $('scroll').checked ? $('timeline-scroll').scrollHeight : scroll;
}
function renderAgents(items) {
  const root = $('agent-content'), opened = new Set([...root.querySelectorAll('details[open]')].map(item => item.dataset.key)); root.replaceChildren();
  items.forEach(context => { const card = make('div', undefined, 'content-card'); card.append(make('h2', t('%s · agents', context.scene || context.id))); const grid = make('div', undefined, 'agent-grid');
    const observations = make('div'), replies = make('div'); observations.append(make('h3', t('Latest observations'))); replies.append(make('h3', t('Actions delivered to the kernel')));
    Object.values(context.agents).forEach(agent => { const entry = make('details'); entry.dataset.key = `${context.id}/${agent.character}`; entry.open = opened.has(entry.dataset.key); entry.append(make('summary', `${agent.name} (${agent.character})`), make('pre', JSON.stringify(agent.observation, null, 2))); observations.append(entry); });
    if (!Object.keys(context.agents).length) observations.append(make('p', t('No observations yet.')));
    replies.append(table([t('Episode'), 'tick', t('Character'), t('Action'), t('Source')], context.replies.map(row => [row.episode, row.tick, row.name, row.action, t(row.source)]))); grid.append(observations, replies); card.append(grid); root.append(card); });
  if (!items.length) root.append(make('p', t('Waiting for observations.'), 'empty'));
}
function renderEvents(items) {
  const root = $('world-events'), opened = new Set([...root.querySelectorAll('details[open]')].map(item => item.dataset.key)); root.replaceChildren(); let count = 0;
  items.forEach(context => context.events.forEach(row => { const tr = make('tr'); [row.episode, row.tick, row.event.kind, Object.entries(row.labels).map(([key, value]) => `${key}: ${value}`).join(' · ')].forEach(value => tr.append(make('td', value))); const td = make('td'); const entry = details(row.event); entry.dataset.key = `${context.id}/${row.id}`; entry.open = opened.has(entry.dataset.key); td.append(entry); tr.append(td); root.append(tr); count++; })); $('event-empty').hidden = count > 0;
}
function renderSignals(items) {
  const root = $('signal-content'); root.replaceChildren(); let count = 0;
  items.forEach(context => context.signals.forEach(channel => { const card = make('section', undefined, 'content-card'); const heading = make('h2', channel.name); heading.append(make('small', `${channel.id} · ${context.scene}`)); card.append(heading); const wrapper = make('div', undefined, 'signal-table'); wrapper.append(table([t('Episode'), 'tick', t('Character'), t('Rule'), ...channel.fields], channel.rows.map(row => [row.episode, row.tick, row.actor, row.rule, ...row.values]))); card.append(wrapper); if (!channel.fields.length) card.append(make('p', t('This channel declares no fields.'))); if (!channel.rows.length) card.append(make('p', t('No signals received yet.'))); root.append(card); count++; }));
  if (!count) root.append(make('p', t('Outbound channels from hello appear here, with tables in declared field order.'), 'empty'));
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
  if (expired && !window.confirm(t(transfer.confirmation))) return;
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
$('pysim-choose').onclick = () => $('pysim-file').click();
$('pysim-file').onchange = () => renderHub();
$('pysim-form').onsubmit = event => { event.preventDefault(); const file = $('pysim-file').files[0]; if (file) post(`/api/pysim?name=${encodeURIComponent(file.name)}`, file, 'application/octet-stream').catch(failure); };
$('open').onclick = () => $('file').click(); $('file').onchange = async () => { const file = $('file').files[0]; if (!file) return; try { const response = await fetch('/api/replay', {method: 'POST', headers: {'Content-Type': 'application/x-ndjson'}, body: file}), result = await response.json(); if (!response.ok) throw Object.assign(new Error(result.message), result); offline = result.replay; savedReplay = file; selected = null; indexedRecords = null; $('record-mode').textContent = t('Offline replay · %s', file.name); $('live').hidden = false; $('error').hidden = true; render(); } catch (error) { failure(error); } $('file').value = ''; };
$('live').onclick = () => { offline = null; savedReplay = null; selected = null; indexedRecords = null; $('record-mode').textContent = t('Live recording'); $('live').hidden = true; render(); };
$('save').onclick = async () => { try { const blob = offline ? savedReplay : await (await fetch('/api/record')).blob(); const url = URL.createObjectURL(blob), anchor = make('a'); anchor.href = url; anchor.download = 'sim-gateway.jsonl'; anchor.click(); setTimeout(() => URL.revokeObjectURL(url), 1000); } catch (error) { failure(error); } };
Promise.all([fetch('/api/state').then(response => response.json()), fetch('/zh_CN.json').then(response => response.json())]).then(([value, catalog]) => { I18n.init(value.status.language, catalog); merge(value); const events = new EventSource(`/api/events?after=${live.cursor}`); events.onmessage = event => merge(JSON.parse(event.data)); events.onopen = () => { transport = 'Panel service connected · forwarding does not depend on this page'; $('transport').textContent = t(transport); }; events.onerror = () => { transport = 'Panel service disconnected; reconnecting…'; $('transport').textContent = t(transport); }; }).catch(failure);

$('language').onchange = async () => {
  const language = $('language').value;
  changingLanguage = true;
  try { await post('/api/language', {language}); }
  catch (error) { failure(error); }
  finally { changingLanguage = false; render(); }
};
