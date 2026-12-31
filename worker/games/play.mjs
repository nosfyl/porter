// looks ahead in a game of Gambit: {game, moves, side, level, offer} on stdin -> the moves worth considering, best first
// it finds moves that aren't blunders; which of them to play is up to the model
import * as C from './chess.mjs'; import { rule, every, replay } from './rules.mjs';
const WIN = 1e5, LEVEL = { easy: { depth: 2, margin: 110, top: 6 }, medium: { depth: 3, margin: 45, top: 5 }, hard: { depth: 9, margin: 10, top: 3 } }, TIME = +process.env.GAMBIT_MS || 2500;
const all = [...Array(64).keys()], sum = (p, f) => { let n = 0; for (let s = 0; s < 64; s++) { const k = p.board[s]; if (k) n += k > 8 ? -f(k - 8, 63 - s, s) : f(k, s, s); } return n; }, mid = (s) => 3.5 - Math.max(Math.abs(s % 8 - 3.5), Math.abs((s >> 3) - 3.5));
// ---- how good it looks for white, about 100 a pawn. squares are counted from one's own side
const WORTH = [0, 100, 320, 330, 500, 900, 0], home = (s) => 63 - s, mirror = (s) => (s >> 3) * 8 + 7 - s % 8;
const chess = (p) => { let big = 0; for (const k of p.board) if (k % 8 > 1 && k % 8 < 6) big += WORTH[k % 8]; return sum(p, (k, s) => { const r = s >> 3; return WORTH[k] + (k === 1 ? (r - 1) * (big < 2600 ? 14 : 4) + (r > 1 ? mid(s) * 7 : 0) : k === 2 ? mid(s) * 14 - 18 : k === 3 ? mid(s) * 7 - (r ? 0 : 10) : k === 4 ? (r === 6 ? 20 : 0) : k === 5 ? mid(s) * 2 : big < 2600 ? mid(s) * 12 : r ? -30 * r : [1, 6].includes(s % 8) ? 28 : 0); }); };
const checkers = (p) => sum(p, (k, s) => (k === 2 ? 175 + mid(s) * 6 : 100 + (s >> 3) * 4 + (s < 8 ? 10 : 0)));
const CORNER = [0, 7, 56, 63], near = (s) => { const x = Math.min(s % 8, 7 - s % 8), y = Math.min(s >> 3, 7 - (s >> 3)); return x + y === 0 ? 120 : x === 1 && y === 1 ? -45 : x + y === 1 ? -20 : !x || !y ? 12 : 1; };
function reversi(p, G) { let left = 0; for (const k of p.board) left += !k; if (left < 10) return sum(p, () => 25); const n = G.can(p, -1).length, m = G.can({ ...p, turn: C.flip(p.turn) }, -1).length; return sum(p, (k, _, s) => near(s)) + (p.turn === 'w' ? n - m : m - n) * 9; }
const four = (p, G) => G.edge(p) * 3 + sum(p, (k, _, s) => 3 - Math.abs(s % 8 - 3)) * 2;
// ---- the same shape for every game: moves, what comes of one, and who has won
const plain = { moves: (p, G) => { const l = every(G, p); return l.length ? l.map((m) => G.text(m)) : ['pass']; }, make: (p, m, G) => G.take(p, m), end: (x, G) => { const e = G.end(x.p, x); return e && (e[0] === 'draw' ? 0 : e[0] === x.p.turn ? WIN : -WIN); } };
const KINDS = {
  chess: { eval: chess, moves: (p) => C.every(p).sort((a, b) => hot(p, b) - hot(p, a)), make: (p, m) => ({ p: C.make(p, m) }), end: (x, G, l) => (l.length ? (C.few(x.p.board) ? 0 : null) : C.check(x.p) == null || C.check(x.p) === false || C.check(x.p) < 0 ? 0 : -WIN), loud: (p, m) => p.board[m[1]] || m[2] },
  checkers: { ...plain, eval: checkers, forced: (l) => l[0].length > 4 || Math.abs(l[0].charCodeAt(1) - l[0].charCodeAt(3)) > 1 }, four: { ...plain, eval: four, scale: .35 }, reversi: { ...plain, eval: reversi, scale: .5 },
};
const hot = (p, m) => (p.board[m[1]] ? 10 * WORTH[p.board[m[1]] % 8] - WORTH[p.board[m[0]] % 8] + 1e3 : 0) + (m[2] ? 5e3 : 0);
class Late extends Error {}
function search(K, G, until) {
  let n = 0; const mine = (p) => K.eval(p, G) * (p.turn === 'w' ? 1 : -1);
  return function go(x, d, a, b, ply) { // what it's worth to whoever moves next
    if (!(++n & 127) && Date.now() > until) throw new Late();
    let l = K === KINDS.chess ? K.moves(x.p) : null; const e = K.end(x, G, l); if (e != null) return e && e + (e < 0 ? ply : -ply); l ||= K.moves(x.p, G);
    if (d <= 0 && !(K.forced?.(l) && ply < 14)) { const v = mine(x.p); if (!K.loud || ply > 12) return v; if (v >= b) return v; a = Math.max(a, v); l = l.filter((m) => K.loud(x.p, m)); if (!l.length) return v; }
    for (const m of l) { const v = -go(K.make(x.p, m, G), d - 1, -b, -a, ply + 1); if (v > a) a = v; if (a >= b) break; } return a;
  };
}
export function think({ game, moves, level, offer }) {
  const G = rule(game), K = KINDS[game], L = LEVEL[level] || LEVEL.medium, line = replay(game, moves), x = line.at(-1), p = x.p; if (line.length !== moves.length + 1) throw Error('a move here isn\'t allowed'); const until = Date.now() + TIME, go = search(K, G, until), margin = L.margin * (K.scale || 1), text = (m) => (game === 'chess' ? C.uci(m) : m);
  const seen = []; if (game === 'chess') for (const y of line) { if (!y.p.half) seen.length = 0; seen.push(C.key(y.p)); }
  let root = every(G, p).map((m) => { const t = G.text(m), y = G.take(p, t), f = game === 'chess' ? C.fate(y.p, y.p.half ? seen : [], moves.length + 1) : ''; return { t, y, s: y.s, v: 0, even: ['thrice', 'fifty', 'long', 'few', 'stale'].includes(f) }; }), done = 0;
  const deep = L.depth + (game === 'four' && level === 'medium' ? 2 : 0); // it's a small board, and traps are long
  for (let d = 1; d <= deep; d++) {
    let best = -Infinity; const now = []; // each in a window just wide enough to know whether it's close to the best
    try { for (const r of root) { const v = r.even ? 0 : -go(r.y, d - 1, -Infinity, best === -Infinity ? Infinity : -(best - margin - 1), 1); now.push({ ...r, v }); best = Math.max(best, v); } } catch (e) { if (!(e instanceof Late)) throw e; if (done) break; for (const r of root.slice(now.length)) now.push({ ...r, v: -Infinity }); }
    root = now.sort((a, b) => b.v - a.v); done = d; if (Math.abs(root[0].v) > WIN - 99 || Date.now() > until) break;
  }
  const top = root[0].v, near = root.filter((r) => (Math.abs(top) > WIN - 99 ? r.v === top : r.v >= top - margin)).slice(0, L.top), side = p.turn === 'w' ? 1 : -1;
  // something big since my last turn? pieces won or lost, a crown, a corner
  const old = line.at(-3)?.p; let big = '';
  if (old) { const at = (q) => G.edge(q) * side, turn = at(p) - at(old), crown = (q, w) => q.board.filter((k) => k === (w ? 2 : 10)).length, corner = (q, w) => CORNER.filter((s) => q.board[s] && q.board[s] < 8 === w).length, me = side > 0;
    if (game === 'chess' && Math.abs(turn) >= 3) big = turn > 0 ? 'You have just won material.' : 'You have just lost material.';
    if (game === 'checkers') big = crown(p, me) > crown(old, me) ? 'You have just got a king.' : crown(p, !me) > crown(old, !me) ? 'They have just got a king.' : Math.abs(turn) >= 2 ? (turn > 0 ? 'You have just won two pieces.' : 'You have just lost two pieces.') : '';
    if (game === 'reversi') big = corner(p, me) > corner(old, me) ? 'You have just taken a corner.' : corner(p, !me) > corner(old, !me) ? 'They have just taken a corner.' : ''; }
  const rows = []; for (let y = G.r - 1; y >= 0; y--) rows.push(y + 1 + ' ' + Array.from({ length: G.c }, (_, c) => { const k = p.board[y * 8 + c]; return !k ? '.' : game === 'chess' ? ' PNBRQK  pnbrqk'[k] : k % 8 === 2 ? (k < 8 ? 'W' : 'B') : k < 8 ? 'w' : 'b'; }).join(' ')); rows.push('  ' + 'a b c d e f g h'.slice(0, G.c * 2 - 1));
  return { moves: near.map((r) => ({ move: r.t, name: r.s, worth: Math.round(r.v) })), board: rows.join('\n'), last: x.s || '', big, depth: done, draw: !!offer && (top < -60 * (K.scale || 1) || (moves.length > 80 && Math.abs(top) < 30)), standing: top > WIN - 99 ? 'You are about to win.' : top < 99 - WIN ? 'You are about to lose.' : top > 120 * (K.scale || 1) ? 'You are ahead.' : top < -120 * (K.scale || 1) ? 'You are behind.' : 'It is about even.' };
}
if (process.argv[1] === new URL(import.meta.url).pathname) { let s = ''; for await (const c of process.stdin) s += c; console.log(JSON.stringify(think(JSON.parse(s)))); }
