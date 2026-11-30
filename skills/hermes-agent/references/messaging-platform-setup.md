# Messaging platform setup for a profile

Use when connecting a Hermes profile to a chat platform. Official index: `https://hermes-agent.nousresearch.com/docs/llms.txt`; per-platform pages live under `/user-guide/messaging/<platform>`. Rendered pages may extract as a truncated head/tail — before writing a procedure from them, fetch the complete source Markdown at `https://raw.githubusercontent.com/NousResearch/hermes-agent/main/website/docs/user-guide/messaging/<platform>.md`.

## Preflight (before asking for or writing any secret)

1. Check the server and its policy unauthenticated. Mattermost exposes `GET <server>/api/v4/config/client`; if `EnableBotAccountCreation` is false, creating a bot needs a System Admin (System Console → Integrations → Bot Accounts). Stop there and tell the user instead of hunting for admin credentials.
2. Check the target profile's `.env` for existing `MATTERMOST_*` entries and call `browser_vault action=list`. With no token and no saved login, never invent values: ask the user to supply them, or drive login with `browser_vault save_login` (masked prompt). Never type or echo a token/password yourself.
3. In a multiplex gateway (`gateway.multiplex_profiles: true`), platform credentials are per profile: write to `$HERMES_HOME/profiles/<profile>/.env` (here `/opt/data/profiles/<profile>/.env`), never the shared `.env`. Copying a shared `.env` into a new profile can duplicate another profile's platform token and park the new adapter.

## Mattermost recipe

1. Admin enables bot accounts (preflight step 1).
2. `☰ → Integrations → Bot Accounts → Add Bot Account`: username (dots allowed, e.g. `kc4.0`), display name, role `Member`. The token appears exactly once at creation — copy it then; regenerate from bot settings if lost.
3. Add the bot as a member of each channel where it should answer; DMs work without this.
4. Validate the token and collect two IDs. `GET <server>/api/v4/users/me` **with the bot token** returns the **bot's** `id` and `is_bot: true` — use that to confirm the token and get the bot ID, never as the allowed user. For the **allowed user ID** (26 chars, not `@username`), use a logged-in browser at `<server>/api/v4/users/me`, or — when no browser session exists — the bot token itself: `GET <server>/api/v4/users?per_page=200` (or `POST /api/v4/users/search` with `{"term":"..."}`) lists users with their IDs; pick the human account, not a bot. `GET <server>/api/v4/users/<uid>/teams` with a bot token returns 403 — do not rely on it to discover teams.
5. Write secrets into the profile `.env` (never `hermes config set`):
   ```
   MATTERMOST_URL=https://<server>
   MATTERMOST_TOKEN=<bot token>
   MATTERMOST_ALLOWED_USERS=<user id>[,<second id>]
   # optional: MATTERMOST_REPLY_MODE=thread
   # optional: MATTERMOST_REQUIRE_MENTION=false
   # optional: MATTERMOST_FREE_RESPONSE_CHANNELS=<channel ids>
   ```
   `MATTERMOST_ALLOWED_USERS` is mandatory: with no allowed users the gateway denies everyone. Channels need `@<bot>` by default; DMs do not.
6. **Verify before restarting.** A multiplex gateway re-scans a profile automatically after its `.env` changes: check `$HERMES_HOME/logs/gateway.log` for `✓ mattermost connected (profile: <profile>)` and `[MULTIPLEX] Re-scanned profile '<profile>' after config/.env change (1 adapter(s) connected)`. Do not spawn a second `hermes gateway run --replace` just to apply credentials — it does not replace an already-running manual gateway and leaves a stray process. Only restart if the log shows no re-scan after a short wait; when the gateway is a manually-run process, stop its PID and relaunch under tmux/screen (`hermes gateway restart` is for installed services).

## Reaching a bot that has no team

A newly created bot can have zero teams (`GET <server>/api/v4/teams` with its token returns `[]`). DMs still work once a direct channel exists: `POST <server>/api/v4/channels/direct` with body `[<bot_id>, <user_id>]` (ids from step 4), then `POST <server>/api/v4/posts` with `{"channel_id":<dm_id>,"message":"..."}` to prove the token can post. Only the human user needs to send a reply to prove two-way flow. Channel/team use still requires adding the bot to the team and channel — a Member-role bot token cannot add itself, so that part needs an admin.

## Pitfalls

- A bot username need not match the profile name (e.g. a profile named `labelbot` could have a bot username `ticker`). Report the actual username from `/users/me` and do not rename it without asking.
- Mattermost's SPA can sit on a blank loading spinner for tens of seconds and then show a "View in Desktop App / View in Browser" interstitial. Poll `document.body.innerText` and choose *View in Browser*; don't conclude the page is broken on the first empty read.
- Keep credentials out of chat and tool output: write them into `.env`, verify with variable **names** only (grep `^[A-Z0-9_]*MATTER...=`), never by printing values. When the user pastes a token into chat, use it directly in the write, then never repeat it in the report.
- When blocked on admin rights or a missing token, still hand over the exact remaining commands (preflight → create bot → user ID → `.env` → verify adapter). A question alone leaves the user unable to finish the step that needs their session.
- For this user, write the handover/report in Vietnamese; keep commands and env keys unchanged.
