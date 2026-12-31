"""The tools Porter's worker can give the model, in kits that are switched on and off in the app.

Built in: Web (search needs `pip install ddgs`, reading pages doesn't), Calculator (sums, dates, the time),
and Reminders and Memory, which are kept on the ship. Games, in porter_games.py, if Node is installed.
Your own: every .py file in the "tools" folder named in porter.json is a kit:

  NAME = "Lights"; ABOUT = "Turns the desk lamp on and off"      # both optional
  TOOLS = [{"name": "lamp", "description": "...", "parameters": {<json schema>}}]
  def run(name, args): return "text, or anything json can hold"
  def alerts(): return {"disk": "The disk is nearly full"}         # optional: all that's wrong now, asked every minute

MCP tools of a llama-server (--mcp-servers-config): the ones listed under "mcp" in porter.json.
"""
import ast, base64, datetime, html.parser, http.client, importlib.util, ipaddress, json, math, operator, os, re, shutil, socket, subprocess, tempfile, threading, time
import urllib.error, urllib.parse, urllib.request

import porter_games

PAGE, MOST = 3500, 6000  # characters of a page at a time, and of any answer: small models read slowly
URL = re.compile(r"https?://[^\s<>\"'\])]+")


def fn(name, description, need=(), /, **props):
    return {"name": name, "description": description,
            "parameters": {"type": "object", "properties": props, "required": list(need)}}


class Kit:
    def __init__(self, name, about, tools, run=None, bind=None, alerts=None):
        self.name, self.about, self.tools, self.alerts = name[:40], about[:200], tools, alerts
        self.bind = bind or (lambda shown, act: run)  # made anew for each question


# ---- the web, and never this network ----
def public(host, port):
    """Addresses of a host, only if all of them are on the public internet."""
    found = [i[4][0].split("%")[0] for i in socket.getaddrinfo(host, port, type=socket.SOCK_STREAM)]
    ips = [ipaddress.ip_address(a) for a in found]
    ips = [getattr(i, "ipv4_mapped", None) or i for i in ips]
    if not ips or not all(i.is_global and not i.is_multicast for i in ips):
        raise ValueError("only public web pages can be opened")
    return found


def dial(self):  # connect to the address that was checked, so a second lookup can't give another
    last = None
    for a in public(self.host, self.port):
        try:
            return socket.create_connection((a, self.port), self.timeout)
        except OSError as e:
            last = e
    raise last


class Plain(http.client.HTTPConnection):
    def connect(self):
        self.sock = dial(self)


class Secure(http.client.HTTPSConnection):
    def connect(self):
        self.sock = self._context.wrap_socket(dial(self), server_hostname=self.host)


class PlainOnly(urllib.request.HTTPHandler):
    def http_open(self, req):
        return self.do_open(Plain, req)


class SecureOnly(urllib.request.HTTPSHandler):
    def https_open(self, req):
        return self.do_open(Secure, req)


class SameKind(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, to):  # python would follow one to ftp as well
        if not to.lower().startswith(("http://", "https://")): raise ValueError("only public web pages can be opened")
        return super().redirect_request(req, fp, code, msg, headers, to)


OPEN = urllib.request.build_opener(urllib.request.ProxyHandler({}), PlainOnly, SecureOnly, SameKind)


class Reader(html.parser.HTMLParser):
    SKIP = {"script", "style", "noscript", "svg", "iframe", "nav", "footer", "aside", "template"}
    LINE = {"p", "li", "h1", "h2", "h3", "h4", "h5", "tr", "br", "div", "section", "article", "blockquote", "pre"}

    def __init__(self, base):
        super().__init__()
        self.base, self.out, self.links, self.title, self.skip, self.href, self.titled = base, [], [], "", [], None, False

    def handle_starttag(self, tag, attrs):
        if tag in self.SKIP: self.skip.append(tag)
        elif tag == "title": self.titled = True
        elif tag == "a" and not self.skip: self.href = (dict(attrs).get("href") or "", len(self.out))
        if tag in self.LINE: self.out.append("\n")

    def handle_endtag(self, tag):
        if tag in self.skip: del self.skip[self.skip.index(tag):]
        elif tag == "title": self.titled = False
        elif tag == "a" and self.href:
            text, to = " ".join("".join(self.out[self.href[1]:]).split()), urllib.parse.urljoin(self.base, self.href[0]).split("#")[0]
            if len(text) > 3 and to.startswith("http") and to != self.base and all(to != l["url"] for l in self.links):
                self.links.append({"text": text[:80], "url": to})
            self.href = None
        if tag in self.LINE: self.out.append("\n")

    def handle_data(self, data):
        if self.titled: self.title += data
        elif not self.skip: self.out.append(data)

    def text(self):
        t = re.sub(r"[ \t\r\f\v\xa0]+", " ", "".join(self.out))
        return re.sub(r" ?\n\s*\n\s*", "\n\n", re.sub(r" *\n *", "\n", t)).strip()


class Web:
    """One for each question. It only opens addresses it was shown, by a person, a search or a page:
    a page can talk the model into things, and an address it makes up could carry the chat away."""

    def __init__(self, said):
        self.known, self.pages = {u.rstrip(".,;:!?") for u in URL.findall(said)}, {}

    def run(self, name, a):
        return self.search(str(a.get("query", "")), a.get("news")) if name == "web_search" else self.read(str(a.get("url", "")), a.get("start"))

    def search(self, query, news):
        from ddgs import DDGS
        d = DDGS(timeout=15)
        got = [{"title": r.get("title", ""), "url": r.get("href") or r.get("url", ""), "text": (r.get("body") or "")[:200],
                **({"date": r["date"]} if r.get("date") else {})} for r in (d.news if news else d.text)(query, max_results=6) or []]
        self.known.update(r["url"] for r in got)
        return got or "nothing found"

    def read(self, url, start):
        url, start = url.strip().split("#")[0], max(0, int(start or 0))
        if url not in {u.split("#")[0] for u in self.known}:
            return {"error": "you can only open an address from the user, a search or a page you read. Search for it instead"}
        if not url.lower().startswith(("http://", "https://")): return {"error": "only web pages can be opened"}
        if url not in self.pages:
            req = urllib.request.Request(url, headers={"user-agent": "Mozilla/5.0 (compatible; porter)", "accept": "text/html,text/plain;q=0.9"})
            with OPEN.open(req, timeout=20) as r:
                kind, at, raw = r.headers.get_content_type(), r.geturl(), r.read(3_000_000)
                text = raw.decode(r.headers.get_content_charset() or "utf-8", "replace")
            if "html" in kind:
                p = Reader(at); p.feed(text); p.close()
                self.pages[url] = p.title.strip()[:200], p.text(), p.links[:12]
            elif kind.startswith("text/") or "json" in kind or "xml" in kind:
                self.pages[url] = "", text, []
            else:
                return {"error": "not a page that can be read (%s)" % kind}
        title, text, links = self.pages[url]
        self.known.update(l["url"] for l in links)
        out = {"title": title, "text": text[start:start + PAGE] or "no text here (the page may need JavaScript)"}
        if start + PAGE < len(text): out["more"] = "goes on, read it with start=%d" % (start + PAGE)
        if links and not start: out["links"] = links
        return out


def web():
    tools = [fn("read_page", "Read a web page as text. Only addresses the user gave you, or that a search or page showed you.", ["url"],
                url={"type": "string"}, start={"type": "integer", "description": "where to go on in a long page"})]
    if importlib.util.find_spec("ddgs"):
        tools.insert(0, fn("web_search", "Search the web. Use it for anything recent or that you aren't sure of. One search is usually enough.", ["query"],
                           query={"type": "string"}, news={"type": "boolean", "description": "only recent news"}))
    return Kit("Web", "Searches the web and reads public pages" if len(tools) > 1 else "Reads public pages it's given", tools, bind=lambda shown, act: Web(shown).run)


# ---- sums ----
OPS = {ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul, ast.Div: operator.truediv, ast.FloorDiv: operator.floordiv,
       ast.Mod: operator.mod, ast.USub: operator.neg, ast.UAdd: operator.pos}
FNS = {k: getattr(math, k) for k in ("sqrt", "sin", "cos", "tan", "asin", "acos", "atan", "log", "log2", "log10", "exp", "floor", "ceil", "radians", "degrees")}
FNS.update(abs=abs, min=min, max=max, round=round)


def power(a, b):
    if abs(b) > 1000 or (a and abs(b) * math.log2(abs(a) + 1) > 10000): raise ValueError("too big")
    return a ** b


def work(n):
    if isinstance(n, ast.Expression): return work(n.body)
    if isinstance(n, ast.Constant) and type(n.value) in (int, float): return n.value
    if isinstance(n, ast.Name) and n.id in ("pi", "e"): return getattr(math, n.id)
    if isinstance(n, ast.UnaryOp) and type(n.op) in OPS: return OPS[type(n.op)](work(n.operand))
    if isinstance(n, ast.BinOp):
        a, b = work(n.left), work(n.right)
        return power(a, b) if isinstance(n.op, ast.Pow) else OPS[type(n.op)](a, b)
    if isinstance(n, ast.Call) and isinstance(n.func, ast.Name) and n.func.id in FNS and not n.keywords: return FNS[n.func.id](*map(work, n.args))
    raise ValueError("only numbers, + - * / // % **, pi, e and " + ", ".join(sorted(FNS)))


def sums(name, a):
    if name == "calculate":
        return str(work(ast.parse(str(a.get("sum", ""))[:500].replace("^", "**").strip(), mode="eval")))
    now = datetime.datetime.now().astimezone()
    if not a.get("date"): return now.strftime("%A %-d %B %Y, %H:%M %Z")
    day = datetime.date.fromisoformat(str(a["date"])); n = (day - now.date()).days
    return "%s is %s" % (day.strftime("%A %-d %B %Y"), "today" if not n else "%d days %s" % (abs(n), "from now" if n > 0 else "ago"))


CALC = Kit("Calculator", "Exact sums, the time, and days until a date", [
    fn("calculate", "Work out a sum exactly, like (1200*1.19)/12 or sqrt(2).", ["sum"], sum={"type": "string"}),
    fn("clock", "The date and time now. With a date, its weekday and how many days away it is.", date={"type": "string", "description": "YYYY-MM-DD"})], sums)


# ---- kept on the ship ----
DAYS = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
EVERY = {"daily": [0, 1, 2, 3, 4, 5, 6], "weekdays": [1, 2, 3, 4, 5], "weekends": [0, 6]}


def day(word):
    hits = [i for i, d in enumerate(DAYS) if len(word) > 2 and d.startswith(word.strip().lower())]
    if not hits: raise ValueError("no such day: " + word)
    return hits[0]


def when(a, now=None):
    """What the model said about time, as the ship wants it: a moment, or days and minutes."""
    now = now or datetime.datetime.now()
    if a.get("in_minutes"): return {"once": round((now.timestamp() + 60 * float(a["in_minutes"])) * 1000)}
    m = re.fullmatch(r"(\d{1,2}):(\d\d)", str(a.get("time") or "").strip())
    if not m or int(m[1]) > 23 or int(m[2]) > 59: raise ValueError("give a time like 08:00, or in_minutes")
    at, date, every = int(m[1]) * 60 + int(m[2]), str(a.get("date") or "").strip().lower(), str(a.get("repeat") or "").strip().lower()
    if every and every not in ("no", "none", "once"):
        return {"days": EVERY.get(every) or sorted({day(w) for w in re.split(r"[,\s]+", every) if w and w != "and"}), "at": at}
    then = now.replace(hour=at // 60, minute=at % 60, second=0, microsecond=0)
    if not date: then += datetime.timedelta(days=then <= now)
    elif date[0].isdigit(): then = datetime.datetime.combine(datetime.date.fromisoformat(date), then.time())
    elif date == "tomorrow": then += datetime.timedelta(days=1)
    elif date != "today":
        then += datetime.timedelta(days=(day(date) - (now.weekday() + 1) % 7) % 7)
        if then <= now: then += datetime.timedelta(days=7)
    if then <= now: raise ValueError("that moment is already over")
    return {"once": round(then.timestamp() * 1000)}


def told(p):
    then = datetime.datetime.fromtimestamp(p["next"] / 1000)
    days = p.get("days")
    often = "" if not days else ", then every day" if len(days) == 7 else ", then every " + ", ".join(DAYS[d].capitalize() for d in days)
    return "%d: %s (%s%s)" % (p["id"], p["text"], then.strftime("%A %-d %B %Y at %H:%M"), often)


def reminders(shown, act):
    def run(name, a):
        if name == "reminders": return "\n".join(told(p) for p in act({"do": "plans"})) or "none"
        if name == "cancel_reminder": return "Cancelled " + told(act({"do": "unplan", "id": int(a.get("number", 0))}))
        return "Set. Number " + told(act({"do": "plan", "text": str(a.get("text", "")), "ask": bool(a.get("task")), **when(a)}))
    return run


def memory(shown, act):
    def run(name, a):
        if name == "forget": return "Forgot: " + act({"do": "unnote", "id": int(a.get("number", 0))})["text"]
        return "Remembered: " + act({"do": "note", "text": str(a.get("fact", ""))})["text"]
    return run


def body(shown, act):
    return lambda name, a: act({"do": "move", "how": str(a.get("action", "")), "room": str(a.get("room", ""))})["done"]


BODY = Kit("Body", "Moves its body in Glurff when asked: follow, wait, go to a room", [
    fn("move", "Move your body in the Glurff. Call this whenever they ask, in any words, that you go, come, follow, stay or leave: saying that you will does nothing. Never call it unasked. follow: go along with whoever is asking. wait: stand still right here. go: walk to a room. wander: stroll about. leave: leave the Glurff. return: come back into it.", ["action"],
       action={"type": "string", "enum": ["follow", "wait", "go", "wander", "leave", "return"]},
       room={"type": "string", "description": "for go or wander: the name of a room, or: open area, or: room to room"})], bind=body)
REMIND = Kit("Reminders", "Reminders and scheduled tasks, set by asking for them in a DM", [
    fn("remind", "Set a reminder, or a task for you to do later, which arrives as a message. Say back when it will come.", ["text"],
       text={"type": "string", "description": "what to remind them of, or for a task what you must do then, complete in itself"},
       task={"type": "boolean", "description": "true if you must do or look up something then, like a report; false for a plain reminder"},
       in_minutes={"type": "number"}, time={"type": "string", "description": "HH:MM, 24 hours"},
       date={"type": "string", "description": "YYYY-MM-DD, a weekday, today or tomorrow. Leave out for the next time it's that hour"},
       repeat={"type": "string", "description": "daily, weekdays, weekends, or days like: monday, thursday"}),
    fn("reminders", "List the reminders and tasks that are set, with their numbers."),
    fn("cancel_reminder", "Cancel one by its number. Look it up first.", ["number"], number={"type": "integer"})], bind=reminders)
MEMORY = Kit("Memory", "Keeps what it's asked to remember, even after /new", [
    fn("remember", "Keep one fact for later chats. Only when they ask you to remember something.", ["fact"], fact={"type": "string", "description": "short, and clear on its own"}),
    fn("forget", "Drop a remembered fact by its number.", ["number"], number={"type": "integer"})], bind=memory)
WRITES = {"move", "play_game", "remind", "cancel_reminder", "remember", "forget"}


def zone():
    """This computer's offset from utc for the next year, as [{from, off}], off in minutes plus a day."""
    out, at = [], int(time.time() // 3600 * 3600) - 86400
    for h in range(0, 400 * 24):
        t = at + h * 3600; off = time.localtime(t).tm_gmtoff // 60 + 1440
        if not out or out[-1]["off"] != off: out.append({"from": t * 1000, "off": off})
    return out[:8]


# ---- pictures ----
def shrink(path):
    """What makes sips fit a picture in 1024 pixels: nothing if it already does, as it would be blown up."""
    if not shutil.which("sips"): return []
    out = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", path], capture_output=True, text=True, timeout=60).stdout
    sizes = [int(n) for n in re.findall(r"pixel(?:Width|Height): (\d+)", out)]
    return [] if sizes and max(sizes) <= 1024 else ["-Z", "1024"]

def turned(raw):
    """How many degrees a jpeg has to be turned clockwise to be upright, from its Exif note."""
    at = raw[:65536].find(b"Exif\0\0")
    if at < 0: return 0
    tiff = raw[at + 6:at + 65536]
    end = "little" if tiff[:2] == b"II" else "big"
    num = lambda i, n: int.from_bytes(tiff[i:i + n], end)
    first = num(4, 4)
    for i in range(first + 2, first + 2 + 12 * min(num(first, 2), 100), 12):
        if num(i, 2) == 0x112: return {3: 180, 6: 90, 8: 270}.get(num(i + 8, 2), 0)
    return 0

def picture(url):
    """A picture as a data address, small enough to be looked at in half a minute."""
    if not url.lower().startswith(("http://", "https://")): raise ValueError("not a web address")
    with OPEN.open(urllib.request.Request(url, headers={"user-agent": "Mozilla/5.0 (compatible; porter)"}), timeout=30) as r:
        raw = r.read(20_000_001)
    if len(raw) > 20_000_000: raise ValueError("it's too big")
    kind = "jpeg" if raw[:3] == b"\xff\xd8\xff" else "png" if raw[:8] == b"\x89PNG\r\n\x1a\n" else None
    known = kind or raw[:4] in (b"GIF8", b"RIFF") or raw[4:8] == b"ftyp"
    if not known: raise ValueError("not a kind of picture that can be read")
    with tempfile.TemporaryDirectory() as d:
        a, b = os.path.join(d, "a"), os.path.join(d, "b.jpg")
        with open(a, "wb") as f: f.write(raw)
        for cmd in (["sips", "-s", "format", "jpeg", *shrink(a), a, "--out", b], ["magick", a + "[0]", "-auto-orient", "-resize", "1024x1024>", b]):
            if not shutil.which(cmd[0]): continue
            subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
            if os.path.exists(b):
                with open(b, "rb") as f: raw = f.read()
                if cmd[0] == "sips" and turned(raw):   # sips leaves a phone's photo on its side, with a note saying so
                    subprocess.run(["sips", "-r", str(turned(raw)), b], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
                    with open(b, "rb") as f: raw = f.read().replace(b"Exif\0\0", b"None\0\0", 1)   # or it'd be turned twice
                kind = "jpeg"
                break
    if not kind: raise ValueError("this computer can't convert that kind of picture")
    return "data:image/%s;base64,%s" % (kind, base64.b64encode(raw).decode())


# ---- other people's tools ----
def own(folder, log):
    kits = []
    folder = os.path.expanduser(folder)
    for f in sorted(os.listdir(folder)) if os.path.isdir(folder) else []:
        if not f.endswith(".py") or f.startswith(("_", ".")): continue
        try:
            spec = importlib.util.spec_from_file_location("porter_kit_" + f[:-3], os.path.join(folder, f))
            m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
            kits.append(Kit(getattr(m, "NAME", f[:-3]), getattr(m, "ABOUT", ""), m.TOOLS, m.run, alerts=getattr(m, "alerts", None)))
        except Exception as e:
            log("couldn't load", f, repr(e))
    return kits


def mcp(model, wanted):
    """wanted: {"Grafana": ["grafana_query_prometheus", ...]}. Anything the server says can write is left out."""
    if not wanted: return []
    with urllib.request.urlopen(model + "/tools", timeout=5) as r:
        have = {t.get("tool"): t for t in json.loads(r.read())}

    def run(name, args):
        req = urllib.request.Request(model + "/tools", json.dumps({"tool": name, "params": args}).encode(), {"content-type": "application/json"})
        with urllib.request.urlopen(req, timeout=90) as r:
            got = json.loads(r.read())
        return got.get("plain_text_response", got)

    kits = []
    for kit, names in wanted.items():
        tools = [have[n]["definition"]["function"] for n in names if n in have and not (have[n].get("permissions") or {}).get("write")]
        if tools: kits.append(Kit(kit, ", ".join(t["name"] for t in tools), tools, run))
    return kits


class Box:
    """What there is to offer, looked at again now and then."""

    def __init__(self, conf, model, log):
        self.conf, self.model, self.log = conf, model, log
        self.fixed, self.server, self.next = [web(), CALC, REMIND, MEMORY, BODY] + porter_games.kits(fn, Kit) + own(conf.get("tools", "~/porter-tools"), log), [], 0

    def kits(self):
        if time.time() > self.next:
            self.next = time.time() + 300
            try: self.server = mcp(self.model, self.conf.get("mcp"))
            except Exception as e: self.server = []; self.log("no tools from the model's server:", e)
        seen, out = set(), []
        for k in self.fixed + self.server:
            if k.name not in seen: seen.add(k.name); out.append(k)
        return out

    def offer(self):
        return [{"name": k.name, "about": k.about} for k in self.kits()]


def watch(kits, tell, log, every=60):
    """Ask the kits what's wrong and tell the ship when that changes. It runs beside the answering, which can take minutes."""
    kits, now, sent, at = [k for k in kits if k.alerts], {}, None, 0
    def loop():
        nonlocal sent, at
        while True:
            for k in kits:
                try: now[k.name] = {"%s: %s" % (k.name, key): str(v) for key, v in k.alerts().items()}
                except Exception as e: log("couldn't check", k.name, repr(e))  # and keep what we knew
            all_ = {key: v for d in now.values() for key, v in d.items()}
            if len(now) == len(kits) and (sent != set(all_) or time.time() - at > 3600):
                try: tell(all_); sent, at = set(all_), time.time()
                except Exception as e: log("couldn't send alerts:", e)
            time.sleep(every)
    if kits: threading.Thread(target=loop, daemon=True).start()
    return bool(kits)


def short(result):
    t = result if isinstance(result, str) else json.dumps(result, ensure_ascii=False)
    return t if len(t) <= MOST else t[:MOST] + "\n[cut off here, %d characters in all]" % len(t)
