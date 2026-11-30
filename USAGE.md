# USAGE — Everyday Use (for users)

This is the guide for users, to be read after installation has been completed per `INSTALL.md`.
Quick syntax: every bot is a **Mattermost bot user** run by Hermes; the coding/execution is done
by **OpenCode**; working sessions can be viewed in the OpenCode UI (`http://localhost:4096`).

## 1. Create a Mattermost bot and get a token

Log in to `http://localhost:8065` with an admin account → `System Console → Integrations → Bot Accounts
→ Add Bot Account`:
- Set a username and display name (e.g. `bot-duan-a`).
- Enable **Generate a token** and **copy the token immediately** — it is shown only once.
- The token is a secret: never paste it into a shared channel; hand it directly to the agent (or fill it into `.env`).

## 2. Wire the Hermes bot to the Mattermost bot

Give the token to the agent and ask it: *"wire this bot to Hermes"*.
The agent follows the `mattermost-bot-setup` skill (validate the token → write the `.env` profile → create a DM → verify the
gateway reports `✓ mattermost connected`). When it is done, the bot shows as `online` in Mattermost, and you can DM it.

> Prefer to do it yourself without the agent: the steps are in
> `volumes/hermes/agent/skills/mattermost-bot-setup/SKILL.md` — you need a terminal inside the container
> (`docker exec -it hermes-webui bash`).

## 3. Create a channel and add the bot to it

1. Create a channel in a team (public or private) like any regular channel.
2. Invite the bot: `Add members` → pick the bot's username (private channels require the channel admin/owner).

## 4. Start working

- **DM**: open a Direct Message with the bot, send a task → the bot replies right away.
- **In a channel**: by default the bot **listens to every message** in channels it is a member of and replies without
  needing an @mention (convenient, but it can get noisy). If you want the bot to reply only when called: ask the agent
  to set `MATTERMOST_REQUIRE_MENTION=true` in the bot profile's `.env`, then run `hermes gateway restart --detach -y`
  (only needed for the default profile; profiles with their own `.env` are reloaded automatically by the gateway).
  To turn it back on: leave it empty/false.
- Hand over a task → the bot delegates it to OpenCode → open `http://localhost:4096` to watch the session run live.

## 5. Operations tips

| Task | How |
|---|---|
| A bot dedicated to one project | Ask the agent: *"create a bot for project X"* — the agent runs the `project-bot` skill (its own profile, its own workspace, its own SOUL) |
| Back up | Copy (archive) the data directory chosen at install time — by default `volumes/` inside the bundle |
| New key/API | Add the variable to `volumes/hermes/agent/.env` → `docker exec hermes-webui hermes gateway restart --detach -y` |
| Upgrade | `docker compose pull` (mattermost/postgres) + rebuild hermes (`docker compose build hermes`) then `docker compose up -d` |
| Stop / restart | `docker compose down` / `docker compose up -d` — data is preserved in the volumes directory |
| Wipe everything | Delete the volumes directory — all data is lost; think it through first |

## 6. Notes

- All ports bind to `127.0.0.1` — only the machine running the bundle can access them. To let others access it over
  the network: set up a reverse proxy/TLS yourself, then change `MM_SITEURL` in `.env` to match the domain (afterwards
  run `docker compose up -d`).
- Tokens/passwords live in `volumes/` and `.env` — never share these two.
