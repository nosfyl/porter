// Runs inside the Glurff page. Does what Porter's page says: strolls, stands or follows, in the
// open area or in a room, and passes on what's said in a room.
(() => {
  if (window.__brain) return;
  const g = window.__game, chat = window.__hud?.events, born = { x: g.self.x, y: g.self.y, scene: g.scene };
  if (g.app?.renderer) g.app.renderer.render = () => {};  // nobody sees this screen
  let orders = { where: '', how: 'wander', roam: 5, asked: null, friends: [] };
  let rooms = [], home = { ...born, room: 0 }, ready = null, goal = null, path = [], until = 0, rest = Date.now() + 2000, stuck = null, crowd = 0, look = null, talk = 0, dirty = true;
  const bad = [], heard = [], known = new Set();
  const far = (a, b) => Math.hypot(a.x - b.x, a.y - b.y), me = () => ({ x: g.self.x, y: g.self.y });
  const place = () => rooms.find(r => r.id === orders.where) || null, num = () => place()?.num ?? 0;
  // standing within two tiles of someone in the open starts a voice call
  const space = () => g.room ? 1.3 : 2.7, close = () => g.room ? .9 : 2.3;
  const others = () => [...g.peers].filter(([, p]) => p.scene === g.scene && p.render).map(([ship, p]) => ({ ship, x: p.render.x, y: p.render.y }));
  // which room a point is in: the game asks this itself whenever it checks for a wall
  const at = (x, y) => { let r = null; const own = Object.hasOwn(g, 'blocked') ? g.blocked : null; g.blocked = n => { r = n; return false; };
    try { if (g.solidAt(x, y)) return null; } finally { own ? g.blocked = own : delete g.blocked; } return r; };
  const near4 = [[0, 0], [.35, 0], [-.35, 0], [0, .35], [0, -.35]];
  const open = (x, y) => near4.every(([a, b]) => !g.solidAt(x + a, y + b)) && !bad.some(b => far(b, { x, y }) < .7);
  const fits = (x, y) => open(x, y) && at(x, y) === num();
  const clear = (a, b, ok = fits) => { const n = Math.ceil(far(a, b) / .25) || 1; for (let i = 1; i <= n; i++) if (!ok(a.x + (b.x - a.x) * i / n, a.y + (b.y - a.y) * i / n)) return false; return true; };
  const stop = ms => { goal = null; path = []; g.setStick(null); rest = Date.now() + ms; };
  const go = (p, ms = 9000, more = []) => { goal = p; path = more; until = Date.now() + ms; stuck = { ...me(), at: Date.now() }; };
  const face = p => { const dx = p.x - g.self.x, dy = p.y - g.self.y, d = Math.abs(dx) > Math.abs(dy) ? (dx < 0 ? 'left' : 'right') : (dy < 0 ? 'up' : 'down');
    if (g.self.dir !== d) { g.setStick({ x: dx, y: dy, speed: .02 }); setTimeout(() => goal || g.setStick(null), 150); } };
  const spot = (around, r0, r1, ok = () => true) => {
    const ps = others();
    for (let i = 0; i < 80; i++) {
      const a = Math.random() * 2 * Math.PI, r = r0 + Math.random() * (r1 - r0), p = { x: around.x + Math.cos(a) * r, y: around.y + Math.sin(a) * r };
      if (ps.every(q => far(p, q) > space()) && ok(p) && fits(p.x, p.y) && clear(me(), p)) return p;
    }
    return null;
  };
  // the way there on foot, through doors, or null
  const route = (to, ok = open) => {
    const S = .5, key = (x, y) => x + ',' + y, a = { x: Math.round(g.self.x / S), y: Math.round(g.self.y / S) }, b = { x: Math.round(to.x / S), y: Math.round(to.y / S) };
    const from = new Map([[key(a.x, a.y), null]]); let edge = [a], end = null;
    while (edge.length && !end && from.size < 40000) {
      const next = [];
      for (const c of edge) {
        if (c.x === b.x && c.y === b.y) { end = c; break; }
        for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const n = { x: c.x + dx, y: c.y + dy, p: c }, k = key(n.x, n.y); if (!from.has(k) && (ok(n.x * S, n.y * S) || (n.x === b.x && n.y === b.y))) { from.set(k, c); next.push(n); } }
      }
      edge = next;
    }
    if (!end) return null;
    const all = []; for (let c = end; c; c = c.p) all.unshift({ x: c.x * S, y: c.y * S });
    const out = []; let i = 0; while (i < all.length - 1) { let j = all.length - 1; while (j > i + 1 && !clear(all[i], all[j], ok)) j--; out.push(all[j]); i = j; }
    return out.length ? out : [to];
  };
  // a room's floor, looked over once, and the middle-most free spot of it
  const middle = r => {
    if (r.middle) return r.middle;
    if (g.scene !== r.scene) g.setScene(r.scene, { x: g.world.w / 2, y: g.world.h / 2 });
    const pts = []; for (let y = .5; y < g.world.h; y += .5) for (let x = .5; x < g.world.w; x += .5) if (at(x, y) === r.num && near4.every(([a, b]) => at(x + a, y + b) === r.num)) pts.push({ x, y });
    if (!pts.length) return null;
    const c = { x: pts.reduce((n, p) => n + p.x, 0) / pts.length, y: pts.reduce((n, p) => n + p.y, 0) / pts.length };
    return r.middle = pts.sort((a, b) => far(a, c) - far(b, c))[0];
  };
  const jump = (scene, p) => { stop(1000); g.setScene(scene, { x: p.x, y: p.y, dir: 'down' }); g.onMove({ ...g.self }); };
  const settle = () => {
    stop(500); bad.length = 0; dirty = true;
    const r = place(), was = g.scene, stood = me();
    if (orders.where && !r) return;                      // a room that isn't there: stay put
    if (!r) home = { ...born, room: 0 };
    else {
      const m = middle(r); if (!m) return console.log('no floor in ' + r.id);
      home = { ...m, scene: r.scene, room: r.num };
      if (g.scene !== was) g.setScene(was, stood);
    }
    if (g.scene !== home.scene) return jump(home.scene, home);
    if (g.room === home.room && far(me(), home) < 12) return;
    const way = route(home); way ? go(way[0], 60000, way.slice(1)) : jump(home.scene, home);
  };
  const leader = () => orders.how === 'follow' ? others().filter(q => orders.friends.includes(q.ship)).sort((a, b) => far(me(), a) - far(me(), b))[0] : null;
  const tick = () => {
    if (!ready) return;
    const now = Date.now(), pos = me(), ps = others();
    window.__gap = g.peers.size ? 60 : 400;           // hardly draw while nobody's here
    if (goal) {
      const d = far(pos, goal);
      if (now - stuck.at > 1500) { if (far(pos, stuck) < .15) { const lost = path.length || goal.way; stop(500); if (lost) jump(home.scene, home); return; } stuck = { ...pos, at: now }; }
      if (d < .2) { if (path.length) { goal = path.shift(); goal.way = true; stuck = { ...pos, at: now }; return; } return stop(goal.quick ? 200 : 2000 + Math.random() * 7000); }
      if (now > until || (!path.length && !goal.way && ps.some(q => far(pos, q) < close() && far(goal, q) < far(pos, q)))) return stop(1500);
      return g.setStick({ x: goal.x - pos.x, y: goal.y - pos.y, speed: Math.min(goal.quick || path.length || goal.way ? 1 : .7, .2 + d) });
    }
    const boss = leader();
    if (boss) {                                       // wherever they go, rooms too
      const d = far(pos, boss);
      if (d > space() + 1) { const way = route(boss); if (way) { const p = way[0]; if (way.length > 1 || d > space() + .6) { const k = way.length > 1 ? 1 : (far(pos, p) - space() - .1) / far(pos, p); if (k > 0) go({ x: pos.x + (p.x - pos.x) * k, y: pos.y + (p.y - pos.y) * k, quick: true }, 2500); } } }
      if (!goal) face(boss);
      return;
    }
    if (orders.how === 'follow') {                    // they went to another map
      const p = [...g.peers].find(([s, p]) => orders.friends.includes(s) && p.scene !== g.scene && p.render)?.[1];
      if (p) return jump(p.scene, p.render);
    }
    if (g.scene !== home.scene || (g.room !== home.room && now > rest)) return settle();
    const next = ps.sort((a, b) => far(pos, a) - far(pos, b))[0], who = ps.find(q => q.ship === (orders.asked || (now < talk && look)));
    crowd = next && far(pos, next) < close() ? crowd || now : 0;
    if (crowd && now - crowd > 900) { const p = spot(pos, .6, 3, p => far(p, next) > far(pos, next)); if (p) return go(p, 4000); }
    if (who) {
      if (orders.how !== 'stay' && far(pos, who) > space() + 1.2) { const p = spot(who, space() + .1, space() + 1); if (p) return go(p); }
      return face(who);
    }
    if (next && far(pos, next) < 3.2) face(next);
    if (now < rest) return;
    if (orders.how === 'stay') { if (far(pos, home) > 1.5) { const way = route(home, fits); way ? go(way[0], 20000, way.slice(1)) : jump(home.scene, home); } return; }
    if (!ps.length) return;
    const p = far(pos, home) > orders.roam + 2 ? null : spot(home, 0, orders.roam);
    if (p) go(p);
    else { const way = route(home, fits); way && far(pos, home) > 1 ? go(way[0], 20000, way.slice(1)) : rest = now + 3000; }
  };
  chat?.onChange(m => { if (m && m.who !== ship() && g.room) heard.push({ who: m.who, id: m.eid, room: rooms.find(r => r.num === g.room)?.id || '', text: m.text }); });
  const ship = () => '~' + String(window.ship || '').replace('~', '');
  const parts = text => { const out = []; let t = text; while (t.length > 1500) { let i = t.lastIndexOf('\n', 1500); if (i < 500) i = t.lastIndexOf(' ', 1500); if (i < 500) i = 1500; out.push(t.slice(0, i)); t = t.slice(i).trim(); } return [...out, t].filter(Boolean); };
  // node calls these
  window.__orders = async o => {
    const was = orders; orders = { ...was, ...o };
    if (was.asked !== orders.asked) { if (orders.asked) { talk = 0; if (goal && !path.length && !goal.way) stop(0); } else { look = was.asked; talk = Date.now() + 12000; } }
    if (!ready || was.where !== orders.where || (was.how === 'follow' && orders.how !== 'follow')) { ready = true; settle(); } else if (was.roam !== orders.roam || was.how !== orders.how) rest = 0;
    const said = [];
    for (const w of orders.say || []) {
      said.push(w.id); if (known.has(w.id)) continue; known.add(w.id);
      if (rooms.find(r => r.id === w.room)?.num !== g.room) { console.log('left the room before answering'); continue; }
      let to = w.to; for (const t of parts(w.text)) { await chat.chat(t, to || null).catch(e => console.log(String(e))); to = ''; }
    }
    return said;
  };
  window.__news = () => { const r = rooms.find(r => r.num === g.room); return { room: r ? r.id : '', with: [...g.peers.keys()], rooms: rooms.map(r => ({ id: r.id, name: r.name })) }; };
  window.__heard = () => heard.splice(0);
  window.__brain = () => ({ ...me(), dir: g.self.dir, scene: g.scene, room: g.room, home, goal, left: path.length, how: orders.how, where: orders.where, asked: orders.asked, all: g.peers.size, lines: (chat?.lines() ?? []).map(m => m.who + " " + m.text.length) });
  window.__map = doc => { rooms = doc.maps.flatMap(m => m.areas.filter(a => a.mode !== 'world' && a.mode !== 'quiet').map(a => ({ id: a.id, num: a.num, name: a.name || a.id, scene: m.id }))); return rooms.length; };
  setInterval(tick, 100);
  setInterval(() => window.dispatchEvent(new Event('pointermove')), 60000);  // or it would fall asleep
})();
