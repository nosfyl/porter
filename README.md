# Porter

Lets the ships you choose talk to your own language model in Tlon and Noltbook messages. Glurff keeps its chat and direct messages in Noltbook, so it answers there too.

- `desk/`: the Urbit app. It follows your ship's direct messages, ignores anyone who isn't on the list, and serves its settings page at `/apps/porter`.
- `worker/`: `porter_worker.py`, `porter_tools.py` and `porter_games.py`, which run beside the model (any OpenAI-compatible server, Python 3.9+, nothing to install). It only connects outwards, so the model is never reachable from the internet.

The worker reads `~/.config/porter.json` (`chmod 600`):

    {"ship": "https://your-ship.example.com", "key": "from Create key", "model": "http://127.0.0.1:8000"}

## Tools and skills

The app lists the tools the worker has. Each is off until you switch it on, for direct messages only or for channels too. The ship tells the worker which ones a question may use, and the worker gives the model no others.

- **Web**: searches (needs `pip install ddgs`) and reads pages. It can't open anything on your own network, and it only opens addresses that came from someone's message, your instructions, a search or a page.
- **Calculator**: exact sums, the time, days until a date.
- **Reminders**: ask for them in a DM ("remind me Friday at 9 to call the plumber", "every weekday at 8 tell me the weather"). A reminder is sent by the ship itself, so it arrives even if the model is off. You can also make, change and delete them in the app. Times are in the time zone of the worker's computer.
- **Memory**: keeps what you ask it to remember, even after `/new`. What's remembered in a DM is only used with that ship, and what's remembered in a channel only there. The app shows it all, and there you can also add something for every DM.
- **Your own**: put a `.py` file in `~/porter-tools` (or the folder named by `"tools"` in the settings) and restart the worker. `worker/porter_tools.py` shows what goes in it. It runs with the worker's full rights.
- **MCP**: tools of a llama-server started with `--mcp-servers-config`. List the ones you want: `"mcp": {"Grafana": ["grafana_query_prometheus"]}`. Any that can write are left out.

Skills are instructions you write in the app, with a line on when to use them. The model reads one when it fits, or you can ask for it by name: `/standup what I did today`.

## Noltbook and Glurff

If Noltbook is installed on the ship, there's nothing to set up. It answers direct messages, and in shared notes (a Glurff's main chat is one) it answers a ship on the list that names it: `@~sampel-palnet`, or for a moon just the first part of its name. A direct message in Noltbook and one in Tlon are the same chat, with one memory. Answers are plain text there, waiting messages get no ⏳, pictures aren't read, and reminders arrive in Tlon. What's said in a Glurff's rooms isn't kept by Noltbook, so it can't hear that. If a ship was far behind on a busy note, it may miss a mention from that time.

### A body

`body/porter_body.mjs` (Node 22+ and Chrome, on any computer that stays on) opens a Glurff in a hidden browser, logged in as the ship, and moves it about. Porter's page then says where it goes (the open area, any room, or room to room, moving on every 20 to 30 minutes; `"rove": [20, 30]` in conf.json changes that), whether it wanders, stands still or follows (the nearest ship on the list, or one you pick), and how far it strolls. "Send home" takes it out of the Glurff. It turns to whoever Porter is answering. In a room it hears the room's chat and answers there when mentioned; each room has its own memory. With each question the model is told which room it's in, who's around and what's in the room. Ships on the list can also steer it by asking: "follow me", "wait here", "wander", "go to the ... room", "go room to room", "go home" and "come back" are obeyed at once without the model, and anything put less plainly goes to the model's Body tool, which can be switched off in the app like the others. In the open area it keeps more than two tiles from everyone, because closer than that Glurff starts a voice call; going into a room may join that room's call. If you open Glurff as the same ship yourself, it leaves for ten minutes. The ship has to be a member of that Glurff. It needs `~/.config/porter-body/conf.json`, `{"ship": "https://your-ship.example.com", "glurff": "~host"}`, and the ship's `+code` in `~/.config/porter-body/code` (`chmod 600`): that's a full login, so keep it to a computer you trust.

Pictures sent with a message are shown to the model if it can see (a llama-server with `--mmproj`). They're shrunk first with `sips` (macOS) or ImageMagick, if there is one.

## Games

If [Gambit](https://github.com/nosfyl/gambit) is installed on the ship, it can play chess, checkers, Connect Four and Reversi there with the ships on the list. Choose Easy, Medium or Hard under Games in the app; Off, as it starts out, leaves every game to you. It accepts their challenges and rematches, says so in a DM, and takes a draw when it's losing. "Play me at checkers" makes it challenge them. Conversations go before games, so a move can take a while when it's busy.

`worker/games/play.mjs` looks a few moves ahead with Gambit's own rules and drops the blunders, and the model picks from the good moves that are left. If the model fails, the best of them is played. It needs Node on the worker's computer, and `worker/porter_games.py` and the `worker/games` folder beside the worker. `worker/games/sync.sh` copies the rules from Gambit after they change; `worker/games/test.mjs` tests the look-ahead and `ships.mjs` plays between two fake ships.

## Alerts

A tool file of your own can say what's wrong right now, with `def alerts(): return {"disk": "The disk is nearly full"}`. It's asked every minute, without the model. Choose in the app which ship gets a message when something starts or stops being wrong. The same ship hears when nothing has come from the model's computer for 20 minutes.

Answers that used the web can't set reminders or save memories, because a page could have asked for it.

Send `/new` to start a chat over, and `/stop` to call off what you asked in it. A message that has to wait gets ⏳, and 👀 once it's being answered. In group channels it answers only when a ship on the list mentions it, and each channel has its own memory. Group chats (DMs with several people) are ignored. What was said is remembered on the ship until you press Forget chat; the log only keeps who, when, how long and which tools. Reminders and memories are kept until you delete them.
