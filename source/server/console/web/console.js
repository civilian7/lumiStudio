'use strict';

const SECTIONS = ['overview', 'services', 'databases', 'access', 'log', 'history'];
const MASK = '***';
const PORTS = { postgresql: 5432, mysql: 3306, mssql: 1433, oracle: 1521 };
const KINDS = [['postgresql', 'PostgreSQL'], ['mysql', 'MySQL'], ['mssql', 'SQL Server'], ['oracle', 'Oracle'], ['sqlite', 'SQLite']];
const SECRET_SHOWN = /^(env|file|dpapi):/;

let language = localStorage.getItem('language') ?? (navigator.language.startsWith('ko') ? 'ko' : 'en');
let token = sessionStorage.getItem('token') ?? '';
let section = 'overview';
let state = null;          // the supervisor's, every other second
let draft = null;          // the configuration with the changes that are not applied
let served = null;         // services with their routes
let pools = [];
let chosenService = '';
let serviceTab = 'routes';
let databaseTests = {};
let logQuery = { text: '', level: '', since: '1h' };
let samples = [];          // requests and failures of a minute, over time
let shownJob = null;       // the number of the last job whose report was shown
let jobDialog = null;
let isLost = false;

const t = key => (TEXTS[key] ?? [key, key])[language === 'ko' ? 0 : 1];
const $ = id => document.getElementById(id);

// elements: texts are always texts, never markup
function h(tag, options = {}, ...children) {
  const element = document.createElement(tag);
  for (const [key, value] of Object.entries(options)) {
    if (value === undefined || value === null || value === false) continue;
    if (key.startsWith('on')) element.addEventListener(key.slice(2), value);
    else if (key === 'value') element.value = value;
    else element.setAttribute(key, value === true ? '' : value);
  }
  return fill(element, children);
}

// these in it and nothing else; what is null or false is left out
function fill(element, ...children) {
  element.replaceChildren(...children.flat(2).filter(child => child !== null && child !== undefined && child !== false));
  return element;
}

class ApiError extends Error {
  constructor(status, text) { super(text); this.status = status; }
}

async function api(method, address, body) {
  let answer;
  try {
    answer = await fetch('/api/' + address, {
      method, headers: { Authorization: 'Bearer ' + token, ...(body && { 'Content-Type': 'application/json' }) },
      body: body && JSON.stringify(body),
    });
  } catch {
    throw new ApiError(0, t('lost'));
  }
  const text = await answer.text();
  const data = text ? JSON.parse(text) : {};
  if (answer.status === 401) { token = ''; sessionStorage.removeItem('token'); showDoor(); }
  if (!answer.ok) throw new ApiError(answer.status, data.detail || data.title || String(answer.status));
  return data;
}

let noticeTimer = 0;
function notify(text, isBad = false) {
  const notice = $('notice');
  notice.textContent = text;
  notice.className = isBad ? 'bad' : '';
  notice.hidden = false;
  clearTimeout(noticeTimer);
  noticeTimer = setTimeout(() => { notice.hidden = true; }, isBad ? 9000 : 4000);
}

// what a click does: its button waits, a fault is told
const act = work => async event => {
  const button = event?.currentTarget;
  if (button) button.disabled = true;
  try { await work(event); } catch (error) { if (error.status !== 401) notify(error.message, true); }
  finally { if (button) button.disabled = false; }
};
const button = (key, work, options = {}) => h('button', { type: 'button', onclick: act(work), ...options }, t(key));

// ---- small parts

const isKorean = () => language === 'ko';
const count = value => (value ?? 0).toLocaleString(isKorean() ? 'ko' : 'en');
const milliseconds = value => (value ?? 0) >= 100 ? count(Math.round(value)) + ' ms' : (value ?? 0).toFixed(value < 10 ? 2 : 1) + ' ms';
const when = text => text ? new Date(text).toLocaleString(isKorean() ? 'ko' : 'en') : '';

function duration(from) {
  const minutes = Math.max(0, Math.floor((Date.now() - new Date(from)) / 60000));
  const [days, hours] = [Math.floor(minutes / 1440), Math.floor(minutes / 60) % 24];
  if (days) return `${days}${t('days')} ${hours}${t('hours')}`;
  if (hours) return `${hours}${t('hours')} ${minutes % 60}${t('minutes')}`;
  return `${minutes}${t('minutes')}`;
}

const head = (key, ...tools) => h('div', { class: 'head' }, h('h2', {}, t(key)), h('span', { class: 'space' }), tools);
const table = (columns, rows, options = {}) => h('div', { class: 'scroll' }, h('table', options,
  columns.length ? h('thead', {}, h('tr', {}, columns.map(([key, kind]) => h('th', { class: kind, scope: 'col' }, key ? t(key) : '')))) : null,
  h('tbody', {}, rows)));
const cell = (content, kind) => h('td', { class: kind }, content ?? '');
const texts = (entries, kind) => h('ul', { class: 'texts' }, entries.map(entry => h('li', { class: kind }, entry)));
const empty = key => h('div', { class: 'empty' }, t(key));

function dialog(title, body, tools, onClose) {
  title = title.replace(/…$/, '');
  const window = h('dialog', { 'aria-label': title }, h('h2', {}, title), h('div', { class: 'body' }, body), h('div', { class: 'foot' }, tools));
  window.addEventListener('close', () => { window.remove(); onClose?.(); });
  document.body.append(window);
  window.showModal();
  return window;
}
const closing = (key = 'cancel') => h('button', { type: 'button', onclick: event => event.currentTarget.closest('dialog').close() }, t(key));

const ask = (question, yes, work) => {
  const window = dialog(question, [], [closing(), button(yes, async () => { await work(); window.close(); }, { class: 'main' })]);
};

// ---- a form over a part of the configuration: gives the values that were changed

let fieldNumber = 0;
function field(label, control, isNeeded) {
  control.id ||= 'field' + ++fieldNumber;
  return h('div', { class: 'field' }, h('label', { for: control.id, class: isNeeded && 'need' }, label), control);
}

// shape: name, type, required, min, max, choices, secret, items, fields, label, standard
function formField(shape, value, path, collectors) {
  const place = [...path, shape.name];
  const label = shape.label ?? shape.name;
  const report = given => { if (given !== undefined) return { path: place, ...(given === null ? { remove: true } : { value: given }) }; };

  if (shape.type === 'object') {
    const parts = shape.fields.map(part => formField(part, value?.[part.name], place, collectors));
    return h('fieldset', {}, h('legend', {}, label), parts);
  }
  if (shape.secret) {
    const box = h('input', { type: 'password', autocomplete: 'new-password', placeholder: value ? (SECRET_SHOWN.test(value) ? value : t('secretSet')) : '' });
    let isRemoved = false;
    collectors.push(() => box.value ? { path: place, secret: box.value } : isRemoved ? report(null) : undefined);
    const row = field(label, box, shape.required);
    if (value && !shape.required) row.append(h('span'), h('div', {}, h('button', { type: 'button', onclick: event => {
      isRemoved = true; box.placeholder = ''; box.value = ''; event.currentTarget.remove();
    } }, t('remove'))));
    return row;
  }
  if (shape.type === 'boolean') {
    const box = h('input', { type: 'checkbox', checked: value === true });
    collectors.push(() => box.checked !== (value === true) ? report(box.checked) : undefined);
    return field(label, box);
  }
  if (shape.choices) {
    const box = h('select', {}, [...(shape.required && value ? [] : ['']), ...shape.choices].map(choice => h('option', { selected: choice === (value ?? '') }, choice)));
    collectors.push(() => box.value !== (value ?? '') ? report(box.value || null) : undefined);
    return field(label, box, shape.required);
  }
  if (shape.type === 'array') {
    const isLines = ['text', 'date'].includes(shape.items.type);
    const old = value ? (isLines ? value.join('\n') : JSON.stringify(value, null, 2)) : '';
    const box = h('textarea', { value: old, spellcheck: 'false' });
    collectors.push(() => {
      if (box.value === old) return undefined;
      if (!box.value.trim()) return report(null);
      if (isLines) return report(box.value.split('\n').map(line => line.trim()).filter(Boolean));
      try { return report(JSON.parse(box.value)); } catch (error) { throw new Error(`${label}: ${error.message}`); }
    });
    return field(label, box, shape.required);
  }

  const isNumber = shape.type === 'integer' || shape.type === 'number';
  const old = value === undefined || value === null ? '' : String(value);
  const box = h('input', { type: isNumber ? 'number' : 'text', value: old, min: shape.min, max: shape.max, step: shape.type === 'number' ? 'any' : undefined,
    maxlength: shape.maxLength, placeholder: shape.standard, spellcheck: 'false' });
  collectors.push(() => {
    if (!box.checkValidity()) throw new Error(`${label}: ${box.validationMessage}`);
    if (box.value === old) return undefined;
    return report(box.value === '' ? null : isNumber ? Number(box.value) : box.value);
  });
  return field(label, box, shape.required);
}

async function saveFields(collectors) {
  const found = collectors.map(collect => collect()).filter(Boolean);
  const values = found.filter(entry => !('secret' in entry));
  if (values.length) await api('POST', 'draft/values', { values });
  for (const entry of found.filter(entry => 'secret' in entry)) await api('POST', 'draft/secret', { path: entry.path, value: entry.secret });
  await loadDraft();
  return found.length > 0;
}

const setValues = async (...values) => { await api('POST', 'draft/values', { values }); await loadDraft(); render(); };

// ---- the frame

function stateText() {
  const { server } = state;
  if (server.state === 'running' && !server.worker?.ready) return ['notReady', 'warn'];
  return [server.state, { running: 'good', stopped: 'soft', waiting: 'bad' }[server.state] ?? 'warn'];
}

function renderTop() {
  const languageButton = h('button', { type: 'button', class: 'link', onclick: () => {
    language = isKorean() ? 'en' : 'ko';
    localStorage.setItem('language', language);
    document.documentElement.lang = language;
    renderFrame(); if (token) render(); else showDoor();
  } }, isKorean() ? 'English' : '한국어');
  if (!state) { fill($('top'), h('h1', {}, 'lumiserver'), h('span', { class: 'space' }), languageButton); return; }

  const [key, kind] = stateText();
  const { server, job } = state;
  const change = action => button(action, () => startJob('server', { action }), { disabled: job.running });
  fill($('top'), h('h1', {}, state.title), h('span', { class: `state ${isLost ? 'bad' : kind}` }, t(isLost ? 'lost' : key)),
    server.worker && h('span', { class: 'mono soft' }, `${server.worker.address}:${server.worker.port}`), h('span', { class: 'space' }),
    { stopped: ['start'], waiting: ['start', 'stop'] }[server.state]?.map(change) ?? [change('stop'), change('restart')], h('span', { class: 'soft' }, state.user), languageButton,
    h('button', { type: 'button', class: 'link', onclick: act(async () => {
      await api('POST', 'leave', {}); token = ''; sessionStorage.removeItem('token'); showDoor();
    }) }, t('leave')));
}

function renderSections() {
  fill($('sections'), ...SECTIONS.map(key => h('button', { type: 'button', 'aria-current': key === section && 'page',
    onclick: () => openSection(key) }, t(key))));
}

function renderDraft() {
  const isChanged = draft && (draft.changes.length > 0 || draft.packages.length > 0);
  $('draft').hidden = !isChanged;
  if (!isChanged) return;
  const isBusy = state?.job.running;
  fill($('draft'), h('strong', {}, `${t('notApplied')} ${draft.changes.length + draft.packages.length}`),
    draft.outdated ? h('span', { class: 'paths bad' }, t('outdated')) : h('span', { class: 'paths mono' }, [...draft.packages, ...draft.changes.map(change => change.path)].join(', ')),
    button('view', async () => { dialog(t('notApplied'), changeList(), [closing('close')]); }),
    button('discard', async () => ask(t('confirmDiscard'), 'discard', async () => { await api('POST', 'draft/discard', {}); await loadDraft(); render(); }), { disabled: isBusy }),
    button('check', async () => showReport(await api('POST', 'draft/check', {})), { disabled: isBusy || draft.outdated }),
    button('apply', async () => {
      const window = dialog(t('apply'), changeList(), [closing(), button('applyNow', async () => { await startJob('draft/apply', {}); window.close(); }, { class: 'main' })]);
    }, { class: 'main', disabled: isBusy || draft.outdated }));
}

const changeList = () => [draft.packages.length > 0 && texts(draft.packages),
  draft.changes.length > 0 && table([['item'], ['before'], ['after']],
    draft.changes.map(change => h('tr', {}, cell(change.path, 'mono'), cell(change.before, 'mono long soft'), cell(change.after, 'mono long'))))];

function renderFrame() { renderTop(); renderSections(); renderDraft(); }

function showDoor() {
  state = draft = served = null;
  document.querySelectorAll('dialog').forEach(window => window.close());
  renderTop();
  fill($('sections'));
  $('draft').hidden = true;
  fill($('main'), h('div', { class: 'card door' }, h('p', {}, t('door')), h('p', { class: 'mono' }, 'lumiserverctl console')));
}

// ---- jobs: a change of the server, watched until it is over

async function startJob(address, body) {
  await api('POST', address, body);
  await loadState();
}

function reportBody(report) {
  const kind = { done: 'good', checked: 'good' }[report.result] ?? 'bad';
  return [h('strong', { class: `state ${kind}` }, t(report.result)),
    report.errors?.length > 0 && texts(report.errors, 'bad'), report.warnings?.length > 0 && texts(report.warnings, 'warn'),
    report.server && h('div', { class: 'soft' }, report.server)];
}
const showReport = report => dialog(t('result'), reportBody(report), [closing('close')]);

async function watchJob() {
  const { job, server } = state;
  if (shownJob === null) shownJob = job.running ? job.number - 1 : job.number;
  if (job.running) {
    const line = [t(stateText()[0]), server.worker ? `${t('underWay')} ${count(server.worker.activeRequests)}` : ''].filter(Boolean).join(' · ');
    if (!jobDialog) {
      jobDialog = dialog(t('working'), h('div', { class: 'state warn' }), []);
      jobDialog.addEventListener('cancel', event => event.preventDefault());
    }
    jobDialog.querySelector('.state').textContent = line;
    return;
  }
  if (jobDialog) { jobDialog.close(); jobDialog = null; }
  if (job.number === shownJob) return;
  shownJob = job.number;
  await loadDraft();
  served = null;
  const { report } = job;
  if (report.result === 'done' && !report.warnings?.length) notify(t(['apply', 'rollback', 'release'].includes(job.action) ? 'done' : stateText()[0]));
  else showReport(report);
  await openSection(section);
}

// ---- overview

function graph() {
  const [width, height] = [300, 70];
  const highest = Math.max(1, ...samples.map(sample => sample[0]));
  const line = place => samples.map((sample, index) => `${(index / Math.max(1, samples.length - 1)) * width},${height - 2 - (sample[place] / highest) * (height - 6)}`).join(' ');
  const picture = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  picture.setAttribute('viewBox', `0 0 ${width} ${height}`);
  picture.setAttribute('preserveAspectRatio', 'none');
  picture.setAttribute('role', 'img');
  picture.setAttribute('aria-label', t('perMinute'));
  for (const [place, kind] of [[0, 'requests'], [1, 'failures']]) {
    if (place && !samples.some(sample => sample[place])) continue;
    const shape = document.createElementNS('http://www.w3.org/2000/svg', 'polyline');
    shape.setAttribute('points', line(place));
    shape.setAttribute('class', kind);
    picture.append(shape);
  }
  return h('div', { class: 'graph' }, picture);
}

function renderOverview() {
  const { server } = state;
  const worker = server.worker;
  const figure = (key, value, kind) => h('div', {}, h('div', { class: 'soft' }, t(key)), h('div', { class: `value ${kind ?? ''}` }, value));
  const parts = [head('overview')];
  if (worker) {
    const counts = worker.counts;
    parts.push(h('div', { class: 'figures' }, figure('uptime', duration(worker.startedAt)), figure('requests', count(counts.requests)),
      figure('clientErrors', count(counts.clientErrors)), figure('failures', count(counts.failures), counts.failures > 0 && 'bad'),
      figure('average', milliseconds(counts.averageMs)), figure('underWay', count(worker.activeRequests))),
      h('h3', {}, `${t('perMinute')} ${count(counts.lastMinute.requests)}`), graph());
    if (worker.warnings.length) parts.push(h('h3', {}, t('warnings')), texts(worker.warnings, 'warn'));
  }
  if (server.restarts > 0) parts.push(h('p', { class: 'warn' }, `${t('restarts')} ${server.restarts} · ${t('lastExit')} ${server.lastExitCode}`));
  if (!worker && served?.errors?.length) parts.push(h('h3', {}, t('errors')), texts(served.errors, 'bad'));
  if (pools.some(pool => 'maxPool' in pool)) parts.push(h('h3', {}, t('pools')), poolTable());
  fill($('main'), ...parts);
}

const poolText = pool => 'maxPool' in pool ? `${pool.inUse} / ${pool.idle} / ${pool.maxPool}` : '—';
const poolTable = () => table([['name'], ['pool', 'number'], ['queue', 'number']],
  pools.map(pool => h('tr', {}, cell(pool.name), cell(poolText(pool), 'number'), cell(count(pool.waiting), 'number'))));

// ---- services

const configured = () => Object.entries(draft.config.services ?? {});
const servedNow = name => served?.services.find(service => service.name === name);
const isPending = name => draft.changes.some(change => change.path === 'services' || change.path === `services.${name}` || change.path.startsWith(`services.${name}.`));

function sumCounts(service) {
  const sum = { requests: 0, failures: 0, time: 0 };
  for (const { counts } of service?.routes ?? []) if (counts) {
    sum.requests += counts.requests; sum.failures += counts.failures; sum.time += counts.averageMs * counts.requests;
  }
  return { ...sum, averageMs: sum.requests ? sum.time / sum.requests : 0 };
}

function renderServices() {
  const names = configured().map(([name]) => name);
  if (!names.includes(chosenService)) chosenService = names[0] ?? '';
  const chosen = draft.config.services?.[chosenService];
  const isOn = chosen?.enabled !== false;
  const place = ['services', chosenService];
  const parts = [head('services', button('register', openRegister, { class: 'main' }),
    chosen && button(isOn ? 'disable' : 'enable', () => setValues({ path: [...place, 'enabled'], ...(isOn ? { value: false } : { remove: true }) })),
    chosen && button('remove', async () => ask(`${chosenService} — ${t('confirmRemove')}`, 'remove', () => setValues({ path: place, remove: true }))))];
  if (served?.errors?.length) parts.push(texts(served.errors, 'bad'));

  if (!names.length) parts.push(empty('noServices'));
  else {
    parts.push(table([['name'], ['package'], ['state'], ['requests', 'number'], ['failures', 'number'], ['average', 'number']], configured().map(([name, entry]) => {
      const service = served?.running && servedNow(name);
      const sum = sumCounts(service);
      const [key, kind] = isPending(name) ? ['pending', 'warn'] : entry.enabled === false ? ['disabled', 'soft'] : service ? ['running', 'good'] : ['stopped', 'soft'];
      const choose = () => { chosenService = name; render(); };
      return h('tr', { class: `pick ${name === chosenService ? 'chosen' : ''}`, onclick: choose }, cell(h('button', { type: 'button', class: 'link', onclick: choose }, name)),
        cell(entry.package, 'mono'), cell(t(key), `state ${kind}`), cell(service ? count(sum.requests) : '—', 'number'),
        cell(service ? count(sum.failures) : '—', `number ${sum.failures ? 'bad' : ''}`), cell(service ? milliseconds(sum.averageMs) : '—', 'number'));
    })));
    parts.push(h('div', { class: 'tabs', role: 'tablist' }, ['routes', 'settings'].map(key => h('button', { type: 'button', role: 'tab', 'aria-selected': String(key === serviceTab),
      onclick: () => { serviceTab = key; render(); } }, t(key)))));
    const service = draft.described[chosenService] ?? servedNow(chosenService);
    parts.push(serviceTab === 'routes' ? routeTable(service) : settingsForm(service, chosen));
  }
  fill($('main'), ...parts);
}

function routeTable(service) {
  if (!service) return empty('stopped');
  const who = route => route.anonymous ? t('anonymous') : route.roles.length ? route.roles.map(role => role.replaceAll('|', ' | ')).join(', ') : t('anyUser');
  return h('div', {}, table([['method'], ['address'], ['input'], ['answer'], ['who'], ['requests', 'number'], ['failures', 'number'], ['average', 'number'], ['longest', 'number']],
    service.routes.map(route => h('tr', {}, cell(route.method, 'mono'), cell(route.path, 'mono'), cell(route.input || '—', 'mono'), cell(route.answer || '—', 'mono'), cell(who(route)),
      ...(route.counts ? [cell(count(route.counts.requests), 'number'), cell(count(route.counts.failures), `number ${route.counts.failures ? 'bad' : ''}`),
        cell(milliseconds(route.counts.averageMs), 'number'), cell(milliseconds(route.counts.longestMs), 'number')] : ['', '', '', ''].map(() => cell('—', 'number')))))),
    service.databases?.length > 0 && h('p', { class: 'soft' }, `${t('usesDatabase')}: ${service.databases.join(', ')}`));
}

function settingsForm(service, entry) {
  if (!service) return empty('noShape');
  if (!service.settings?.length) return empty('noSettings');
  const collectors = [];
  const fields = service.settings.map(shape => formField(shape, entry.settings?.[shape.name], ['services', chosenService, 'settings'], collectors));
  return h('form', { class: 'form', onsubmit: event => event.preventDefault() }, fields,
    h('div', {}, button('keep', async () => { await saveFields(collectors); render(); }, { class: 'main' })));
}

async function openRegister() {
  const { folder, files } = await api('GET', 'incoming');
  if (!files.length) { dialog(t('incoming'), [h('div', { class: 'mono' }, folder), empty('noIncoming')], [closing('close')]); return; }
  let file = files[0].name;
  const shared = new Set();
  const list = h('div', {});
  const renderFiles = () => list.replaceChildren(table([['incoming'], ['size', 'number'], ['time'], ['shared']], files.map(entry => h('tr', {},
    cell(h('label', { class: 'mono' }, h('input', { type: 'radio', name: 'file', checked: entry.name === file, onchange: () => { file = entry.name; shared.delete(file); renderFiles(); } }), ' ', entry.name)),
    cell(count(entry.size), 'number'), cell(when(entry.time)),
    cell(h('input', { type: 'checkbox', 'aria-label': `${t('shared')}: ${entry.name}`, checked: shared.has(entry.name), disabled: entry.name === file,
      onchange: event => { if (event.target.checked) shared.add(entry.name); else shared.delete(entry.name); } }))))));
  renderFiles();
  const window = dialog(t('register'), [h('div', { class: 'mono soft' }, folder), list], [closing(), button('addToDraft', async () => {
    const report = await api('POST', 'draft/package', { file, shared: [...shared] });
    window.close();
    await loadDraft();
    if (report.services?.length) { chosenService = report.services[0].name; serviceTab = report.services[0].settings?.length ? 'settings' : 'routes'; }
    render();
    if (report.result !== 'checked' || report.warnings.length) showReport(report);
  }, { class: 'main' })]);
}

// ---- databases

function renderDatabases() {
  const names = Object.keys(draft.config.databases ?? {});
  const users = name => (served?.services ?? []).filter(service => service.databases?.includes(name)).map(service => service.name).join(', ');
  const rows = names.map(name => {
    const pool = pools.find(entry => entry.name === name) ?? {};
    const test = databaseTests[name];
    return h('tr', {}, cell(name), cell(draft.config.databases[name].uri, 'mono long'), cell(poolText(pool), 'number'), cell(count(pool.waiting), 'number'), cell(users(name)),
      cell(test && [h('span', { class: `state ${test.ok ? 'good' : 'bad'}` }, t(test.ok ? 'reached' : 'notReached')), test.error && h('div', { class: 'bad' }, test.error)]),
      cell(h('span', { class: 'head' }, button('edit', async () => openDatabase(name)), button('remove', async () => ask(`${name} — ${t('confirmRemove')}`, 'remove', () => setValues({ path: ['databases', name], remove: true }))))));
  });
  fill($('main'), head('databases', names.length > 0 && button('test', async () => {
    const report = await api('POST', 'draft/check', { databases: true });
    databaseTests = Object.fromEntries((report.databases ?? []).map(entry => [entry.name, entry]));
    if (!report.databases?.length) showReport(report);
    renderDatabases();
  }), button('add', async () => openDatabase(''), { class: 'main' })),
  names.length ? table([['name'], ['uri'], ['pool', 'number'], ['queue', 'number'], ['usedBy'], ['state'], ['']], rows) : empty('noDatabases'));
}

function openDatabase(name) {
  const entry = draft.config.databases?.[name] ?? {};
  const place = () => ['databases', name || nameBox.value.trim()];
  const nameBox = h('input', { value: name || (Object.keys(draft.config.databases ?? {}).length ? '' : 'main'), disabled: name !== '', spellcheck: 'false' });
  const uri = h('input', { value: entry.uri ?? '', spellcheck: 'false' });
  const collectors = [];
  const body = [field(t('name'), nameBox, true)];

  if (!name) {
    const kind = h('select', {}, KINDS.map(([value, text]) => h('option', { value }, text)), h('option', { value: '' }, t('other')));
    const [host, port, database, user] = ['localhost', PORTS.postgresql, '', ''].map(value => h('input', { value, spellcheck: 'false' }));
    const parts = [field(t('host'), host, true), field(t('port'), port), field(t('database'), database, true), field(t('user'), user)];
    const compose = () => {
      const isFile = kind.value === 'sqlite';
      parts.forEach((part, index) => { part.hidden = !kind.value || (isFile && index !== 2); });
      parts[2].firstChild.textContent = t(isFile ? 'file' : 'database');
      if (!kind.value) return;
      uri.value = isFile ? database.value : `${kind.value}://${user.value ? encodeURIComponent(user.value) + '@' : ''}${host.value}${port.value ? ':' + port.value : ''}/${database.value}`;
    };
    kind.addEventListener('change', () => { port.value = PORTS[kind.value] ?? ''; compose(); });
    [host, port, database, user].forEach(box => box.addEventListener('input', compose));
    body.push(field(t('kind'), kind), ...parts);
    compose();
  }
  body.push(field(t('uri'), uri, true));
  collectors.push(() => {
    if (!uri.value.trim()) throw new Error(`${t('uri')}: ${t('file')} / ${t('host')}`);
    return uri.value !== (entry.uri ?? '') && { path: [...place(), 'uri'], value: uri.value.trim() };
  });
  const rest = [];
  for (const shape of [{ name: 'password', type: 'text', secret: true }, { name: 'maxPool', type: 'integer', min: 1 }, { name: 'waitSeconds', type: 'integer', min: 1 },
    { name: 'initSql', type: 'array', items: { type: 'text' } }]) {
    body.push(formField({ ...shape, label: t(shape.name) }, entry[shape.name], ['databases', name], rest));
  }
  // the name of a new one is known at the end only
  collectors.push(...rest.map(collect => () => { const found = collect(); return found && { ...found, path: [...place(), ...found.path.slice(2)] }; }));

  const window = dialog(name || t('databases'), h('form', { class: 'form', onsubmit: event => event.preventDefault() }, body), [closing(), button('keep', async () => {
    if (!place()[1]) { nameBox.focus(); throw new Error(t('name')); }
    if (!name && draft.config.databases?.[place()[1]]) throw new Error(t('nameTaken'));
    await saveFields(collectors);
    delete databaseTests[place()[1]];
    window.close();
    render();
  }, { class: 'main' })]);
}

// ---- access

function plainSecrets(json, path = []) {
  return Object.entries(json ?? {}).flatMap(([key, value]) => value && typeof value === 'object' && !Array.isArray(value) ? plainSecrets(value, [...path, key])
    : typeof value === 'string' && value.includes(MASK) ? [[...path, key]] : []);
}

function renderAccess() {
  const { config, defaultLimits } = draft;
  const groups = {
    listen: [{ name: 'address', type: 'text', standard: '127.0.0.1' }, { name: 'port', type: 'integer', min: 0, max: 65535 }],
    auth: [{ name: 'jwks', type: 'text' }, { name: 'secret', type: 'text', secret: true }, { name: 'issuer', type: 'text' }, { name: 'audience', type: 'text' }],
    cors: [{ name: 'origins', type: 'array', items: { type: 'text' } }],
    limits: Object.keys(defaultLimits).map(name => ({ name, type: 'integer', min: 0, standard: defaultLimits[name] })),
    log: [{ name: 'folder', type: 'text' }],
  };
  const collectors = [];
  const cards = Object.entries(groups).map(([group, shapes]) => h('div', { class: 'card' }, h('h3', {}, t(group)),
    h('div', { class: 'form' }, shapes.map(shape => formField({ ...shape, label: t(shape.name) }, config[group]?.[shape.name], [group], collectors)))));
  const plain = plainSecrets(config);
  fill($('main'), head('access', button('keep', async () => { await saveFields(collectors); render(); }, { class: 'main' })),
    ...(plain.length ? [h('h3', {}, t('plainSecret')), texts(plain.map(path => h('span', {}, h('span', { class: 'mono' }, path.join('.')), ' ',
      button('toSecret', async () => { await api('POST', 'draft/hide', { path }); await loadDraft(); render(); }))), 'warn')] : []), ...cards);
}

// ---- log

async function renderLog() {
  const text = h('input', { value: logQuery.text, placeholder: t('search'), 'aria-label': t('search'), spellcheck: 'false' });
  const level = h('select', { 'aria-label': t('allLevels') }, [['', t('allLevels')], ['info', 'INFO'], ['warn', 'WARN'], ['error', 'ERROR']].map(([value, label]) => h('option', { value, selected: value === logQuery.level }, label)));
  const since = h('select', { 'aria-label': t('time') }, [['10m', 'lastMinutes'], ['1h', 'lastHour'], ['1d', 'lastDay'], ['7d', 'lastWeek'], ['', 'anyTime']].map(([value, key]) => h('option', { value, selected: value === logQuery.since }, t(key))));
  const search = async () => { logQuery = { text: text.value.trim(), level: level.value, since: since.value }; await renderLog(); };
  const form = h('form', { class: 'filters', onsubmit: event => { event.preventDefault(); act(search)(); } }, text, level, since, h('button', { class: 'main' }, t('show')));
  [level, since].forEach(box => box.addEventListener('change', act(search)));

  const { folder, lines } = await api('GET', 'log?' + new URLSearchParams(logQuery));
  if (section !== 'log') return;
  const rows = lines.toReversed().map(line => {
    const [, time, kind, tag, rest] = /^(\S+ \S+) (\S+)\s+\[(\w+)\] (.*)$/.exec(line) ?? [null, '', '', '', line];
    const request = /^[0-9a-f]{32}\b/.exec(rest)?.[0];
    const only = () => { logQuery = { text: request, level: '', since: '' }; return renderLog(); };
    return h('tr', {}, cell(time, 'mono soft whole'), cell(kind, `mono whole ${{ ERROR: 'bad', WARN: 'warn' }[kind] ?? 'soft'}`), cell(tag, 'soft'),
      cell(request ? [h('button', { type: 'button', class: 'link mono', title: request, onclick: act(only) }, request.slice(0, 8)), rest.slice(32)] : rest, 'mono long'));
  });
  fill($('main'), head('log', h('span', { class: 'mono soft' }, folder)), form, !folder ? empty('noLogFolder') : rows.length ? table([], rows, { class: 'log' }) : empty('noLines'));
}

// ---- history

async function renderHistory() {
  const [{ changes }, { releases }] = await Promise.all([api('GET', 'history'), api('GET', 'releases')]);
  if (section !== 'history') return;
  const canUndo = changes.some(change => change.result === 'done' && change.configuration);
  const back = (question, body) => ask(question, 'applyNow', () => startJob('rollback', body));
  const use = name => ask(`${name} — ${t('useRelease')}`, 'applyNow', () => startJob('release', { name }));
  fill($('main'), releases.length ? [head('releases'), table([['name'], ['state'], ['']], releases.map(release => h('tr', {}, cell(release.name, 'mono'),
    cell(release.current ? t('running') : release.complete ? '' : t('noManifest'), release.current ? 'good' : 'bad'),
    cell(!release.current && release.complete && button('useRelease', async () => use(release.name))))))] : null,
    head('history', canUndo && button('undoLast', async () => back(t('undoLast'), {}))),
    changes.length ? table([['time'], ['user'], ['action'], ['changed'], ['result'], ['']], changes.map(change => h('tr', {}, cell(when(change.time), 'whole'), cell(change.user), cell(change.action),
      cell((change.changed ?? []).join(', '), 'mono long'), cell(t(change.result), change.result === 'done' ? 'good' : 'bad'),
      cell(change.kept && button('backBefore', async () => back(`${when(change.time)} — ${t('backBefore')}`, { time: change.before })))))) : empty('noHistory'));
}

// ---- loading

const loadDraft = async () => { draft = await api('GET', 'draft'); renderDraft(); };
const loadServices = async () => { served = await api('GET', 'services'); };
const loadPools = async () => { pools = (await api('GET', 'databases')).databases ?? []; };

async function loadState() {
  try {
    state = await api('GET', 'state');
    isLost = false;
  } catch (error) {
    if (error.status === 401 || !state) throw error;
    isLost = true;
    renderTop();
    return;
  }
  const minute = state.server.worker?.counts.lastMinute;
  samples = [...samples, [minute?.requests ?? 0, minute?.failures ?? 0]].slice(-150);
  renderTop();
  await watchJob();
}

function render() {
  if (!state || !draft) return;
  const views = { overview: renderOverview, services: renderServices, databases: renderDatabases, access: renderAccess, log: renderLog, history: renderHistory };
  renderSections();
  return views[section]();
}

async function openSection(key) {
  const isOther = key !== section;
  section = key;
  renderSections();
  try {
    if (['overview', 'services', 'databases'].includes(key)) await Promise.all([loadServices(), loadPools(), loadDraft()]);
    if (section !== key) return;
    await render();
    if (isOther) { $('main').scrollTop = 0; $('main').focus(); }
  } catch (error) { if (error.status !== 401) notify(error.message, true); }
}

// numbers go on by themselves; what a person is writing in stays as it is
async function refresh() {
  if (!token || document.hidden) return;
  await loadState();
  if (isLost || !state.server.worker?.ready || state.job.running || document.querySelector('dialog') || $('main').contains(document.activeElement) && document.activeElement !== $('main')) return;
  if (section === 'overview') { await loadPools(); if (section === 'overview') renderOverview(); }
  else if (section === 'services' && serviceTab === 'routes') { await loadServices(); if (section === 'services' && serviceTab === 'routes') renderServices(); }
}

async function begin() {
  document.documentElement.lang = language;
  const key = location.hash.slice(1);
  if (key) {
    // it is good once: neither the address bar nor the history keeps it
    history.replaceState(null, '', '/');
    try { token = (await api('POST', 'enter', { key })).token; sessionStorage.setItem('token', token); } catch { token = ''; }
  }
  if (!token) { showDoor(); return; }
  try {
    await loadState();
    await loadDraft();
    renderFrame();
    await openSection(section);
  } catch (error) { if (error.status !== 401) notify(error.message, true); }
  const loop = async () => { try { await refresh(); } catch { /* told already */ } setTimeout(loop, 2000); };
  setTimeout(loop, 2000);
}

window.addEventListener('hashchange', () => { if (location.hash.length > 1) location.reload(); });
begin();
