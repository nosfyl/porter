#!/usr/bin/env node
// Gives Porter's ship a body in a Glurff: a hidden Chrome, logged in as the ship, that walks about.
// Settings, in ~/.config/porter-body (keep the folder readable by you alone):
//   conf.json  {"ship": "https://moon.example.com", "glurff": "~host"}
//   code       the ship's +code
import { spawn } from 'child_process';
import fs from 'fs';
import os from 'os';
const DIR = process.env.HOME + '/.config/porter-body/', conf = JSON.parse(fs.readFileSync(DIR + 'conf.json', 'utf8')), ship = conf.ship.replace(/\/$/, '');
if (fs.statSync(DIR + 'code').mode & 0o77) { console.log(DIR + 'code can be read by other people here. Run: chmod 600 ' + DIR + 'code'); process.exit(1); }
const code = fs.readFileSync(DIR + 'code', 'utf8').trim(), brain = fs.readFileSync(import.meta.dirname + '/brain.js', 'utf8');
const wait = ms => new Promise(r => setTimeout(r, ms)), log = (...a) => console.log(...a);
const page = ship + '/apps/glurff/?w=' + conf.glurff.replace('~', '');
const temp = fs.mkdtempSync((process.env.XDG_RUNTIME_DIR || os.tmpdir()) + '/porter-body-');

// Chrome is driven over a pipe, not a port, so nothing else on this computer can use the login
const chrome = spawn('dbus-run-session', ['--', 'sh', '-c', `DBUS_SYSTEM_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS exec ${conf.chrome || 'google-chrome-stable'} --headless=new --remote-debugging-pipe --user-data-dir="$0" --no-first-run --mute-audio --window-size=480,360 about:blank`, temp],
  { stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe'], detached: true });
let over = false;
const quit = c => { if (over) return; over = true; try { process.kill(-chrome.pid); } catch {} setTimeout(() => { fs.rmSync(temp, { recursive: true, force: true }); process.exit(c); }, 1000); };
chrome.on('exit', () => { if (!over) { log('chrome stopped'); quit(1); } });
for (const s of ['SIGTERM', 'SIGINT']) process.on(s, () => quit(0));

let id = 0, rest = '', session; const waiting = new Map();
chrome.stdio[4].setEncoding('utf8').on('data', d => {
  const parts = (rest + d).split('\0'); rest = parts.pop();
  for (const p of parts) { const m = JSON.parse(p); if (m.id) { waiting.get(m.id)?.(m); waiting.delete(m.id); } }
});
const send = (method, params = {}) => new Promise((ok, no) => {
  const n = ++id, t = setTimeout(() => no(new Error(method + ' got no answer')), 30000);
  waiting.set(n, m => { clearTimeout(t); m.error ? no(new Error(m.error.message)) : ok(m.result); });
  chrome.stdio[3].write(JSON.stringify({ id: n, method, params, ...(session && { sessionId: session }) }) + '\0');
});
const run = async js => (await send('Runtime.evaluate', { expression: js, awaitPromise: true, returnByValue: true })).result?.value;

process.on('SIGUSR1', () => run('__brain()').then(b => log(JSON.stringify(b)), e => log(e.message)));  // kill -USR1 asks where he is

let cookie = '';
async function login() {
  const r = await fetch(ship + '/~/login', { method: 'POST', body: new URLSearchParams({ password: code }), redirect: 'manual', signal: AbortSignal.timeout(30000) });
  cookie = (r.headers.get('set-cookie') || '').split(';')[0];
  const [name, ...value] = cookie.split('=');
  if (!name) throw new Error('the ship refused the code (' + r.status + ')');
  await send('Network.setCookie', { name, value: value.join('='), url: ship, httpOnly: true, secure: ship.startsWith('https') });
}
const tell = async (path, body, ms = 20000) => {
  const r = await fetch(ship + '/apps/porter/api/' + path, { method: 'POST', redirect: 'manual', signal: AbortSignal.timeout(ms), headers: { cookie, 'x-porter': '1', 'content-type': 'application/json' }, body: JSON.stringify(body) });
  if (r.status === 204) return null;
  if (!r.ok) throw new Error('Porter answered ' + r.status);
  return r.json();
};
let inside = false, orders = null, rev = 0, last = '', told = 0; const said = [];
const news = async () => inside ? await run('window.__news?.()') || {} : {};

async function enter() {
  await send('Page.navigate', { url: page });
  for (let i = 0; i < 90; i++) {
    await wait(1000);
    if (await run('!!(window.__game?.world && window.__game.selfSprite && window.__game.onMove) && performance.now() > 12000')) {
      await run(brain);
      if (conf.rove) await run(`window.__rove = ${JSON.stringify(conf.rove)}`);
      const n = await run(`(async () => { for (const e of performance.getEntriesByType('resource').filter(e => e.name.includes('/asset/'))) { try { const d = await (await fetch(e.name)).json(); if (d.maps) return __map(d, ${JSON.stringify(conf.glurff)}); } catch {} } return -1; })()`);
      inside = true; last = '';
      return log('in', conf.glurff + "'s Glurff,", n, 'rooms', JSON.stringify(await run('__brain()')));
    }
  }
  throw new Error('it did not load: ' + await run('document.body.innerText.slice(0, 200)'));
}
const leave = async () => { inside = false; await send('Page.navigate', { url: 'about:blank' }); log('home'); };

const obey = async () => said.push(...await run(`__orders(${JSON.stringify(orders)})`) || []);
// one open request to Porter, answered when there's something new to do. a second one ends the first
async function here() {
  const done = [...said], o = await tell('body/here', { rev, said: done, rooms: [], ...await news() }, 70000);
  said.splice(0, said.length, ...said.filter(n => !done.includes(n)));
  if (o) { rev = o.rev; orders = o.orders; if (inside) await obey(); }
}
async function follow() {
  for (;;) {
    try {
      await here();
    } catch (e) { log(e.message); if (/answered (307|403|401)/.test(e.message)) await login().catch(() => {}); await wait(15000); }
  }
}

try {
  const { targetInfos } = await send('Target.getTargets'), { sessionId } = await send('Target.attachToTarget', { targetId: targetInfos.find(t => t.type === 'page').targetId, flatten: true });
  session = sessionId; await send('Page.enable');
  await send('Page.addScriptToEvaluateOnNewDocument', { source: 'window.__gap=60;window.requestAnimationFrame=f=>setTimeout(()=>f(performance.now()),window.__gap);window.cancelAnimationFrame=clearTimeout;' });
  await login(); follow();
  let slow = 10;
  for (;;) {
    try {
      while (!orders?.on) await wait(500);
      await enter(); slow = 10;
      await obey();
      for (let gone = 0; ;) {
        await wait(1000);
        if (orders.on) gone = 0; else if (!orders.asked || (gone ||= Date.now()) < Date.now() - 45000) { await wait(1500); await leave(); break; }  // answers first
        const s = await run('({ok: !!window.__news, heard: window.__heard?.() || [], left: document.querySelector("body > .takeover")?.innerText, now: window.__news && (n => [[n.room || "open area", ...n.with].join(" "), n.near.join(" ")])(__news())})');
        for (const h of s.heard) if (h.room) await tell('body/heard', h);
        if (s.left) { inside = false; log('out:', s.left.split('\n')[0]); await wait(/another device|another tab/.test(s.left) ? 600000 : 30000); await login(); break; }  // someone else is being him: let them
        if (!s.ok) { inside = false; log('the page reloaded'); break; }
        const now = s.now.join('|');
        if (now !== last && (Date.now() - told > 8000 || s.now[0] !== last.split('|')[0])) { if (s.now[0] !== last.split('|')[0]) log('at', s.now[0]); last = now; told = Date.now(); rev = 0; await here(); }
      }
    } catch (e) { inside = false; log(e.message); await wait(slow * 1000); slow = Math.min(slow * 2, 300); if (/no answer/.test(e.message)) quit(1); else await login().catch(() => {}); }
  }
} catch (e) { log(e.message); quit(1); }
