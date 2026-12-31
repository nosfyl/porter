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
const reach = (label, now, go) => pick(label, now, Object.entries(REACH), go);
const DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'], two = n => String(n).padStart(2, '0');
const clock = at => two(Math.floor(at / 60)) + ':' + two(at % 60);
const often = d => d.length === 7 ? 'Daily' : d.join() === '1,2,3,4,5' ? 'Weekdays' : d.map(x => DAYS[x]).join(' ');
const due = p => p.days ? often([...p.days].sort()) + ' ' + clock(p.at) : new Date(p.next).toLocaleString([], { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });
const place = c => !c ? 'All DMs' : c[0] === '~' ? c : room(c), noted = c => /^(note|room)\//.test(c);
const pick = (label, now, all, go) => h('select', { ariaLabel: label, onchange: go && (e => go(e.target.value)) }, all.map(([v, name]) => h('option', { value: v, defaultSelected: v === now }, name)));
const room = c => noted(c) ? S.names[c] || (c[0] === 'r' ? 'Glurff room' : 'Noltbook note') : c.split('/').slice(1).join('/');
const from = x => [x.ship, x.in.startsWith('game/') ? h('small', {}, ' Gambit') : x.in ? h('small', { title: x.in }, ' ' + (x.in.startsWith('nolt/') ? 'Noltbook' : noted(x.in) ? room(x.in) : x.in.split('/')[2])) : null];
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
  st.className = !(S.tlon || S.noltbook) || !S.open ? 'bad' : S.online ? 'on' : '';
  st.textContent = !(S.tlon || S.noltbook) ? 'Neither Tlon nor Noltbook is running' : !S.open ? 'Switched off, answering nobody' : S.online ? S.model || 'Online' : S.seen ? 'Model offline, last seen ' + ago(S.seen) : 'No model yet';
  st.title = st.textContent;
  $('open').setAttribute('aria-checked', S.open);
  $('open').title = S.open ? 'Switch off' : 'Switch on';
  put('ships', S.allow.map(a => h('div', { className: 'ln' }, h('span', {}, a.ship),
    a.said ? h('button', { onclick: () => ask(`Forget the chat with ${a.ship}? The messages themselves stay.`, 'Forget', () => act('POST', 'forget', { in: a.ship })) }, 'Forget chat') : null,
    h('button', { onclick: () => ask(`Stop answering ${a.ship}?`, 'Remove', () => act('DELETE', 'allow/' + a.ship)) }, 'Remove'))));
  put('rooms', [h('div', { className: 'ln' }, h('span', { title: 'Only ships on the list, and only when they mention it' }, 'Mentions in channels and notes'), h('button', { onclick: () => act('POST', 'rooms/' + (S.rooms ? 'off' : 'on')) }, S.rooms ? 'On' : 'Off')),
    ...S.channels.map(c => h('div', { className: 'ln' }, h('span', { title: c.in }, room(c.in)), h('button', { onclick: () => ask(`Forget the chat in ${room(c.in)}? The messages themselves stay.`, 'Forget', () => act('POST', 'forget', { in: c.in })) }, 'Forget chat')))]);
  const b = S.body, move = o => act('POST', 'body', { on: b.on, where: b.where, how: b.how, roam: b.roam, who: b.who || '', ...o });
  put('body', b ? [
    h('div', { className: 'ln' }, h('span', { className: b.on && !b.here ? 'bad' : '', title: b.with.join(' ') || 'Alone' }, !b.on ? 'Body at home' : !b.here ? 'Body isn\'t running' : b.out ? 'Body is out' : 'Body in ' + ((b.spots.find(r => r.id === b.room) || {}).name || 'the open area'), b.on && b.here && b.with.length ? h('small', {}, ` with ${b.with.length}`) : null), h('button', { onclick: () => move({ on: !b.on }) }, b.on ? 'Send home' : 'Bring in')),
    b.on ? h('div', { className: 'ln' },
      pick('Where', b.where, [['', 'Open area'], ['*', 'Room to room'], ...b.spots.map(r => [r.id, r.name]), ...(b.where && b.where !== '*' && !b.spots.some(r => r.id === b.where) ? [[b.where, b.where]] : [])], where => move({ where })),
      pick('What it does', b.how === 'follow' && b.who ? b.who : b.how, [['wander', 'Wander'], ['stay', 'Stand still'], ['follow', 'Follow nearest'], ...[...new Set([...S.allow.map(a => a.ship), ...(b.who ? [b.who] : [])])].map(s => [s, 'Follow ' + s])], v => move(v[0] === '~' ? { how: 'follow', who: v } : { how: v, who: '' })),
      pick('How far', String(b.roam), [['2', 'Close'], ['5', 'Around'], ['12', 'Far']], roam => move({ roam: +roam }))) : null].filter(Boolean) : []);
  put('knocks', S.knocks.map(k => h('div', { className: 'ln' }, h('span', {}, k.ship), h('span', { title: 'Messages that got no answer' }, `${k.n} ignored`), h('button', { onclick: () => act('POST', 'allow/' + k.ship) }, 'Allow'))));
  put('tools', [...(S.games ? [h('div', { className: 'ln' }, h('span', { title: 'Chess, checkers, Connect Four and Reversi in Gambit, with the ships on the list' }, 'Games', S.games.level !== 'off' && !S.games.able ? h('small', { className: 'bad' }, ' waiting for the model’s computer') : S.games.now ? h('small', {}, ` ${S.games.now} going`) : null), pick('Games', S.games.level, [['off', 'Off'], ['easy', 'Easy'], ['medium', 'Medium'], ['hard', 'Hard']], v => act('POST', 'games/' + v)))] : []), ...S.tools.map(x => h('div', { className: 'ln' }, h('span', { title: x.about }, x.name), reach(x.name, x.reach, v => act('POST', 'tool/' + v, { name: x.name }))))]);
  put('plans', [...S.plans.map(p => h('div', { className: 'ln' }, h('button', { className: 'name', title: `${p.ask ? 'Asks the model' : 'Reminder'}, to ${p.ship}, next ${new Date(p.next).toLocaleString()}`, onclick: () => plan(p) }, p.text), h('span', {}, due(p)))),
    S.watch || S.alert ? h('div', { className: 'ln' }, h('span', { title: S.wrong.join('\n') || 'Nothing is wrong now' }, 'Alerts', S.wrong.length ? h('small', { className: 'bad' }, ` ${S.wrong.length} now`) : null), pick('Alerts', S.alert || 'off', [['off', 'Off'], ...S.allow.map(a => [a.ship, a.ship])], v => act('POST', 'alerts/' + v))) : null,
    S.allow.length ? h('div', { className: 'ln' }, h('button', { className: 'name', onclick: () => plan() }, 'New schedule')) : null].filter(Boolean));
  put('facts', [...S.facts.map(f => h('div', { className: 'ln' }, h('button', { className: 'name', onclick: () => fact(f) }, f.text), h('span', {}, place(f.in)))),
    h('div', { className: 'ln' }, h('button', { className: 'name', onclick: () => fact() }, 'New memory'))]);
  put('skills', [...S.skills.map(k => h('div', { className: 'ln' }, h('button', { className: 'name', title: k.when, onclick: () => skill(k) }, k.name), reach(k.name, k.reach, v => act('POST', 'skill/' + k.name, { ...k, reach: v })))),
    h('div', { className: 'ln' }, h('button', { className: 'name', onclick: () => skill() }, 'New skill'))]);
  put('work', [
    ...S.jobs.map(j => h('div', { className: 'ln' + (j.taken ? ' now' : '') }, h('span', {}, from(j)), h('span', {}, j.taken ? (j.used[0] || 'answering') + ' ' + span((Date.now() - j.taken) / 1000) : 'waiting'), h('button', { onclick: () => act('DELETE', 'job/' + j.id) }, 'Cancel'))),
    ...S.log.map(l => h('div', { className: 'ln' }, h('span', {}, from(l)), l.bad ? h('span', { className: 'bad', title: l.bad }, l.bad) : h('span', { title: [l.tokens + ' tokens', ...l.used].join(', ') }, (l.used.length ? l.used.join(', ') + ' ' : '') + span(l.took)), h('span', {}, ago(l.came))))]);
  if (!$('conf').dataset.dirty) for (const k of ['prompt', 'max', 'keep']) $(k).value = S.conf[k];
  put('keys', [h('button', { onclick: newKey }, S.key ? 'Replace key' : 'Create key'), S.key ? h('button', { onclick: () => ask('Delete the key? The model\'s computer can\'t connect until you make a new one.', 'Delete', () => act('DELETE', 'key')) }, 'Delete key') : null]);
}
const field = (tag, label, props) => h(tag, { ariaLabel: label, placeholder: label, required: true, ...props });
// a form in the dialog. save returns what's wrong, or a promise of the ship having taken it
function form(kids, save, gone) {
  const d = $('dlg'), err = h('p', { className: 'bad', role: 'alert', hidden: true }), say = t => { err.textContent = t; err.hidden = !t; };
  const go = async e => {
    e.preventDefault();
    try { const no = await save(); say(no || ''); if (!no) { d.close(); load(); } } catch (x) { say(x instanceof TypeError ? 'Can\'t reach the ship' : x.message); }
  };
  d.replaceChildren(h('form', { onsubmit: go }, kids, err, h('div', { className: 'row' }, gone ? h('button', { type: 'button', onclick: gone }, 'Delete') : null, h('span', { className: 'grow' }),
    h('button', { type: 'button', onclick: () => d.close() }, 'Cancel'), h('button', {}, 'Save'))));
  d.showModal();
}
const size = s => new TextEncoder().encode(s).length;
function skill(k) {
  const name = field('input', 'Name', { value: k ? k.name : '', maxLength: 40, pattern: '[a-z0-9\\-]+', title: 'Small letters, numbers and dashes', autocapitalize: 'off', autocomplete: 'off', spellcheck: false });
  const when = field('input', 'When to use it', { value: k ? k.when : '', maxLength: 300, autocomplete: 'off' });
  const text = field('textarea', 'Instructions', { value: k ? k.text : '', rows: 10 });
  form([name, when, text], async () => {
    const to = name.value, now = k && S.skills.find(x => x.name === k.name);
    if (to === 'new') return '/new already starts a chat over';
    if (to === 'stop') return '/stop already calls off a question';
    if ((!k || k.name !== to) && S.skills.some(x => x.name === to)) return 'There is already a skill with that name';
    if (size(text.value) > 8000) return 'Instructions are too long';
    if (size(when.value) > 300) return 'When to use it is too long';
    await call('POST', 'skill/' + to, { when: when.value.trim(), text: text.value.trim(), reach: now ? now.reach : 'dm' });
    if (k && k.name !== to) await call('DELETE', 'skill/' + k.name);
  }, k && (() => ask(`Delete ${k.name}?`, 'Delete', () => act('DELETE', 'skill/' + k.name))));
}
function plan(p) {
  const then = new Date(p ? p.next : Date.now() + 3600e3), iso = d => `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}`;
  const text = field('textarea', 'Reminder, or what to ask the model', { value: p ? p.text : '', rows: 3, maxLength: 1000 });
  const kind = pick('Kind', p && !p.ask ? 'say' : 'ask', [['ask', 'Ask the model'], ['say', 'Reminder']]), who = pick('To', p && p.ship, S.allow.map(a => [a.ship, a.ship]));
  const date = h('input', { type: 'date', ariaLabel: 'Date', required: !(p && p.days), value: iso(then), hidden: !!(p && p.days) }), at = h('input', { type: 'time', ariaLabel: 'Time', required: true, value: p && p.days ? clock(p.at) : two(then.getHours()) + ':' + (p ? two(then.getMinutes()) : '00') });
  const boxes = DAYS.map((d, i) => h('label', {}, h('input', { type: 'checkbox', value: i, checked: !!(p && p.days && p.days.includes(i)) }), d)), on = () => boxes.map(b => b.firstChild).filter(b => b.checked).map(b => +b.value);
  const days = h('div', { className: 'row days', role: 'group', ariaLabel: 'Repeat on', onchange: () => { date.hidden = on().length > 0; date.required = !date.hidden; } }, boxes);
  form([text, h('div', { className: 'row' }, kind, who, date, at), days], async () => {
    if (size(text.value.trim()) > 1000) return 'That\'s too long';
    const [hh, mm] = at.value.split(':').map(Number), body = { ship: who.value, text: text.value.trim(), ask: kind.value === 'ask' };
    if (on().length) Object.assign(body, { days: on(), at: hh * 60 + mm });
    else { body.once = new Date(date.value + 'T' + at.value).getTime(); if (body.once <= Date.now()) return 'That\'s in the past'; }
    await call('POST', 'plan/' + (p ? p.id : 'new'), body);
  }, p && (() => ask('Delete this schedule?', 'Delete', () => act('DELETE', 'plan/' + p.id))));
}
function fact(f) {
  const text = field('textarea', 'What to remember', { value: f ? f.text : '', rows: 3, maxLength: 500 });
  const all = [...new Set(['', ...S.allow.map(a => a.ship), ...S.channels.map(c => c.in), ...(f ? [f.in] : [])])], where = pick('Where', f ? f.in : '', all.map(c => [c, place(c)]));
  form([text, h('div', { className: 'row' }, where)], async () => {
    if (size(text.value.trim()) > 500) return 'That\'s too long';
    await call('POST', 'fact/' + (f ? f.id : 'new'), { in: where.value, text: text.value.trim() });
  }, f && (() => ask('Forget this?', 'Forget', () => act('DELETE', 'fact/' + f.id))));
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
