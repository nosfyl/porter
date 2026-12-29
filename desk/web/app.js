'use strict';
const $ = id => document.getElementById(id), API = '/apps/porter/api/';
let S = null, busy = false;
const h = (tag, props, ...kids) => {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props || {})) k.startsWith('on') ? e[k] = v : k in e ? e[k] = v : e.setAttribute(k, v);
  e.append(...kids.flat().filter(k => k != null && k !== false)); return e;
};
const span = s => s < 60 ? Math.max(0, Math.round(s)) + 's' : s < 3600 ? Math.round(s / 60) + 'm' : s < 86400 ? Math.round(s / 3600) + 'h' : Math.round(s / 86400) + 'd';
const REACH = { off: 'Off', dm: 'DMs', all: 'Everywhere' };
const reach = (label, now, go) => h('select', { ariaLabel: label, onchange: e => go(e.target.value) }, Object.entries(REACH).map(([v, name]) => h('option', { value: v, defaultSelected: v === now }, name)));
const room = c => c.split('/').slice(1).join('/'), from = x => [x.ship, x.in ? h('small', { title: x.in }, ' ' + x.in.split('/')[2]) : null];
const ago = ms => span((Date.now() - ms) / 1000) + ' ago';
async function call(method, path, body) {
  const r = await fetch(API + path, { method, headers: { 'x-porter': '1', 'content-type': 'application/json' }, body: body && JSON.stringify(body) });
  if (r.redirected || r.status === 403) { location.reload(); throw new Error('Logged out'); }
  if (!r.ok) throw new Error('The ship answered ' + r.status);
  return r.status === 204 ? null : r.json();
}
const act = (...a) => call(...a).then(load).catch(say);
function say(e) { $('state').textContent = e.message; $('state').className = 'bad'; }
function ask(text, yes, go) {
  $('dlg').replaceChildren(h('p', {}, text), h('div', { className: 'row' }, h('button', { onclick: () => $('dlg').close() }, 'Cancel'), h('button', { onclick: () => { $('dlg').close(); go(); } }, yes)));
  if (!$('dlg').open) $('dlg').showModal();
}
async function load() {
  if (busy) return; busy = true;
  try { const r = await fetch(API + 'state'); if (r.redirected) return location.reload(); if (!r.ok) throw new Error('The ship answered ' + r.status); S = await r.json(); draw(); }
  catch (e) { say(e instanceof TypeError ? new Error('Can\'t reach the ship') : e); } finally { busy = false; }
}
function put(id, kids) { // leave it alone when nothing changed, so focus and scrolling survive
  const was = $(id), now = h('div', {}, kids), key = now.innerHTML;
  if (was.dataset.was === key) return; was.dataset.was = key; was.replaceChildren(...now.childNodes);
}
function draw() {
  const st = $('state');
  st.className = !S.tlon || !S.open ? 'bad' : S.online ? 'on' : '';
  st.textContent = !S.tlon ? 'Tlon isn\'t running' : !S.open ? 'Switched off, answering nobody' : S.online ? S.model || 'Online' : S.seen ? 'Model offline, last seen ' + ago(S.seen) : 'No model yet';
  st.title = st.textContent;
  $('open').setAttribute('aria-checked', S.open);
  $('open').title = S.open ? 'Switch off' : 'Switch on';
  put('ships', S.allow.map(a => h('div', { className: 'ln' }, h('span', {}, a.ship),
    a.said ? h('button', { onclick: () => ask(`Forget the chat with ${a.ship}? The messages stay in Tlon.`, 'Forget', () => act('POST', 'forget', { in: a.ship })) }, 'Forget chat') : null,
    h('button', { onclick: () => ask(`Stop answering ${a.ship}?`, 'Remove', () => act('DELETE', 'allow/' + a.ship)) }, 'Remove'))));
  put('rooms', [h('div', { className: 'ln' }, h('span', { title: 'Only ships on the list, and only when they mention it' }, 'Mentions in channels'), h('button', { onclick: () => act('POST', 'rooms/' + (S.rooms ? 'off' : 'on')) }, S.rooms ? 'On' : 'Off')),
    ...S.channels.map(c => h('div', { className: 'ln' }, h('span', { title: c.in }, room(c.in)), h('button', { onclick: () => ask(`Forget the chat in ${room(c.in)}? The messages stay in Tlon.`, 'Forget', () => act('POST', 'forget', { in: c.in })) }, 'Forget chat')))]);
  put('knocks', S.knocks.map(k => h('div', { className: 'ln' }, h('span', {}, k.ship), h('span', { title: 'Messages that got no answer' }, `${k.n} ignored`), h('button', { onclick: () => act('POST', 'allow/' + k.ship) }, 'Allow'))));
  put('tools', S.tools.map(x => h('div', { className: 'ln' }, h('span', { title: x.about }, x.name), reach(x.name, x.reach, v => act('POST', 'tool/' + v, { name: x.name })))));
  put('skills', [...S.skills.map(k => h('div', { className: 'ln' }, h('button', { className: 'name', title: k.when, onclick: () => skill(k) }, k.name), reach(k.name, k.reach, v => act('POST', 'skill/' + k.name, { ...k, reach: v })))),
    h('div', { className: 'ln' }, h('button', { className: 'name', onclick: () => skill() }, 'New skill'))]);
  put('work', [
    ...S.jobs.map(j => h('div', { className: 'ln' + (j.taken ? ' now' : '') }, h('span', {}, from(j)), h('span', {}, j.taken ? (j.used[0] || 'answering') + ' ' + span((Date.now() - j.taken) / 1000) : 'waiting'), h('button', { onclick: () => act('DELETE', 'job/' + j.id) }, 'Cancel'))),
    ...S.log.map(l => h('div', { className: 'ln' }, h('span', {}, from(l)), l.bad ? h('span', { className: 'bad', title: l.bad }, l.bad) : h('span', { title: [l.tokens + ' tokens', ...l.used].join(', ') }, (l.used.length ? l.used.join(', ') + ' ' : '') + span(l.took)), h('span', {}, ago(l.came))))]);
  if (!$('conf').dataset.dirty) for (const k of ['prompt', 'max', 'keep']) $(k).value = S.conf[k];
  put('keys', [h('button', { onclick: newKey }, S.key ? 'Replace key' : 'Create key'), S.key ? h('button', { onclick: () => ask('Delete the key? The model\'s computer can\'t connect until you make a new one.', 'Delete', () => act('DELETE', 'key')) }, 'Delete key') : null]);
}
function skill(k) {
  const d = $('dlg'), field = (tag, label, props) => h(tag, { ariaLabel: label, placeholder: label, required: true, ...props });
  const name = field('input', 'Name', { value: k ? k.name : '', maxLength: 40, pattern: '[a-z0-9\\-]+', title: 'Small letters, numbers and dashes', autocapitalize: 'off', autocomplete: 'off', spellcheck: false });
  const when = field('input', 'When to use it', { value: k ? k.when : '', maxLength: 300, autocomplete: 'off' });
  const text = field('textarea', 'Instructions', { value: k ? k.text : '', rows: 10 });
  const err = h('p', { className: 'bad', role: 'alert', hidden: true });
  const save = async e => {
    e.preventDefault(); const to = name.value, size = s => new TextEncoder().encode(s).length;
    const no = to === 'new' ? '/new already starts a chat over' : (!k || k.name !== to) && S.skills.some(x => x.name === to) ? 'There is already a skill with that name' : size(text.value) > 8000 ? 'Instructions are too long' : size(when.value) > 300 ? 'When to use it is too long' : '';
    err.textContent = no; err.hidden = !no; if (no) return;
    const now = k && S.skills.find(x => x.name === k.name);
    try {
      await call('POST', 'skill/' + to, { when: when.value.trim(), text: text.value.trim(), reach: now ? now.reach : 'dm' });
      if (k && k.name !== to) await call('DELETE', 'skill/' + k.name);
      d.close(); load();
    } catch (x) { err.textContent = x instanceof TypeError ? 'Can\'t reach the ship' : x.message; err.hidden = false; }
  };
  d.replaceChildren(h('form', { onsubmit: save }, name, when, text, err, h('div', { className: 'row' },
    k ? h('button', { type: 'button', onclick: () => ask(`Delete ${k.name}?`, 'Delete', () => act('DELETE', 'skill/' + k.name)) }, 'Delete') : null, h('span', { className: 'grow' }),
    h('button', { type: 'button', onclick: () => d.close() }, 'Cancel'), h('button', {}, 'Save'))));
  d.showModal();
}
function newKey() {
  const go = async () => {
    try {
      const k = await call('POST', 'key'); load();
      const copy = h('button', { onclick: () => navigator.clipboard.writeText(k).then(() => copy.textContent = 'Copied', () => copy.textContent = 'Select it above') }, 'Copy');
      $('dlg').replaceChildren(h('p', {}, 'For the model\'s computer. It\'s only shown now.'), h('code', {}, k), h('div', { className: 'row' }, copy, h('button', { onclick: () => $('dlg').close() }, 'Done')));
      $('dlg').showModal();
    } catch (e) { say(e); }
  };
  S.key ? ask('Replace the key? The old one stops working.', 'Replace', go) : go();
}
$('open').onclick = () => S && act('POST', 'open/' + (S.open ? 'off' : 'on'));
$('add').onsubmit = e => {
  e.preventDefault(); const w = $('who'), v = '~' + w.value.trim().toLowerCase().replace(/^~/, '');
  if (!/^~[a-z]{3}([a-z]{3}(--?[a-z]{6})*)?$/.test(v)) { w.setCustomValidity('That isn\'t a ship name'); w.reportValidity(); return; }
  call('POST', 'allow/' + v).then(() => { w.value = ''; load(); }).catch(() => { w.setCustomValidity('That isn\'t a ship name'); w.reportValidity(); });
};
$('who').oninput = () => $('who').setCustomValidity('');
$('conf').oninput = () => { $('conf').dataset.dirty = 1; $('save').disabled = false; };
$('conf').onsubmit = e => {
  e.preventDefault();
  call('POST', 'conf', { prompt: $('prompt').value, max: +$('max').value, keep: +$('keep').value }).then(() => { delete $('conf').dataset.dirty; $('save').disabled = true; load(); }).catch(say);
};
document.onvisibilitychange = () => document.hidden || load();
setInterval(() => document.hidden || load(), 5000); load();
