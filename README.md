# Porter

Lets the ships you choose talk to your own language model in Tlon messages.

- `desk/`: the Urbit app. It follows your ship's direct messages, ignores anyone who isn't on the list, and serves its settings page at `/apps/porter`.
- `worker/porter_worker.py`: runs beside the model (any OpenAI-compatible server, Python 3.9+, nothing to install). It only connects outwards, so the model is never reachable from the internet.

The worker reads `~/.config/porter.json` (`chmod 600`):

    {"ship": "https://your-ship.example.com", "key": "from Create key", "model": "http://127.0.0.1:8000"}

Send `/new` to start a chat over. In group channels it answers only when a ship on the list mentions it, and each channel has its own memory. Group chats (DMs with several people) are ignored. What was said is remembered on the ship until you press Forget chat; the log only keeps who, when and how long.
