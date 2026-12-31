// from Gambit's desk/web/rules.js, by sync.sh. change it there
// every game we know, behind one door: the same as lib/rules.hoon, where the host checks every move.
// can(p, s): where the piece on s may go, or with s = -1 where a new one may be put. a move is [from, to, promotion], with its text, and its way for a chain of jumps
// take(p, text): what comes of it, or null. {p, m: squares to light up, s: how it's written, line: the winning four}
import * as C from './chess.mjs';
const { is, man, flip, kind, name, square } = C, go = (s, [f, r]) => { const x = s % 8 + f, y = (s >> 3) + r; return x < 0 || x > 7 || y < 0 || y > 7 ? -1 : y * 8 + x; }, mv = (from, to, text, way) => Object.assign([from, to, 0], { text, way });
const ALL = [...Array(64).keys()], AROUND = [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]], count = (b, s) => b.reduce((n, k) => n + is(k, s), 0), blank = () => Array(64).fill(0), OTHER = { w: 'b', b: 'w' };
// checkers
const ahead = (p) => (kind(p) === 2 ? AROUND.slice(4) : p < 8 ? [[1, 1], [-1, 1]] : [[1, -1], [-1, -1]]), crowns = (p, to) => kind(p) === 1 && to >> 3 === (p < 8 ? 7 : 0);
const walks = (b, s, p) => ahead(p).map((d) => go(s, d)).filter((n) => n >= 0 && !b[n]).map((n) => [n]);
function leaps(b, s, p) { return ahead(p).flatMap((d) => { const mid = go(s, d), to = mid < 0 ? -1 : go(mid, d); if (to < 0 || b[to] || !is(b[mid], p < 8 ? 'b' : 'w')) return []; if (crowns(p, to)) return [[to]]; const c = b.slice(); c[mid] = 0; const on = leaps(c, to, p); return on.length ? on.map((l) => [to, ...l]) : [[to]]; }); }
const jumps = (b, s) => { const c = b.slice(); c[s] = 0; return leaps(c, s, b[s]); }, hungry = (b, who) => ALL.some((s) => is(b[s], who) && jumps(b, s).length);
const ways = (p, s) => (!is(p.board[s], p.turn) ? [] : hungry(p.board, p.turn) ? jumps(p.board, s) : walks(p.board, s, p.board[s]));
// reversi
function flips(b, s, who) { if (b[s]) return []; return AROUND.flatMap((d) => { const l = []; let n = s; while ((n = go(n, d)) >= 0 && b[n]) { if (is(b[n], who)) return l; l.push(n); } return []; }); }
const spots = (p) => ALL.filter((s) => flips(p.board, s, p.turn).length);
// four
const LINES = ALL.filter((s) => s % 8 < 7 && s < 48).flatMap((s) => [[1, 0], [0, 1], [1, 1], [1, -1]].map((d) => [0, 1, 2, 3].map((i) => { const x = s % 8 + d[0] * i, y = (s >> 3) + d[1] * i; return x < 7 && y >= 0 && y < 6 ? y * 8 + x : -1; })).filter((l) => !l.includes(-1)));
const V = [0, 1, 3, 3, 5, 9, 0], sum = (f) => (p) => p.board.reduce((n, k) => n + (k ? f(k) * (k > 8 ? -1 : 1) : 0), 0), nil = () => 0;
export const GAMES = {
  chess: { name: 'Chess', c: 8, r: 8, begin: C.begin, can: (p, s) => (s < 0 ? [] : C.legal(p, s)), text: C.uci, take(p, t) { const m = C.find(p, t); return m ? { p: C.make(p, m), m, s: C.san(p, m) } : null; }, edge: sum((k) => V[kind(k)]), top: 12, draws: true },
  checkers: { name: 'Checkers', c: 8, r: 8, disc: true, draws: true, edge: sum((k) => (kind(k) === 2 ? 2 : 1)), top: 10, text: (m) => m.text,
    begin: () => ({ board: ALL.map((s) => ((s % 8 + (s >> 3)) % 2 ? 0 : s < 24 ? 1 : s > 39 ? 9 : 0)), turn: 'w', quiet: 0, seen: [] }), can: (p, s) => (s < 0 ? [] : ways(p, s).map((w) => mv(s, w.at(-1), name(s) + w.map(name).join(''), w))),
    take(p, t) {
      if (!/^([a-h][1-8]){2,}$/.test(t)) return null; const [from, ...way] = t.match(/../g).map(square), must = hungry(p.board, p.turn); if (!ways(p, from).some((w) => w.join() === way.join())) return null; const b = p.board.slice(), k = b[from], to = way.at(-1); b[from] = 0; if (must) way.reduce((a, x) => { b[(a + x) / 2] = 0; return x; }, from); b[to] = crowns(k, to) ? k + 1 : k;
      const slow = !must && kind(k) === 2, q = { board: b, turn: flip(p.turn), quiet: slow ? p.quiet + 1 : 0, seen: slow ? [...p.seen, p.board.join() + p.turn] : [] }; return { p: q, m: [from, to, 0], s: must ? [from, ...way].map(name).join('×') : name(from) + '–' + name(to) };
    }, end: (p) => (!ALL.some((s) => ways(p, s).length) ? [flip(p.turn), 'stuck'] : p.seen.filter((x) => x === p.board.join() + p.turn).length > 1 ? ['draw', 'thrice'] : p.quiet >= 80 ? ['draw', 'quiet'] : null) },
  four: { name: 'Four', c: 7, r: 6, disc: true, place: true, drop: true, upright: true, top: 40, text: (m) => m.text, begin: () => ({ board: blank(), turn: 'w' }),
    can: (p, s) => (s >= 0 ? [] : [...'abcdefg'].flatMap((t, x) => { const y = [0, 1, 2, 3, 4, 5].find((r) => !p.board[r * 8 + x]); return y == null ? [] : [mv(-1, y * 8 + x, t)]; })), take(p, t) { const m = this.can(p, -1).find((x) => x.text === t); if (!m) return null; const b = p.board.slice(); b[m[1]] = man(1, p.turn); const line = LINES.filter((l) => l.every((s) => b[s] === b[m[1]])).flat(); return { p: { board: b, turn: flip(p.turn) }, m: [m[1]], s: t, line: line.length ? line : null }; },
    edge: (p) => LINES.reduce((n, l) => { const w = l.filter((s) => p.board[s] === 1).length, b = l.filter((s) => p.board[s] === 9).length; return n + (w && b ? 0 : w ** 3 - b ** 3); }, 0), end: (p, x) => (x.line ? [flip(p.turn), 'four'] : !p.board.includes(0, 40) || [40, 41, 42, 43, 44, 45, 46].every((s) => p.board[s]) ? ['draw', 'full'] : null) },
  reversi: { name: 'Reversi', c: 8, r: 8, disc: true, place: true, tally: true, top: 40, text: (m) => m.text, begin: () => { const board = blank(); board[28] = board[35] = 1; board[27] = board[36] = 9; return { board, turn: 'w' }; },
    can: (p, s) => (s >= 0 ? [] : spots(p).map((t) => mv(-1, t, name(t)))), take(p, t) { if (t === 'pass') return spots(p).length ? null : { p: { ...p, turn: flip(p.turn) }, m: null, s: 'pass' }; const s = /^[a-h][1-8]$/.test(t) ? square(t) : -1, f = s < 0 ? [] : flips(p.board, s, p.turn); if (!f.length) return null; const b = p.board.slice(); for (const x of [s, ...f]) b[x] = man(1, p.turn); return { p: { board: b, turn: flip(p.turn) }, m: [s], s: t }; },
    edge: sum(() => 1), end: (p) => { if (spots(p).length || spots({ ...p, turn: flip(p.turn) }).length) return null; const w = count(p.board, 'w'), b = count(p.board, 'b'); return [w === b ? 'draw' : w > b ? 'w' : 'b', 'count']; } },
};
export const rule = (g) => GAMES[g] || GAMES.chess, tally = count;
export const every = (G, p) => [-1, ...ALL].flatMap((s) => G.can(p, s));
// a whole game: every position, with the move that led to it. stops at one that can't be played
export function replay(game, moves) { const G = rule(game); let p = G.begin(); const o = [{ p }]; for (const t of moves) { const x = G.take(p, t); if (!x) break; p = x.p; o.push(x); } return o; }
