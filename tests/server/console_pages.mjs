// The pages of the console in a browser: an empty installation gets a database and a service with clicks alone.
// Run: node tests/server/console_pages.mjs   (after run_console.py, which builds what is served)
// With --releases (after run_release.py) the same in an installation with releases, and one of them chosen.
// Edge without a window and with a profile of its own; pictures in out/tests/server/pages. Last line: PAGES OK.
import { spawn, execFileSync } from 'node:child_process';
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';

const ROOT = path.resolve(import.meta.dirname, '..', '..');
const OUT = path.join(ROOT, 'out', 'tests', 'server');
const HAS_RELEASES = process.argv.includes('--releases');
const WORK = path.join(OUT, HAS_RELEASES ? 'pages-releases' : 'pages');
const EDGE = 'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe';
const failures = [];
const wait = time => new Promise(resolve => setTimeout(resolve, time));
const check = (isGood, what, detail = '') => { console.log(`${isGood ? 'ok  ' : 'FAIL'} ${what}${isGood ? '' : ' ' + detail}`); if (!isGood) failures.push(what); };

fs.rmSync(WORK, { recursive: true, force: true });
for (const folder of ['config', 'services', 'incoming']) fs.mkdirSync(path.join(WORK, folder), { recursive: true });
const config = path.join(WORK, 'config', 'server.json');
fs.writeFileSync(path.join(WORK, 'config', 'console.json'), '{"port": 0, "title": "ERP"}');
fs.copyFileSync(path.join(OUT, 'notes', 'notes.fpl'), path.join(WORK, 'incoming', 'notes.fpl'));
if (HAS_RELEASES) {
  for (const name of ['1.0', '1.1']) fs.cpSync(path.join(OUT, 'release', 'console-installation', 'releases', name), path.join(WORK, 'releases', name), { recursive: true });
  fs.writeFileSync(path.join(WORK, 'current.txt'), '1.0');
}
const program = HAS_RELEASES ? path.join(WORK, 'releases', '1.0', 'lumiserver.exe') : path.join(ROOT, 'bin', 'lumiserver.exe');
const place = HAS_RELEASES ? ['--installation', WORK] : ['--services', path.join(WORK, 'services')];
const environment = { ...process.env, PATH: path.join(ROOT, 'bin') + ';' + process.env.PATH };
const log = fs.openSync(path.join(WORK, 'output.txt'), 'w');
const supervisor = spawn(program, ['supervise', config, ...place], { stdio: ['ignore', log, log], env: environment });
const control = (...words) => execFileSync(path.join(ROOT, 'bin', 'lumiserverctl.exe'), [...words, '--config', config, '--json'], { env: environment, encoding: 'utf8' });
const freePort = () => new Promise(resolve => { const server = net.createServer().listen(0, '127.0.0.1', () => { const { port } = server.address(); server.close(() => resolve(port)); }); });

const profile = path.join(WORK, 'profile');
const browser = spawn(EDGE, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--no-first-run', '--disable-renderer-backgrounding',
  '--disable-backgrounding-occluded-windows', '--disable-background-timer-throttling', '--disable-features=CalculateNativeWinOcclusion', '--lang=ko', 'about:blank'], { stdio: 'ignore' });

async function connect() {
  const file = path.join(profile, 'DevToolsActivePort');
  for (let turn = 0; !fs.existsSync(file) && turn < 100; turn++) await wait(100);
  await wait(200);
  const port = fs.readFileSync(file, 'utf8').split('\n')[0];
  const page = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(entry => entry.type === 'page');
  const socket = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise(resolve => socket.addEventListener('open', resolve));
  const waiting = new Map();
  let number = 0;
  const faults = [];
  socket.addEventListener('message', ({ data }) => {
    const message = JSON.parse(data);
    if (message.id) waiting.get(message.id)(message);
    else if (message.method === 'Runtime.exceptionThrown') faults.push(message.params.exceptionDetails.exception?.description);
    else if (message.method === 'Log.entryAdded' && message.params.entry.level === 'error') faults.push(message.params.entry.text + ' ' + message.params.entry.url);
  });
  const send = (method, params = {}) => new Promise((resolve, reject) => {
    // a browser that stands still is told apart from a page that is wrong
    const timer = setTimeout(() => reject(new Error(`the browser does not answer: ${method}`)), 20000);
    waiting.set(++number, message => { clearTimeout(timer); return message.error ? reject(new Error(message.error.message)) : resolve(message.result); });
    socket.send(JSON.stringify({ id: number, method, params }));
  });
  for (const domain of ['Page', 'Runtime', 'Log']) await send(domain + '.enable');
  return { send, faults };
}

try {
  let address = '';
  for (let turn = 0; !address && turn < 50; turn++) { try { address = JSON.parse(control('console')).address; } catch { await wait(200); } }
  const { send, faults } = await connect();
  const run = async expression => {
    const { result, exceptionDetails } = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
    if (exceptionDetails) throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text);
    return result.value;
  };
  const until = async (expression, what, time = 15000) => {
    const end = Date.now() + time;
    while (Date.now() < end) { if (await run(`Boolean(${expression})`).catch(() => false)) return check(true, what); await wait(100); }
    check(false, what, await run('`hidden ${document.hidden}, lost ${isLost}, ${JSON.stringify(state)}\\n${document.body.innerText}`').catch(String));
  };
  const text = value => JSON.stringify(value);
  // a real click at the middle of the button, in the dialog when there is one
  const click = async label => {
    const find = () => run(`(() => { const where = [...document.querySelectorAll('dialog')].at(-1) ?? document;
      const found = [...where.querySelectorAll('button')].find(one => one.textContent === ${text(label)} && !one.disabled && one.offsetParent);
      if (!found) return null;
      // drawn anew between the two halves of a click it would miss it: one that has stood there for a moment
      if (window.lastFound !== found) { window.lastFound = found; return null; }
      found.scrollIntoView({ block: 'nearest' }); const box = found.getBoundingClientRect(); return [box.x + box.width / 2, box.y + box.height / 2]; })()`);
    let place = null;
    for (let turn = 0; !(place = await find()) && turn < 50; turn++) await wait(100);
    if (!place) return check(false, `click: ${label}`, 'there is none');
    for (const type of ['mousePressed', 'mouseReleased']) await send('Input.dispatchMouseEvent', { type, x: place[0], y: place[1], button: 'left', clickCount: 1 });
    await wait(150);
  };
  const type = async (label, value) => {
    const isThere = await run(`(() => { const label = [...document.querySelectorAll('.field > label')].filter(one => one.offsetParent && one.textContent === ${text(label)}).at(-1);
      const box = label && document.getElementById(label.htmlFor); if (!box) return false; box.focus(); box.select?.(); return true; })()`);
    if (!isThere) return check(false, `type: ${label}`, 'there is none');
    await send('Input.insertText', { text: value });
  };
  const size = (width, height) => send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false });
  const picture = async name => { await wait(200); fs.writeFileSync(path.join(WORK, name + '.png'), Buffer.from((await send('Page.captureScreenshot')).data, 'base64')); };
  const dark = isDark => send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: isDark ? 'dark' : 'light' }] });

  // the console rests while nobody sees it, and Edge may take this page for one that is covered
  await send('Emulation.setFocusEmulationEnabled', { enabled: true });
  await size(1200, 800);
  await dark(false);
  await send('Page.navigate', { url: address.split('#')[0] });
  await until(`document.querySelector('.door')`, 'without a key: the command only');
  await picture('door');
  faults.length = 0;
  await send('Page.navigate', { url: address });
  await until(`document.querySelector('header h1').textContent === 'ERP' && document.querySelector('nav button')`, 'the address lets in');
  check(await run('location.hash') === '', 'the key leaves the address bar');

  const port = await freePort();
  await click('데이터베이스'); await click('추가…');
  await run(`(() => { const kind = document.querySelector('dialog select'); kind.value = 'sqlite'; kind.dispatchEvent(new Event('change')); })()`);
  await type('파일', path.join(WORK, 'erp.db'));
  await picture('database');
  await click('저장');
  await until(`document.querySelector('main table') && !document.querySelector('dialog')`, 'a database');
  await click('연결 확인');
  await until(`document.querySelector('main .state.good')`, 'it answers');
  await click('접속·인증');
  await type('포트', String(port)); await type('로그 폴더', '../log');
  await picture('access');
  await click('저장');
  await click('서비스'); await click('등록·바꾸기…');
  await picture('register');
  await click('등록');
  await until(`document.querySelector('main .form')`, 'a service, with the form of its settings');
  await type('Title', '메모');
  await click('저장');
  await picture('services');
  await click('검사');
  await until(`document.querySelector('dialog .state')?.textContent === '이상 없음'`, 'the check');
  await click('닫기'); await click('적용…');
  await picture('apply');
  await click('적용하고 다시 시작');
  await until(`document.querySelector('header .state').textContent === '실행 중' && document.getElementById('draft').hidden && !document.querySelector('dialog')`, 'applied and running', 30000);
  await click('경로');
  await until(`document.querySelectorAll('main table').length === 2`, 'the routes');
  const route = await run(`[...document.querySelectorAll('main table')].at(-1).querySelectorAll('td')[1].textContent`);
  const answers = [];
  for (let turn = 0; turn < 12; turn++) answers.push((await fetch(`http://127.0.0.1:${port}${route}`)).status);
  check(answers.every(status => status === 200), `it serves ${route}`, String(answers));
  await until(`[...document.querySelectorAll('main .number')].some(one => one.textContent === '12')`, 'the counts go on by themselves');
  await picture('routes');
  for (const [label, name] of [['개요', 'overview'], ['로그', 'log'], ['변경 기록', 'history']]) {
    await click(label); await until(`[...document.querySelectorAll('main h2')].some(one => one.textContent === ${text(label)})`, name); await picture(name);
  }
  if (HAS_RELEASES) {
    const rows = `[...document.querySelector('main table').querySelectorAll('tbody tr')].map(row => row.innerText.replace(/\\s+/g, ' ').trim()).join('|')`;
    check(await run(rows) === '1.0 이 판으로|1.0+1 실행 중|1.1 이 판으로', 'the releases', await run(rows));
    await click('이 판으로'); await click('적용하고 다시 시작');
    await until(`document.querySelector('dialog')?.innerText.includes('notes.fpl')`, 'one without the package of a service is refused');
    await picture('refused'); await click('닫기');
    check(await run(rows).then(text => text.includes('1.0+1 실행 중')), 'the one that runs stays');
  }
  await click('개요'); await dark(true); await wait(4500); await picture('overview-dark');
  await click('English');
  await until(`document.querySelector('main h2').textContent === 'Overview' && document.documentElement.lang === 'en'`, 'in English');
  await click('Services'); await size(420, 800); await picture('narrow');
  check(await run('document.documentElement.scrollWidth <= innerWidth'), 'narrow: nothing hangs over');
  await size(1200, 800); await dark(false);
  await click('Stop');
  await until(`document.querySelector('header .state').textContent === 'Stopped' && !document.querySelector('dialog')`, 'stopped', 20000);
  await click('Leave');
  await until(`document.querySelector('.door')`, 'out');
  check(faults.length === 0, 'no error in the browser', faults.join('\n'));
  await send('Browser.close').catch(() => {});
} catch (error) {
  check(false, 'broke off', error.stack);
} finally {
  browser.kill();
  if (supervisor.exitCode === null) {
    // it has no console of its own to send Ctrl+Break to; its worker has stopped or ends with it
    supervisor.kill();
  }
}
console.log(failures.length ? 'PAGES FAILED: ' + failures.join(', ') : 'PAGES OK');
process.exit(failures.length ? 1 : 0);
