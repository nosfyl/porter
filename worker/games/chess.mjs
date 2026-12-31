// from Gambit's desk/web/chess.js, by sync.sh. change it there
// the rules, for the page: the same as lib/chess.hoon, where the host checks every move. tools/parity.mjs compares them
const straight = [[1, 0], [-1, 0], [0, 1], [0, -1]], aslant = [[1, 1], [1, -1], [-1, 1], [-1, -1]], around = [...straight, ...aslant];
const jumps = [[2, 1], [2, -1], [-2, 1], [-2, -1], [1, 2], [1, -2], [-1, 2], [-1, -2]];
export const kind = (p) => p % 8, flip = (s) => (s === 'w' ? 'b' : 'w'), is = (p, s) => p !== 0 && (s === 'b') === (p > 8), man = (k, s) => (s === 'w' ? k : k + 8);
export const name = (s) => 'abcdefgh'[s % 8] + ((s >> 3) + 1), square = (n) => n.charCodeAt(0) - 97 + 8 * (n.charCodeAt(1) - 49), LONGEST = 1200;
const go = (s, [f, r]) => { const x = s % 8 + f, y = (s >> 3) + r; return x < 0 || x > 7 || y < 0 || y > 7 ? -1 : y * 8 + x; };
export function fen(t) {
  const [b, turn, c, e, h] = t.split(' '), board = Array(64).fill(0);
  b.split('/').forEach((row, i) => { let f = 0; for (const x of row) { if (x > '0' && x < '9') f += +x; else { const k = ' pnbrqk'.indexOf(x.toLowerCase()); board[(7 - i) * 8 + f++] = x === x.toLowerCase() ? k + 8 : k; } } });
  return { board, turn, castle: [...'KQkq'].reduce((n, x, i) => n + (c.includes(x) ? 1 << i : 0), 0), ep: e === '-' ? -1 : square(e), half: +h || 0 };
}
export const begin = () => fen('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1');
function ray(b, s, d) { const o = []; while ((s = go(s, d)) >= 0) { o.push(s); if (b[s]) break; } return o; }
function hit(b, s, by) {
  const near = (ds, k) => ds.some((d) => { const n = go(s, d); return n >= 0 && b[n] === man(k, by); });
  const far = (ds, k) => ds.some((d) => { const l = ray(b, s, d), p = l.length ? b[l.at(-1)] : 0; return p === man(k, by) || p === man(5, by); });
  return near(by === 'w' ? [[-1, -1], [1, -1]] : [[-1, 1], [1, 1]], 1) || near(jumps, 2) || near(around, 6) || far(aslant, 3) || far(straight, 4);
}
export const king = (b, s) => b.indexOf(man(6, s)), check = (p) => hit(p.board, king(p.board, p.turn), flip(p.turn));
function reach(p, s) {
  const b = p.board, w = b[s], me = p.turn; if (!is(w, me)) return [];
  const hop = (ds) => ds.map((d) => go(s, d)).filter((n) => n >= 0 && !is(b[n], me)).map((n) => [s, n, 0]), run = (ds) => ds.flatMap((d) => ray(b, s, d)).filter((n) => !is(b[n], me)).map((n) => [s, n, 0]);
  switch (kind(w)) { case 2: return hop(jumps); case 3: return run(aslant); case 4: return run(straight); case 5: return run(around); case 6: return [...hop(around), ...castles(p, s)]; }
  const up = me === 'w' ? 1 : -1, to = [], one = go(s, [0, up]);
  if (one >= 0 && !b[one]) { to.push(one); if (s >> 3 === (me === 'w' ? 1 : 6) && !b[one + 8 * up]) to.push(one + 8 * up); }
  for (const f of [-1, 1]) { const n = go(s, [f, up]); if (n >= 0 && (n === p.ep || is(b[n], flip(me)))) to.push(n); }
  return to.flatMap((n) => (n < 8 || n > 55 ? [5, 2, 4, 3].map((k) => [s, n, k]) : [[s, n, 0]]));
}
function castles(p, s) {
  const b = p.board, foe = flip(p.turn), bits = p.turn === 'w' ? p.castle : p.castle >> 2, o = []; if (!(bits & 3) || hit(b, s, foe)) return o;
  if (bits & 1 && !b[s + 1] && !b[s + 2] && !hit(b, s + 1, foe)) o.push([s, s + 2, 0]);
  if (bits & 2 && !b[s - 1] && !b[s - 2] && !b[s - 3] && !hit(b, s - 1, foe)) o.push([s, s - 2, 0]);
  return o;
}
const LOST = { 0: 2, 4: 3, 7: 1, 56: 8, 60: 12, 63: 4 };
export function make(p, [from, to, pro]) {
  const b = p.board.slice(), w = b[from], k = kind(w), took = b[to], me = p.turn, foe = flip(me);
  b[from] = 0; b[to] = pro ? man(pro, me) : w;
  if (k === 1 && to === p.ep) b[me === 'w' ? to - 8 : to + 8] = 0;
  if (k === 6 && to === from + 2) { b[from + 3] = 0; b[from + 1] = man(4, me); }
  if (k === 6 && to === from - 2) { b[from - 4] = 0; b[to + 1] = man(4, me); }
  const beside = k === 1 && Math.abs(to - from) === 16 && [-1, 1].some((f) => { const n = go(to, [f, 0]); return n >= 0 && b[n] === man(1, foe); });
  return { board: b, turn: foe, castle: p.castle & ~((LOST[from] || 0) | (LOST[to] || 0)), ep: beside ? (from + to) / 2 : -1, half: k === 1 || took ? 0 : p.half + 1 };
}
const safe = (p, m) => { const b = make(p, m).board; return !hit(b, king(b, p.turn), flip(p.turn)); };
export const legal = (p, s) => reach(p, s).filter((m) => safe(p, m));
export const every = (p) => p.board.flatMap((_, s) => legal(p, s));
export const key = (p) => [p.board.join(), p.turn, p.castle, p.ep].join(' ');
export function few(b) {
  const minor = []; for (let i = 0; i < 64; i++) { const k = kind(b[i]); if (k === 1 || k === 4 || k === 5) return false; if (k === 2 || k === 3) minor.push([k, ((i >> 3) + i % 8) % 2]); }
  return minor.length < 2 || minor.every(([k, c]) => k === 3 && c === minor[0][1]);
}
export function fate(p, seen, n) { // seen: keys of the positions before this one
  if (!every(p).length) return check(p) ? 'mate' : 'stale'; if (few(p.board)) return 'few';
  const k = key(p); return seen.filter((x) => x === k).length > 1 ? 'thrice' : p.half >= 100 ? 'fifty' : n >= LONGEST ? 'long' : 'play';
}
export const uci = ([a, b, k]) => name(a) + name(b) + ' .nbrq'[k].trim();
export const read = (t) => (/^([a-h][1-8]){2}[nbrq]?$/.test(t) ? [square(t), square(t.slice(2)), t[4] ? ' .nbrq'.indexOf(t[4]) : 0] : null);
export const find = (p, t) => { const m = read(t); return m && legal(p, m[0]).find((x) => x[1] === m[1] && x[2] === m[2]); };
export function san(p, m) { // Nbd7, exd5, O-O, e8=Q+
  const [from, to, pro] = m, k = kind(p.board[from]), took = p.board[to] || (k === 1 && to === p.ep), q = make(p, m); let t;
  if (k === 6 && Math.abs(to - from) === 2) t = to > from ? 'O-O' : 'O-O-O';
  else if (k === 1) t = (took ? name(from)[0] + 'x' : '') + name(to) + (pro ? '=' + ' .NBRQ'[pro] : '');
  else {
    const o = p.board.flatMap((x, s) => (x === p.board[from] && s !== from && legal(p, s).some((y) => y[1] === to) ? [s] : []));
    const by = !o.length ? '' : !o.some((s) => s % 8 === from % 8) ? name(from)[0] : !o.some((s) => s >> 3 === from >> 3) ? name(from)[1] : name(from);
    t = ' .NBRQK'[k] + by + (took ? 'x' : '') + name(to);
  }
  return t + (check(q) ? (every(q).length ? '+' : '#') : '');
}
// a whole game: every position, with the move that led to it. stops at one that can't be played
export function replay(moves) {
  let p = begin(); const o = [{ p }];
  for (const t of moves) { const m = find(p, t); if (!m) break; const s = san(p, m); p = make(p, m); o.push({ p, m, s }); }
  return o;
}
