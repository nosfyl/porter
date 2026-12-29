"""The tools Porter's worker can give the model, in kits that are switched on and off in the app.

Built in: Web (search needs `pip install ddgs`, reading pages doesn't) and Calculator (sums, dates, the time).
Your own: every .py file in the "tools" folder named in porter.json is a kit:

  NAME = "Lights"; ABOUT = "Turns the desk lamp on and off"      # both optional
  TOOLS = [{"name": "lamp", "description": "...", "parameters": {<json schema>}}]
  def run(name, args): return "text, or anything json can hold"

MCP tools of a llama-server (--mcp-servers-config): the ones listed under "mcp" in porter.json.
"""
import ast, datetime, html.parser, http.client, importlib.util, ipaddress, json, math, operator, os, re, socket, sys, time
import urllib.error, urllib.parse, urllib.request

PAGE, MOST = 3500, 6000  # characters of a page at a time, and of any answer: small models read slowly
URL = re.compile(r"https?://[^\s<>\"'\])]+")


def fn(name, description, need=(), /, **props):
    return {"name": name, "description": description,
            "parameters": {"type": "object", "properties": props, "required": list(need)}}


class Kit:
    def __init__(self, name, about, tools, run):
        self.name, self.about, self.tools, self.run = name[:40], about[:200], tools, run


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
    return Kit("Web", "Searches the web and reads public pages" if len(tools) > 1 else "Reads public pages it's given", tools, None)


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


# ---- other people's tools ----
def own(folder, log):
    kits = []
    folder = os.path.expanduser(folder)
    for f in sorted(os.listdir(folder)) if os.path.isdir(folder) else []:
        if not f.endswith(".py") or f.startswith(("_", ".")): continue
        try:
            spec = importlib.util.spec_from_file_location("porter_kit_" + f[:-3], os.path.join(folder, f))
            m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
            kits.append(Kit(getattr(m, "NAME", f[:-3]), getattr(m, "ABOUT", ""), m.TOOLS, m.run))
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
        self.fixed, self.server, self.next = [web(), CALC] + own(conf.get("tools", "~/porter-tools"), log), [], 0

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


def short(result):
    t = result if isinstance(result, str) else json.dumps(result, ensure_ascii=False)
    return t if len(t) <= MOST else t[:MOST] + "\n[cut off here, %d characters in all]" % len(t)
