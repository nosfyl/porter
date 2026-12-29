#!/usr/bin/env python3
"""Answers Porter's Tlon messages with the language model on this computer.

Asks the ship for work, runs it, sends the answer back. Only ever connects outwards.
Settings, in ~/.config/porter.json (keep it readable by you alone):
  {"ship": "https://moon.example.com", "key": "...", "model": "http://127.0.0.1:8000"}
"""
import json, os, re, stat, sys, time, urllib.error, urllib.request

CONF = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/.config/porter.json")


def log(*a):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), *a, flush=True)


def call(url, body=None, key=None, timeout=30):
    head = {"content-type": "application/json", "user-agent": "porter-worker"}
    if key:
        head["authorization"] = "Bearer " + key
    data = None if body is None else json.dumps(body).encode()
    with urllib.request.urlopen(urllib.request.Request(url, data, head), timeout=timeout) as r:
        raw = r.read()
        return json.loads(raw) if raw else None


# ---- markdown to a Tlon story ----
INLINE = re.compile(r"`([^`\n]+)`|\*\*(.+?)\*\*|\[([^\]\n]+)\]\((https?://[^\s)]+)\)|(https?://[^\s<>)\]]*[^\s<>)\].,;:!?])"
                    r"|(?<![\w*])\*([^\s*](?:[^*\n]*[^\s*])?)\*(?![\w*])")


def inlines(text):
    out, at = [], 0
    for m in INLINE.finditer(text):
        if m.start() > at:
            out.append(text[at:m.start()])
        code, bold, name, href, url, ital = m.groups()
        if code: out.append({"inline-code": code})
        elif bold: out.append({"bold": inlines(bold)})
        elif href: out.append({"link": {"href": href, "content": name}})
        elif url: out.append({"link": {"href": url, "content": url}})
        else: out.append({"italics": inlines(ital)})
        at = m.end()
    if at < len(text):
        out.append(text[at:])
    return out


def story(md):
    out, para, items, kind = [], [], [], None

    def flush():
        nonlocal para, items, kind
        if para:
            line = []
            for i, p in enumerate(para):
                line += ([{"break": None}] if i else []) + inlines(p)
            out.append({"inline": line})
        if items:
            out.append({"block": {"listing": {"list": {"type": kind, "contents": [], "items": [{"item": inlines(t)} for t in items]}}}})
        para, items, kind = [], [], None

    lines, i = md.strip().split("\n"), 0
    while i < len(lines):
        s = lines[i].rstrip(); i += 1
        fence = re.match(r"\s*```\s*([\w+-]*)", s)
        if fence:
            flush(); code = []
            while i < len(lines) and not lines[i].strip().startswith("```"):
                code.append(lines[i]); i += 1
            i += 1
            out.append({"block": {"code": {"code": "\n".join(code), "lang": fence.group(1) or "plaintext"}}})
            continue
        head = re.match(r"(#{1,6})\s+(.*)", s)
        item = re.match(r"\s*(?:([-*+])|\d+[.)])\s+(.*)", s)
        if head:
            flush(); out.append({"block": {"header": {"tag": "h%d" % len(head.group(1)), "content": inlines(head.group(2))}}})
        elif re.fullmatch(r"\s*([-*_])(\s*\1){2,}\s*", s):
            flush(); out.append({"block": {"rule": None}})
        elif item:
            k = "unordered" if item.group(1) else "ordered"
            if para or (kind and kind != k): flush()
            kind = k; items.append(item.group(2))
        elif not s.strip():
            flush()
        elif s.startswith(">"):
            flush(); out.append({"inline": [{"blockquote": inlines(s.lstrip("> "))}]})
        else:
            if items: flush()
            para.append(s)
    flush()
    return out


# ---- the model ----
def name(model):
    try:
        return os.path.basename(call(model + "/v1/models", timeout=5)["data"][0]["id"]).replace(".gguf", "")
    except Exception:
        return None


def answer(model, job):
    r = call(model + "/v1/chat/completions", {"messages": job["messages"], "max_tokens": job["max"], "stream": False,
             "chat_template_kwargs": {"enable_thinking": False}}, timeout=840)
    text = r["choices"][0]["message"].get("content") or ""
    text = re.sub(r"<think>.*?(</think>|$)", "", text, flags=re.S).strip()
    if text and r["choices"][0].get("finish_reason") == "length":
        text += "…"
    return {"text": text, "story": story(text), "tokens": (r.get("usage") or {}).get("completion_tokens", 0)}


def main():
    if stat.S_IMODE(os.stat(CONF).st_mode) & 0o077:
        sys.exit(CONF + " can be read by other people here. Run: chmod 600 " + CONF)
    conf = json.load(open(CONF))
    ship, key, model = conf["ship"].rstrip("/"), conf["key"], conf.get("model", "http://127.0.0.1:8000").rstrip("/")
    slow = 5
    log("started")
    while True:
        try:
            mine = name(model)
            if not mine:  # say nothing to the ship, so it shows as offline and messages wait
                log("the model isn't answering"); time.sleep(20); continue
            job = call(ship + "/porter/poll", {"model": mine}, key, timeout=70)
            slow = 5
            if not job:
                continue
            log("job", job["id"]); t = time.time()
            try:
                res = answer(model, job)
            except urllib.error.HTTPError as e:
                res = {"error": "the model answered %d" % e.code}
            except Exception as e:
                res = {"error": str(getattr(e, "reason", e))[:150] or type(e).__name__}
            for n in range(6):
                try:
                    call("%s/porter/done/%d" % (ship, job["id"]), res, key); break
                except Exception as e:
                    log("couldn't deliver:", e); time.sleep(5 * (n + 1))
            log("job", job["id"], res.get("error") or "%d tokens" % res["tokens"], "%.0fs" % (time.time() - t))
        except urllib.error.HTTPError as e:
            log("the ship answered", e.code, "(wrong key)" if e.code == 401 else ""); time.sleep(60 if e.code == 401 else slow); slow = min(slow * 2, 120)
        except Exception as e:
            log("can't reach the ship:", e); time.sleep(slow); slow = min(slow * 2, 120)


if __name__ == "__main__":
    main()
