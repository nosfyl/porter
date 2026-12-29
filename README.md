# Porter

Lets the ships you choose talk to your own language model in Tlon messages.

- `desk/`: the Urbit app. It follows your ship's direct messages, ignores anyone who isn't on the list, and serves its settings page at `/apps/porter`.
- `worker/`: `porter_worker.py` and `porter_tools.py`, which run beside the model (any OpenAI-compatible server, Python 3.9+, nothing to install). It only connects outwards, so the model is never reachable from the internet.

The worker reads `~/.config/porter.json` (`chmod 600`):

    {"ship": "https://your-ship.example.com", "key": "from Create key", "model": "http://127.0.0.1:8000"}

## Tools and skills

The app lists the tools the worker has. Each is off until you switch it on, for direct messages only or for channels too. The ship tells the worker which ones a question may use, and the worker gives the model no others.

- **Web**: searches (needs `pip install ddgs`) and reads pages. It can't open anything on your own network, and it only opens addresses that came from someone's message, your instructions, a search or a page.
- **Calculator**: exact sums, the time, days until a date.
- **Your own**: put a `.py` file in `~/porter-tools` (or the folder named by `"tools"` in the settings) and restart the worker. `worker/porter_tools.py` shows what goes in it. It runs with the worker's full rights.
- **MCP**: tools of a llama-server started with `--mcp-servers-config`. List the ones you want: `"mcp": {"Grafana": ["grafana_query_prometheus"]}`. Any that can write are left out.

Skills are instructions you write in the app, with a line on when to use them. The model reads one when it fits, or you can ask for it by name: `/standup what I did today`.

Send `/new` to start a chat over. In group channels it answers only when a ship on the list mentions it, and each channel has its own memory. Group chats (DMs with several people) are ignored. What was said is remembered on the ship until you press Forget chat; the log only keeps who, when, how long and which tools.
