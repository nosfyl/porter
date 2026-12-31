"""Plays Gambit for Porter. games/play.mjs looks ahead and leaves out the blunders, the model picks from what's left.

Needs Node; without it nothing is offered and the ship keeps its games waiting. "node" in the environment
variable PORTER_NODE, on the PATH, or where Homebrew puts it.
"""
import json, os, re, shutil, subprocess, time

HERE = os.path.dirname(os.path.abspath(__file__))
NODE = os.environ.get("PORTER_NODE") or shutil.which("node") or next((p for p in ("/opt/homebrew/bin/node", "/usr/local/bin/node") if os.path.exists(p)), None)
NAMES = {"chess": "chess", "checkers": "checkers", "four": "Connect Four", "reversi": "Reversi"}
WAIT = 90  # seconds the model may take over a move


def think(job):
    g = job["play"]
    ask = {"game": g["game"], "moves": g["moves"], "level": job["level"], "offer": bool(g.get("offer")) and g["offer"] != job["side"]}
    r = subprocess.run([NODE, os.path.join(HERE, "games", "play.mjs")], input=json.dumps(ask), capture_output=True, text=True, timeout=60)
    if r.returncode: raise ValueError("couldn't think: " + (r.stderr.strip().split("\n") or [""])[-1][:120])
    return json.loads(r.stdout)


def loads(text):
    """What a small model means by json: maybe in a fence, maybe with words around it."""
    m = re.search(r"\{.*\}", re.sub(r"<think>.*?(</think>|$)", "", text or "", flags=re.S), re.S)
    got = json.loads(m.group(0)) if m else None
    if not isinstance(got, dict): raise ValueError("no json")
    return got


def turn(model, job, line, log):
    t = think(job); moves, best = t["moves"], t["moves"][0]
    if t["draw"]: return {"draw": True, "tokens": 0}
    if len(moves) == 1 and not t["big"]: return {"move": best["move"], "tokens": 0}  # nothing to choose, nothing to say
    game, me = NAMES[job["play"]["game"]], "white" if job["side"] == "w" else "black"
    marks = "capitals are white, small letters black" if game == "chess" else "w is white, b is black, W and B are kings" if game == "checkers" else "w is white, b is black"
    say = '\nAlso write "say": one short, friendly remark to them about what just happened, no more than 15 words. ' + t["big"] if t["big"] else ""
    text = "You're playing %s against %s, as %s (%s).\n\n%s\n\n%s%s\n\nGood moves here: %s\nPick the one you like best.%s\n\nAnswer only in JSON: {\"move\": \"...\"%s}" % (
        game, job["them"], me, marks, t["board"], "They played %s. " % t["last"] if t["last"] else "", t["standing"], ", ".join(m["name"] for m in moves), say, ', "say": "..."' if t["big"] else "")
    body = {"messages": [{"role": "system", "content": "%s\n\nYou are %s on Urbit." % (job.get("prompt") or "", job["us"])}, {"role": "user", "content": text}],
            "max_tokens": 120, "stream": False, "chat_template_kwargs": {"enable_thinking": False}}
    pick, words, used = best, "", 0
    try:
        r = line.post(model + "/v1/chat/completions", body, WAIT)
        used = (r.get("usage") or {}).get("completion_tokens", 0); got = loads(r["choices"][0]["message"].get("content"))
        want = re.sub(r"[\s+#–×x-]", "", str(got.get("move", "")).lower())
        pick = next((m for m in moves if want in (m["move"].lower(), re.sub(r"[\s+#–×x-]", "", m["name"].lower()))), best)
        if t["big"]: words = str(got.get("say") or "").strip()[:200]
    except Exception as e:
        line.check()  # called off
        log("  the model didn't pick, so the best one:", repr(e)[:120])
    return {"move": pick["move"], "say": words, "tokens": used}


def kits(fn, Kit):
    if not NODE: return []

    def bind(shown, act):
        def run(name, a):
            if name == "play_game":
                side = {"white": "w", "black": "b"}.get(str(a.get("your_side", "")).lower(), "")
                act({"do": "game", "game": str(a.get("game", "")), "side": side})
                return "Challenge sent: %s. They'll find it in Gambit, and the game starts when they accept." % NAMES[a["game"]]
            out = []
            for g in act({"do": "games"}):
                v, me = g["play"], g["side"]
                if not v["ok"]: out.append("%s: a challenge, not accepted yet" % NAMES[v["game"]]); continue
                mine = (len(v["moves"]) % 2 == 0) == (me == "w")
                t = think({"play": v, "side": me, "level": "easy"}) if mine else None
                out.append("%s: you are %s, %d moves so far, %s turn.%s" % (NAMES[v["game"]], "white" if me == "w" else "black", len(v["moves"]), "your" if mine else "their", " " + t["standing"] if t else ""))
            return "\n".join(out) or "none"
        return run
    return [Kit("Games", "Plays chess, checkers, Connect Four and Reversi in Gambit", [
        fn("play_game", "Challenge whoever you're talking with to a game in Gambit. Call this when they ask you to play: saying that you will does nothing.", ["game"],
           game={"type": "string", "enum": list(NAMES)}, your_side={"type": "string", "enum": ["white", "black"], "description": "your own side, only if they care. White begins"}),
        fn("games", "How your games with them stand.")], bind=bind)]
