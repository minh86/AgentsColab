# INSTALL — Mattermost + Hermes + OpenCode (shared bundle)

This guide is written for an **AI agent performing the installation**. Read this entire file first, then follow the steps in order 1 → 9.
Each step has commands plus verification criteria (✓ CHECK). **Only ask the user at places marked `❓ HỎI USER`** — each question comes with a suggested default, presented so the user just picks "default" and setup proceeds. Do not ask any extra questions beyond the list.

General rules for the agent:
- Run every command from the bundle directory (the folder containing this file).
- Do not copy any data from the old machine into the bundle (volumes must be clean).
- If a step fails, resolve it within that step; do not skip it and move on.

---

## Step 1 — Ask the user before installing (only here)

Ask one question at a time, each with a suggested default. Record the answers to use in later steps.
**Question 3 is a hard gate: without a clear answer about the persistent data location, STOP — do NOT run any install commands (Step 5 onward).** If the user skips the question, ask again; do not silently apply a default on the first ask.

1. **OpenCode Go API key (`OPENCODE_GO_API_KEY`)** — main model used by the bot (`opencode-go/glm-5.3-flash`).
   - Without a key it still runs **free (demo)** via two paths:
     - **Hermes chat**: register a Nous account (free) and use a free model on it — procedure in Step 8.5.
     - **OpenCode (task execution)**: by default it uses the free models of the Zen catalog on its own (quota limited per device/IP) — no configuration needed.
   - A key can be added later — see Step 8.
2. **Other API keys (OpenRouter / Anthropic / OpenAI...)** — not required.
   - Default: skip; add after installation if wanted (Step 8).
   - Only accept a key if the user brings it up proactively. Do not probe provider by provider.
3. **Persistent volume location** — long-lived data (postgres DB, Mattermost files, Hermes state, sessions...). **CRITICAL — an answer is mandatory; do not install without it.**
   - Default (recommended): `./volumes` inside the bundle directory — easy to back up, deleting the bundle deletes everything.
   - If the user wants a different location (a separate data drive, e.g. `D:\docker_data\mm-hermes`): accept an **absolute path** and use it in place of the `./volumes` prefix in Step 5. Note the folder must be empty or newly created.
   - After the user answers, restate: all long-lived data will live at this location — backup/deletion affects the whole system; confirm once more before proceeding.
4. **Project directory for the bot to work in** — where the bot + OpenCode operate on code/files.
   - Default (recommended): `./workspace` in the bundle → mounted as `/workspace` in the container.
   - If the user has an existing project folder: accept an absolute path → mount it at `/projects`, and the bot works inside `/projects/<project-name>` (see Step 5).
5. **NVIDIA GPU** — this bundle **does not need a GPU** (agents run models via cloud APIs, not local models).
   - Default: no GPU.
   - Enable only if the user asks: add `-f docker-compose.gpu.yml` after `docker-compose.yml` to every compose command in Step 6.

**Do not ask** (the agent decides by default): ports (8065 / 9119 / 4096, bound to `127.0.0.1`), passwords (generated in Step 4), timezone (`Asia/Ho_Chi_Minh`, change in `.env` if the user says so), container names.

---

## Step 2 — Check the environment

```bash
docker --version          # >= 24
docker compose version    # must be v2
docker ps                 # daemon is running, no permission errors
```

✓ CHECK: all three commands succeed. On Windows: Docker Desktop must be open (WSL2 backend). The machine must have internet to pull images the first time (`mattermost/mattermost-enterprise-edition`, `nousresearch/hermes-agent`, `postgres:16-alpine`).

## Step 3 — Check the bundle files

The bundle directory must contain:

```
docker-compose.yml   docker-compose.gpu.yml   Dockerfile
.env.example         skills/{opencode,project-bot,mattermost-bot-setup}/
```

✓ CHECK: `docker compose config` reports no YAML errors (.env not needed yet; use `--no-interpolate` if variable errors occur).

## Step 4 — Create `.env`

```bash
cp .env.example .env
```

The agent fills this in itself, without asking the user:
- **Password**: generate one random 24-character string (e.g. `openssl rand -base64 24` in bash, or the agent's own generator), and put it into all three variables `POSTGRES_PASSWORD`, `HERMES_WEBUI_PASSWORD`, `OPENCODE_SERVER_PASSWORD` (and `OPENCODE_PASSWORD` = the same value — this is the client password of the OpenCode server). Since everything binds to 127.0.0.1, one shared password string is secure enough for a personal install.
- `OPENCODE_GO_API_KEY`: fill in if the user provided one in Step 1.1, otherwise leave empty.
- `MM_SITEURL`: keep `http://localhost:8065` unless the user says it will be accessed via a different domain.

✓ CHECK: `docker compose config` no longer reports variable errors, and no `changeme` string remains in the output.

## Step 5 — Prepare volumes + skills + project folder

Let the prefix `VOL` = `./volumes` (default) or the path the user chose in Step 1.3.

```bash
mkdir -p "$VOL/postgres" "$VOL/mattermost/data" "$VOL/mattermost/logs" "$VOL/mattermost/config" \
         "$VOL/hermes/agent" "$VOL/hermes/data" "$VOL/hermes/workspace"
cp -r skills/. "$VOL/hermes/agent/skills/"        # bash
# PowerShell: Copy-Item -Recurse -Force skills\* "$VOL\hermes\agent\skills\"
```

If the user chose a separate project folder (Step 1.4): open `docker-compose.yml` and change the last volume line of the `hermes` service from `./workspace:/workspace` to `"<path>:/projects"` (this directory must NOT be the same as `VOL`). If using the default, change nothing.

✓ CHECK: `$VOL/hermes/agent/skills/mattermost-bot-setup/SKILL.md` exists. `$VOL` must be **free of old data** (no `.env`, `auth.json`, `state.db`... — if any exist, the wrong folder was mounted → stop and ask the user to confirm before using it).

## Step 6 — Start up

```bash
docker compose up -d          # with GPU: docker compose -f docker-compose.yml -f docker-compose.gpu.yml up -d
docker compose ps
```

✓ CHECK (the first run takes 1–3 minutes: postgres migrates + mattermost waits for healthy):
- `postgres` status `healthy`
- `mattermost` `running` — `docker compose logs mattermost | grep -i "listening"` shows the line listening on 8065
- `hermes` (or `hermes-webui`) `running`

If a port is busy → change the published port in `.env` and run `docker compose up -d` again.

## Step 7 — Mattermost: admin + foundation for the bot

1. Tell the user to open `http://localhost:8065` and register the **first account** (it becomes the System Admin) — or guide the user through it; the agent must not register on their behalf because the user must set their own email/password.
2. Already enabled in compose: `MM_SERVICESETTINGS_ENABLEBOTACCOUNTCREATION=true` — no System Console changes needed.

✓ CHECK: the user can log in and see the default team/channel.

## Step 8 — Hermes + OpenCode: verify and add keys

1. Hermes WebUI: `http://localhost:9119`, password = `HERMES_WEBUI_PASSWORD` in `.env` (give it to the user when the user needs to log in; do not post the password anywhere public).
2. OpenCode server: `http://localhost:4096` (web UI to watch the bot's sessions).
3. API keys live in `$VOL/hermes/agent/.env`:
   - Already filled in Step 4 → just verify: `grep OPENCODE_GO_API_KEY "$VOL/hermes/agent/.env"` has a value.
   - Not present, adding later: append the line `OPENCODE_GO_API_KEY=...` to that file, then restart the gateway:
     `docker exec hermes-webui hermes gateway restart --detach -y` (tell the user: bots go offline for ~1 minute, running cron jobs get interrupted — see the skill `mattermost-bot-setup`, Restart rule).
4. Adding other keys (OpenRouter...): same file, the corresponding env variable of that provider.
5. **No keys at all → free (demo) via a Nous account:**
   a. The agent runs the following command **in the background** (it waits for the user to approve, so do not run it in the foreground):
      `docker exec hermes-webui hermes auth add nous` — the command prints a **login link + device code**;
      the agent takes the link (including the code if any) and sends it to the user. The user opens the link,
      **registers/logs into a Nous account (free)**, and approves — the background command then finishes successfully on its own.
      Verify: `docker exec hermes-webui hermes auth` shows the provider `nous`.
   b. **Search for free models for the user to choose** (list the models available on the `nous` provider, prioritizing ones marked free/demo), ask the user to pick one → set it as the default model for Hermes:
      ```bash
      docker exec hermes-webui hermes config set model.provider nous
      docker exec hermes-webui hermes config set model.default <chosen-model-id>     # bare id, NO nous/ prefix
      docker exec hermes-webui hermes config set model.model <chosen-model-id>
      ```
      Verify: `docker exec hermes-webui hermes doctor` is clean + one smoke chat message in the WebUI on 9119.
   c. **Advise the user: pick ONE FIXED model for long-term use so behavior stays stable** — results drift between sessions if the model keeps changing; to change later, redo exactly the same set of 3 commands above (remember the bare id) and smoke-test again. You can add a fallback chain (`hermes fallback add <provider/model>`), but the default model must still stay fixed.
   d. **OpenCode (no API key): by default it runs the free models of the Zen catalog on its own** — no configuration needed; once an OpenCode Go key is added (item 3 above), OpenCode dispatch uses `opencode-go/*`.

✓ CHECK: the WebUI on 9119 can be logged into; the page on 4096 opens.

## Step 9 — First bot (user creates the bot, agent connects Hermes to it)

Standard flow: **the user creates the bot on Mattermost and gets a token → hands the token to the agent → the agent connects Hermes to the bot.**

1. Tell the user (now the System Admin from Step 7) to do this themselves in the Mattermost UI:
   `System Console → Integrations → Bot Accounts → Add Bot Account`, set the username/display name,
   enable "Generate a token" and **copy the token immediately** (it is shown only once).
2. The user hands the token to the agent (do not paste the token anywhere public). The agent follows the
   `mattermost-bot-setup` skill exactly (`$VOL/hermes/agent/skills/`): validate the token → write the `.env` profile →
   create a DM + a test message → verify the gateway log shows `✓ mattermost connected` and the API status is `online`.
3. If this bot is tied to a project: continue with the `project-bot` skill — profile + model + workspace +
   SOUL template. `<PROJECT_DIR>` = `/workspace/<name>` (or `/projects/<name>` if a separate folder is used).
   If the project folder does not exist yet: create an empty folder + `git init` first (the kanban worktree needs a git repo).
4. Smoke test: `<bot> chat -q "pwd?"` returns the correct project dir; hand one real task to OpenCode:
   `cd "<PROJECT_DIR>" && set -a; . /opt/data/.env; set +a; opencode --server http://127.0.0.1:4096 run 'print exactly SMOKE_OK' --model <model from the project-bot skill — without an OpenCode Go key, use the free model per the chain in the skill>`
   → the session appears on the UI on 4096.

**Default note on channel listening (inform the user):** the bot is configured by default with
`MATTERMOST_REQUIRE_MENTION=false` — in channels where the bot is a member, it **listens to EVERY message by itself** and
replies without needing an @mention (convenient for chatting). Downside: noise. If unwanted → disable it: set
`MATTERMOST_REQUIRE_MENTION=true` in the bot profile's `.env` (the bot only replies when @mentioned) —
a profile with its own `.env` is reloaded by the gateway automatically, no restart needed (see the Restart rule in the skill).

✓ **INSTALL COMPLETE criteria**: the bot shows `online` in Mattermost, answers DMs, and at least one OpenCode
session is visible on the UI on 4096. Summarize for the user: service URLs + where the passwords are + how to back up
(copy the `VOL` directory) + **hand the user the `USAGE.md` file** (usage guide: create a new bot, attach a bot to a channel, start working).

---

## Common issues

| Symptom | Fix |
|---|---|
| `mattermost` not healthy after 3 minutes | `docker compose logs postgres mattermost` — usually a busy port or `MM_SITEURL` not matching how you access it |
| Bot chat errors with "Gateway disconnected" / doctor reports a model prefix | `model.default` must be a bare id (no provider prefix) — see the `project-bot` skill, Step 3 |
| OpenCode run errors with "requires a password" | missing `OPENCODE_PASSWORD` — source `$VOL/hermes/agent/.env` before the command (`project-bot` skill, Task assignment section) |
| `opencode session list` returns empty | you must `cd` into the project first; always use `--format json` |
| Edited the profile `.env` but the bot didn't change | the default profile requires a manual gateway restart; a profile with its own `.env` is re-scanned by the gateway automatically — don't churn the `.env` to force a reconnect (`mattermost-bot-setup` skill, Restart rule) |
| Windows: mounting a path with spaces | use double quotes and forward slashes (`D:/...`) — Docker Desktop accepts both |
