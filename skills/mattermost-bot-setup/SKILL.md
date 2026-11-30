---
name: mattermost-bot-setup
description: "Docker deploy ops: Mattermost bot, env, restart, timezone."
version: 2.0.0
author: Hermes Agent
license: MIT
metadata:
  hermes:
    tags: [mattermost, gateway, bots, messaging]
---

# Adding a Hermes bot to Mattermost (the bundle's self-hosted server)

The Mattermost server runs in the same compose stack as Hermes: from inside the hermes container, the URL is
`http://mattermost:8065` (not localhost or the public domain). Bot account creation is already
enabled in the compose (`MM_SERVICESETTINGS_ENABLEBOTACCOUNTCREATION=true`).

## When to Use
- User provides a new Mattermost bot token / asks to add a bot to Mattermost → complete all 4 steps of the procedure below.
- A Mattermost bot "won't reconnect" after an env change → check the Restart rule section before concluding there is a fault.
- Not for other platforms (Telegram/Discord) — their env procedures differ.

## Procedure for adding a new bot
1. **Validate the token**: `GET /api/v4/users/me` with Bearer auth (via `http://mattermost:8065`) → it must return
   `is_bot: true` + an id. Never print the token in chat or reports.
2. **Write the env into `.env`** — for a dedicated bot profile use `/opt/data/profiles/<name>/.env`, for the shared chat bot use
   `/opt/data/.env`. Variables: `MATTERMOST_URL=http://mattermost:8065`, `MATTERMOST_TOKEN`,
   `MATTERMOST_ALLOWED_USERS` (user IDs of the people allowed to talk to the bot — obtain via
   `/api/v4/users?per_page=200` or System Console → Users), `MATTERMOST_REPLY_MODE=thread`,
   `MATTERMOST_HOME_CHANNEL` (step 3). If the profile's `.env` was copied from `/opt/data/.env`, it may already carry a
   `# Mattermost (bot profile default)` block — use `grep -n 'MATTERMOST'` to locate it, **delete the entire old block**,
   and only then append the new block: if two tokens live in one `.env`, load order decides which variable wins, and the bot
   can connect under the wrong account without any error. At the end of this step there must be exactly 1 line matching `^MATTERMOST_TOKEN=`.
3. **Create a DM channel** + post one test message (`POST /api/v4/posts`) to verify the token + channel:
   `POST /api/v4/channels/direct` with body `[bot_id, user_id]` — the bot does NOT need to belong to a team to DM;
   but to be used in a regular channel, the bot must be added to the team/channel by an admin (the bot's Member
   token cannot do this itself). Then set the home channel: env `MATTERMOST_HOME_CHANNEL=<dm_channel_id>` +
   `MATTERMOST_HOME_CHANNEL_THREAD_ID=` (leave empty), and the mirror config —
   `hermes -p <name> config set platforms.mattermost.home_channel.platform mattermost` then
   `chat_id`/`name` (= the channel id) and `user_id` (= the owner's user id).
4. **Verify the gateway**: `grep -i mattermost /opt/data/logs/gateway.log` must show
   `✓ mattermost connected (profile: <name>)` — this is the authoritative line. DO NOT conclude the adapter dropped based on
   the later `[MULTIPLEX] Re-scanned profile ... (0 adapter(s) connected)` lines: the number is the count of adapters
   **restarted in that re-scan**, 0 = the existing adapters kept their connections.
   - **Decide connectivity via the status API, do not guess from logs:**
     `POST /api/v4/users/status/ids` with an array of user ids (callable with the bot token) → `"status": "online"` =
     the websocket is alive; `GET /api/v4/users/status/<id>` may return 404 depending on server version. If the bot is
     connected but idle shows `away` with a recent `last_activity_at` — that is normal, not a lost connection.
   - `ERROR ... Failed to start adapters for profile '<name>'` + `KeyError: 'chat_id'` right after a burst of
     `config set platforms.mattermost.home_channel.*` = a race — reconcile reads the config file while
     `config set` is writing keys one by one. If the config on disk is valid, an already-connected adapter survives this
     error: re-check the YAML and confirm with the status API, do not restart the gateway in haste.
   - In scripts looping the API over token/id pairs: the bash variable `UID` is readonly — name the variable something else.

## Restart rule (important)
- Profile with its own `.env`: the gateway multiplex **re-scans automatically** right after the `.env` is edited, no restart needed.
- **Do not churn the `.env` to force adapters to reconnect** (touch, edit a comment, toggle a value): the re-scan only restarts
  an adapter when the **connection spec** actually changes; message-gating variables like `MATTERMOST_REQUIRE_MENTION` are
  per-message checks and are not part of the connection spec — toggling one only produces a re-scan line `0 adapter(s)` and the
  adapter stays as it is. Connected adapters survive every re-scan; verify with the status API (step 4) instead of guessing from logs.
- **Default** profile (env in the global `/opt/data/.env`): changes are NOT loaded by the adapter automatically — you must run
  `hermes gateway restart --detach -y`. Consequence: any running cron/agent is interrupted after a 30s drain —
  check `hermes -p <profile> cron list` after the restart and re-run interrupted jobs.
- Cron delivering `origin` from a profile without a webui session → warning `unknown platform 'webui'`; the report
  is still saved to `profiles/<p>/cron/output/<job>/<ts>.md`, nothing is lost. Fix if the user wants it:
  `hermes -p <p> cron edit <id> --deliver mattermost:<dm_channel_id>`.

## Auto-reply without mention (trigger mechanism)

**Bundle default: `MATTERMOST_REQUIRE_MENTION=false`** — in channels where the bot is a member, the bot **hears EVERY
message** and replies without needing an @mention (DMs are always replied to). Convenient for chat; the downside is noise.
If unwanted → turn it off: set `MATTERMOST_REQUIRE_MENTION=true` in the profile's `.env` (the bot only replies when
@mentioned). Mentions are always stripped from the text before processing. Gating by `MATTERMOST_ALLOWED_USERS` still applies
(the sender must be in the allowed list). The default session is split per user in shared channels.

- Limit auto-reply per channel instead of disabling it entirely: `MATTERMOST_FREE_RESPONSE_CHANNELS=<id1>,<id2>` —
  in these channels the bot answers every message even when require_mention=true. Channel ID: Mattermost UI →
  channel header → View Info.
- Reminder of the restart rule: profile with its own `.env` → the gateway re-scans automatically; the default profile requires
  `hermes gateway restart --detach -y`. Message-gating variables are not part of the connection spec — toggling one
  does not change the behavior of already-connected adapters by itself (see Restart rule).

## Changing the container's system time (timezone)
- The container runs as user `hermes` (uid 10000, no sudo) — `/etc/localtime` CANNOT be edited. The correct way:
  `TZ` is already present in `docker-compose.yml` — change the value in the host's `.env` and then
  `docker compose up -d` (recreate the container), plus add `export TZ=...` to `~/.bashrc` and `~/.profile`.
  Gateway/timestamps only change after the container is recreated — apply the restart rule: the bot is offline for ~1 minute.

## Pitfalls
- `/api/v4/users/me` with a bot token returns the BOT's ID, not the user's — get the user ID via
  `/api/v4/users?per_page=200` or `/api/v4/users/search`.
- A bot token can only read the user list, not other users' teams (403); `/api/v4/teams/search` returns empty
  if the bot does not belong to any team.
- A bot token is 26 characters; if the API rejects bot creation, re-check `EnableBotAccountCreation` (already
  enabled in this bundle's compose).
- `hermes cron run <id>` blocks until the job finishes (a few minutes) — run it in the background and check results afterwards, do not wait on the command.
