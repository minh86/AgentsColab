---
name: project-bot
description: "Use when creating a project bot. Creates profile/SOUL, delegates to OpenCode."
version: 1.0.0
author: Hermes Agent
license: MIT
metadata:
  hermes:
    tags: [Bot, OpenCode, Project, Kanban]
    related_skills: [opencode, hermes-agent]
---

# Create a project-scoped bot that works with OpenCode

The standard procedure for creating a **bot profile** in Hermes with these characteristics: bound to **ONE specific project folder**, in a coordinator role (does not code itself), delegating execution work to the OpenCode CLI inside that project folder; plus a `SOUL.md` based on the `templates/SOUL.md` template.

The example numbers/project names in this skill are lessons learned from actually running the first project bot. When creating a bot for another project, **copy the RULES and replace the numbers/paths/names with those of the new project**. Never carry over another project's raw numbers or domain-specific constraints into an unrelated project.

Replace the following variables in every step:

- `<name>` = the new bot profile name (lowercase, alphanumeric). If the project name contains `_`, drop it.
- `<DISPLAY_NAME>` = the display name used in SOUL.
- `<PROJECT_NAME>` = the project name.
- `<PROJECT_DIR>` = the absolute project directory inside the container — in this bundle it is `/workspace/<name>` (or `/projects/<name>` if the host mounts a dedicated project folder, see INSTALL.md Step 0.4). Keep the folder name exactly as the user-provided project tokens — do not change casing or reformat the name yourself.

## When to Use

- The user asks to create a new bot/profile bound to a specific project → do all 7 steps in order.
- The bot is not in the correct project workspace (it sees `/workspace`) → jump to step 4.
- The bot's chat errors with "Gateway disconnected" / doctor reports a model prefix issue → jump to step 3.
- The bot dispatches to the wrong model/quota/session → see the "Dispatching work" and "Pitfalls" sections below.
- Do not use this for a general chat-only bot not bound to a project (skip steps 4b, 5, and the project parts of 7).

## Principle: 1 bot — 1 project

- Each bot = **1 profile + 1 `<PROJECT_DIR>` + its own SOUL**. Never reuse another bot's profile for a different project (create a new profile, even for the same user).
- Each profile has its own `.env`, `skills/`, `state.db`, `SOUL.md`, `webui_state/` → only copy credentials/skills following the procedure below; never cross-copy another bot's SOUL or state.
- The CLI wrapper (`~/.local/bin/<name>`) must `cd` into the correct `<PROJECT_DIR>`; the WebUI must have both `terminal.cwd` and `last_workspace.txt` set. Missing either one means the bot runs in the wrong workspace.
- SOUL must clearly state the project folder and its boundaries: for tasks outside the project or major decisions, stop and ask the user.
- If a second bot is needed for a second project → repeat the 7 steps with a new `<name>` and `<PROJECT_DIR>`. **The `.bot/TASKS.md` ledger belongs to the project**; do not share it across bots unless the user wants them to co-coordinate one project.

## Step 1 — Create the profile

```bash
hermes profile create <name> --description "<one real sentence: which project this bot coordinates, what it does>"
```

- `--description` **must contain real content** — the kanban orchestrator uses it to route tasks.
- The command also creates a wrapper at `/opt/data/home/.local/bin/<name>` (step 4 will rewrite it).
- Output "This profile has no API keys yet" → handled in step 2.

## Step 2 — Copy credentials (`.env`)

```bash
cp /opt/data/.env /opt/data/profiles/<name>/.env
```

Without this copy, the profile has no OpenCode Go key. (Static keys can be copied internally on the same machine; OAuth single-use tokens require a separate `auth add`.) Note: `/opt/data/.env` **does not contain every key** (e.g. `OPENROUTER_API_KEY` lives in `/opt/data/profiles/<name>/.env`) — when you need a key, grep for the variable name (`grep -l NAME <envfiles>`, never print values) and source the correct file.

**Pitfall doctor catches when creating a new bot:** `/opt/data/.env` carries the `TELEGRAM_BOT_TOKEN` of the default profile. Copying it verbatim to the new profile → doctor reports a *duplicate platform credential* (one token serves one gateway; the new profile's adapter gets parked and this can affect the old bot). Unless the user provides a dedicated bot token or configures `gateway.profile_routes`, **delete the `TELEGRAM_BOT_TOKEN` line from the new profile's `.env`** (only that line, keep the OpenCode keys intact), then rerun `hermes -p <name> doctor`.

**Similar pitfall with Mattermost:** `/opt/data/.env` is the default profile's env and already carries the full `# Mattermost (bot profile default)` block (`MATTERMOST_URL/TOKEN/ALLOWED_USERS/REPLY_MODE/HOME_CHANNEL/...`). When attaching Mattermost to a new bot: run `grep -n 'MATTERMOST'` to locate it, then **delete the entire old block** before appending the new one — if a single `.env` contains two Mattermost tokens, load order decides which variable wins, and the bot can connect under the wrong default account with no error surfaced. At the end of this step there must be exactly one line matching `^MATTERMOST_TOKEN=` in the profile's `.env`.

**When the user asks to attach a created bot to Mattermost/Slack/...**: platform credentials always live in that profile's own `.env`, not in a shared file. Read `hermes-agent` → `references/messaging-platform-setup.md` to preflight, create the bot, and restart the gateway. This differs from registering a new profile (the gateway multiplex picks it up automatically): adding a new credential requires a gateway restart per that reference.

## Step 3 — Model: mirror the running configuration, DO NOT hardcode ids

`model.*` here is the bot's **chat** model, distinct from the OpenCode dispatch model chain in "Dispatching work" (that chain lives only in the skill; SOUL never records it). Read the currently running configuration and copy it into the new profile — models change with the runtime, and hardcoded ids in a skill go stale:

```bash
cat /opt/data/config.yaml                         # default: model.default + model.provider
hermes profile list                               # actual model per profile + gateway status
cat /opt/data/profiles/<most-recent-project-bot>/config.yaml   # config of a project bot that runs stably
hermes -p <name> config set model.provider <running-provider>
hermes -p <name> config set model.model <running-model>
hermes -p <name> config set model.default <running-default>
```

Prefer mirroring the **most recently created/running project bot**, then the default profile. When both use the same provider/model, use exactly that — do not apply some older bot's model.

**Pitfall:** `model.default` and `model.provider` are a pair; the "bare id" rule is only correct when the provider is already a specific vendor (`opencode-go`): in that case `opencode-go/glm-5.3-flash` gets flagged by doctor as *vendor-prefixed* and chat fails with **"Gateway disconnected"**. For multi-vendor providers like `nous`, a default such as `tencent/hy4-flash:free` is valid. After fixing, always run `hermes -p <name> doctor` and an actual smoke chat — only trust a clean doctor.

## Step 4 — Workspace: CLI wrapper + WebUI (both; missing one breaks one side)

**4a. CLI wrapper** — rewrite `/opt/data/home/.local/bin/<name>`:

```sh
#!/bin/sh
cd "<PROJECT_DIR>" || exit 1
exec /opt/hermes/libexec/hermes -p <name> "$@"
```

Plus `chmod +x`. Hermes has NO "default workspace" config key for the CLI — the workspace is the directory the command runs in.

**4b. WebUI** — precedence: `workspace` → `default_workspace` → `terminal.cwd` → env fallback `HERMES_WEBUI_DEFAULT_WORKSPACE` (compose currently sets it to `/workspace`). Set:

```bash
hermes -p <name> config set terminal.cwd "<PROJECT_DIR>"
echo -n "<PROJECT_DIR>" > /opt/data/profiles/<name>/webui_state/last_workspace.txt
```

Verify via the WebUI engine:

```bash
cd /opt/webui && /opt/hermes/.venv/bin/python -c "
import sys; sys.path.insert(0,'/opt/webui')
from api.workspace import get_profile_default_workspace
print(get_profile_default_workspace('<name>'))"
```

It must print exactly `<PROJECT_DIR>`. **Existing chats keep the old workspace** — you must open a new chat.

## Step 5 — Skills: the 3 foundations (`opencode` + `project-bot` + `hermes-agent`)

```bash
hermes -p <name> skills opt-out --remove -y          # marker .no-bundled-skills + remove unmodified builtins
mkdir -p /opt/data/profiles/<name>/skills
cp -r /opt/data/skills/opencode /opt/data/profiles/<name>/skills/
cp -r /opt/data/skills/project-bot /opt/data/profiles/<name>/skills/
cp -r /opt/data/skills/hermes-agent /opt/data/profiles/<name>/skills/
```

The nudge `skills.creation_nudge_interval: 15` is already in the default config and inherited by the profile — **do not set it per-profile** (`hermes config set` on this key triggers a validator warning even though it is still saved).

- `opt-out --remove` only deletes unmodified bundled skills; local skills are never deleted; the marker blocks `hermes update` from reseeding bundled skills.

**The 3 required foundation skills = `opencode` + `project-bot` + `hermes-agent`.**

- The bot needs `project-bot` **inside its own profile** because SOUL instructs it to read this skill before every dispatch (it contains the model/fallback chain, session policy, and pitfalls). With only `opencode`, the bot will guess the model and repeat already-fixed mistakes.
- The bot needs `hermes-agent` to correctly understand Hermes mechanics (profiles/skills/curator/nudge); without it the bot easily mis-guesses when asked to develop skills itself. Copy all 3 into the profile rather than leaving `hermes-agent` as a builtin remnant after `opt-out --remove`.
- Verify: `hermes -p <name> skills list` → **3 enabled** (`opencode`, `project-bot`, `hermes-agent`). `hermes-agent` may show as `builtin` if its content matches the bundled copy — that is fine, as long as it is enabled and readable by the bot; what matters is that all 3 skills are present after `opt-out --remove`.

## Self-developed skills after init (mandatory to teach the bot)

The bot is not frozen at the 3 foundation skills: `skill_manage` + the nudge `skills.creation_nudge_interval: 15` + `/learn` create new skills; the curator only maintains agent-created skills, and consolidation is off by default. **Boundary:** this is meta-work — all project files/code/experiments/commits still go through OpenCode; skills only contain reusable procedures + lessons, and secrets or unverified numbers are forbidden. Details (commands, provenance, unmanaged skills, when to create/patch): `references/skill-lifecycle.md`.

## Step 6 — SOUL.md (from the template)

```bash
cp /opt/data/skills/project-bot/templates/SOUL.md \
   /opt/data/profiles/<name>/SOUL.md
```

Then replace all placeholders: `{{BOT_DISPLAY_NAME}}`, `{{PROJECT_NAME}}`, `{{PROJECT_DIR}}`, `{{DOMAIN_NOTES}}`, `{{LEDPATH}}` (default `.bot/TASKS.md`). Delete sections that do not apply to the new project; **the `{{DOMAIN_NOTES}}` section must be filled with the project's real constraints** (read AGENTS.md/PLAN.md/DATA-REPORT.md to get them), never left empty. If the project folder is still empty or has no docs → do NOT invent numbers: state explicitly "the project has no AGENTS.md/PLAN.md yet" plus a few safe general constraints (all file edits go through OpenCode, every reported number must come with a file path, ask the user when the format/purpose is unclear) and note that this section must be updated when docs appear.

**A mission stated by the user at bot-creation time is a REAL constraint, not fabricated data:** if the user describes goals/principles directly in the bot-creation request, carry them verbatim into `{{DOMAIN_NOTES}}` even if the folder has no docs yet. Translate abstract values into design principles with checkable consequences, require a 1–3 sentence explanation whenever a new term is used, and force every word like "safe/good/ethical" to come with a definition + scope + measurable criteria. Do not discard the user's established direction just because the folder is empty.

**Initialize the ledger:** create `<PROJECT_DIR>/.bot/TASKS.md` during setup if it does not exist (header + empty "In progress" section + empty "Done" section). `<PROJECT_DIR>` is outside `HERMES_WRITE_SAFE_ROOT` (`/opt/data`), so file-write tools refuse this path — write the content to a scratch file under `/opt/data` and then `cp` it to the target via terminal.

The template's 6-part structure:

1. **Role** — coordinator + advisor + reporter; clearly states it does NOT code itself; exactly 3 duties: receive task → prepare briefing & dispatch to OpenCode → aggregate results and report. A 5-step loop: receive/pick up task → analyze & split work (read AGENTS.md/PLAN.md) → dispatch `opencode run` (workdir = project, task self-contained, with acceptance criteria) → **verify before accepting** (OpenCode reporting done ≠ done) → report transparently in Vietnamese with evidence.
2. **OpenCode dispatch command** — inseparable: `cd "<PROJECT_DIR>" && opencode --server http://127.0.0.1:4096 run '<task>' --model <model>`; for long tasks use background+pty. **Model selection info / the fallback chain is NOT written in SOUL** (avoiding SOUL + skill + memory all recording the model chain and causing wrong dispatch to paid models) — SOUL only points to "read the `project-bot` skill before every dispatch".
3. **Reporting** — transparent, full tables, each finding is its own item, 1–3 sentence explanation of every new concept, self-contained proposals; "concise" applies only to process narration.
4. **Coordination notes for 1 chat with many tasks** — the `.bot/TASKS.md` ledger is the single source of truth (goal, done criteria, OpenCode session, result files, next step, status); details in `.bot/notes/<slug>.md`; numbers are NOT stored in the ledger; the ledger is NOT committed to git; the ledger is the **only exception** the bot may edit directly.
5. **The project's domain advisor** → fill into `{{DOMAIN_NOTES}}`: the specific numbers/constraints the bot must always check (taken from the project's docs — required metrics, thresholds, class/field name maps, allowed datasets).
6. **Boundaries** — reading/checking it may do itself; **any file edit, even a one-line change, MUST go through OpenCode, no exception for "small edits"** (patch/edit/tee/sed are forbidden); running verification scripts/experiments also goes through OpenCode; commits go through OpenCode onto the task branch, never main; if OpenCode fails, report it, do not work around it; secrets are never printed to chat; for tasks outside the project or major decisions, stop and ask the user.

**Default:** the bot does NOT do any task work itself — including running verification scripts, doing its own analysis, or committing itself. Both verification and commit are delegated to OpenCode in the same session; the bot only reads the session/output to aggregate and report. Reading project files is only for preparing briefings/aggregation, never as a way to do the work itself.

**Real lesson (caught by audit):** the first kanban worker of a project bot once `patch`ed a one-line docstring by itself instead of calling OpenCode — SOUL said "edit code via OpenCode" and the bot interpreted that as applying only to "large code". Audit method: `opencode session list` in the worktree (empty = the bot did the work itself) + counting tool calls in the bot's session (`SELECT tool_name FROM messages` in `profiles/<name>/state.db`). Seeing only exec with "terminal + patch" = a shortcut. The boundary must explicitly forbid patch/edit/tee too.

## Step 7 — Verify

```bash
hermes profile show <name>          # Model, Gateway, Skills (opencode + project-bot), .env, SOUL.md
hermes -p <name> doctor             # clean of model prefix errors
hermes -p <name> skills list        # 2 local, no builtins
hermes profile list | grep <name>   # Gateway must be 'running'
<name> chat -q '<one-line query>'   # confirm at once: pwd + role + project folder + ledger + skills to read
```

The smoke chat uses a query that must print exactly one line containing the expected values, e.g. `pwd=|role=|project folder=|ledger=|skills to read before dispatching OpenCode=` — one pass checks all 5 points instead of just `pwd`. The running gateway multiplex picks up the new profile automatically (`profile list` shows `running`); no gateway restart is needed just to register the bot; still remember that `TELEGRAM_BOT_TOKEN` was removed in step 2, so the bot has no private messaging channel yet.

## Dispatching work to the bot

- Directly: `<name> chat -q "<task>"` (or `hermes -p <name> chat -q`).
- Via kanban: `hermes -p <name> kanban create "<task>" --assign <name> --project <slug>` — the slug comes from `hermes -p <name> project list`. **You MUST run kanban with `-p <name>`**: `projects.db` is per-profile; running under a different profile means `--project` does not resolve (the task is still created but with `project_id: None`, and the workspace falls back to scratch — no failure). Only a task whose primary folder is a **git repo** gets a worktree + branch (`<primary>/.worktrees/<task-id>`); a non-git project → the worker fails at start, or use `--workspace scratch`. **The dispatcher lives inside the gateway** — if the gateway is `stopped`, the task stays 'ready' forever; run `hermes gateway start` (or `hermes kanban dispatch` manually).

### Dispatching tasks to OpenCode VIA THE SERVER (default — so the user can watch)

The bot dispatches tasks to OpenCode using `--server`, NOT a local `opencode run`. **Always pick the model right in the dispatch command** (explicit `--model`, never default/empty):

```
cd "<PROJECT_DIR>" && opencode --server http://127.0.0.1:4096 run '<self-contained task with acceptance criteria>' --model opencode-go/hy4-flash-free
```

- **Source the env before EVERY `opencode --server` command (run and session list alike):** `set -a; . /opt/data/.env; set +a` — the bot's shell does not have `OPENCODE_PASSWORD` preset; without it you get "requires a password; set OPENCODE_PASSWORD". Run the command directly, without piping through a parser the first time (empty stdout on failure masks the real error as JSONDecodeError).
- **Model chain = FREE FIRST, paid last (fixed 15/11/2026):**
  1. `opencode-go/hy4-flash-free` (default; same id also under `opencode/hy4-flash-free` if `opencode-go` fails) → 2. `opencode/deepseek-v4.1-flash-free` → 3. `opencode/mimo-v2.6-flash-free` → 4. `opencode/inkling-2-small-free` → 5. `openrouter/inclusionai/ling-3.2-flash:free` (replaced inkling on OpenRouter 19/11; PONG + tool-call PASS, occasional transient retries) → only after the free tier is exhausted fall to `opencode-go/glm-5.3-flash` (`export OPENCODE_API_KEY="$OPENCODE_GO_API_KEY"`) → `opencode-go/deepseek-v4.1-flash`. `opencode/glm-5.3-flash-free` is NO LONGER on the server. Dispatching a real job with a model outside this list = ask the user first; isolated smoke tests are allowed.
- **Smoke the free tier (PONG + TOOL CALLING) before EVERY dispatch**, even when the previous attempt hit a limit: the free quota recovers over ~12h. Smoke tool test: `run 'Use the tool to read the first 5 lines of AGENTS.md then print: TOOL_OK <file> <line count>' --model <model>` — you must see `→ Read ...`; a model that answers with one word but does not call the tool means the agent loop died mid-job.
- **SAME KEY as Hermes:** if the free tier works in Hermes but the OpenCode dispatch fails → the cause is a **wrong model dispatch**, not exhausted quota. Do not fall back to Go hastily; recheck `--model`.
- **Job FAIL/error → do NOT open a new session:** resume THAT SAME session (`-s ses_<id>`) with the next model in the chain; keep context. Only smoke the next model within that same session.
- **DEFAULT: each job → a NEW SESSION (leave `-s` empty)**; resume only in 3 cases: (a) work in progress, (b) debugging an error, (c) failed due to model/quota and switching models. **Before EVERY `-s`, match the title in `session list --format json`** (an id from a previous compaction is not attached to the current task — this has bitten twice already). Unsure → open a new session; if you resumed the wrong one → kill the background client IMMEDIATELY and re-dispatch a new session.
- **Single-quote characters `'` are forbidden inside task content** (the command is wrapped in single quotes → `syntax error near unexpected token`, exit 2, nothing runs). For long briefings / content with `(` `)` → write it to `/tmp/<task>.txt` then `run "$(cat /tmp/<task>.txt)" --model ...` with `terminal(background=true, notify_on_complete=true)`; **never wrap `&` in foreground** (the tool refuses it); for long jobs use process notification, do not poll inside a foreground call. `/tmp` may be wiped after reboot → put important files in the workspace/scratch.
- Via `--server`, the session lands in the XDG DB `/opt/data/xdg/local/share/opencode/opencode.db` and shows up IMMEDIATELY in the web UI on 4096. A local `opencode run` lands in the DB according to the shell's HOME, which the UI cannot see.
- Checking sessions: `cd "<PROJECT_DIR>" && opencode --server http://127.0.0.1:4096 session list --format json` — project-scoped; running from `/workspace` returns empty; without a TTY the table prints empty → always use `--format json`.
- **WebSearch needs a provider key, not just a permission:** enabling it in opencode.json only solves layer 1; all 5 builtin plugins require an API key; `OPENCODE_ENABLE_EXA=1` does not self-register. Without a key → the briefing uses a WebFetch fallback (`https://html.duckduckgo.com/html/?q=...`) and WebSearch calls are forbidden. Details: `references/opencode-server-tooling.md`.
- **Installing plugins/tools for the 4096 server:** config reads `/home/hermes/.config` symlink → `/opt/data/xdg/config`. Run installers with `HOME=/home/hermes` (the agent shell's HOME is `/opt/data/home`; getting this wrong means the server never sees it). npm 12 blocks `npx github:...` → use `--allow-git=root`. Keep the existing `plugins` array intact.

## Explaining the technical details to the user (advisor role)

- Answer based on the **actual implementation in the project code** (grep the scripts before answering), not generic theory; separate measurement from configuration right from the start.
- Explanation sequence pattern: principle → mechanism → what is taken/omitted where → unit of measurement, with concrete numeric examples. Each round of "still don't understand" signals the previous answer was too abstract.
- **Result-reporting rules (fixed 14–16/11/2026):**
  - Each new finding/idea is its own item with a clear heading + supporting numbers; paradoxical findings become the heading, never buried in a footnote.
  - Number tables include ALL key columns, no trimming; every claim carries a file path; finalized decisions list WHAT CHANGED; open/remaining work is listed explicitly.
  - **Every NEW concept/term/metric is explained immediately in 1–3 sentences: WHAT it is, the mechanism, why it matters, with an illustrative number. FORBIDDEN to use an unexplained term on first use** (e.g. `RRF-3 fused k=60`, `linear probe`, `class-level vs image-level hit@k`).
  - Every proposal is self-contained: why do it / why not / evidence / consequences if changed. Structure: direct answer in the first sentence → full table → each finding → open items.
  - When the user asks "do we have X yet" → answer the status in the first sentence (yes/no, measured on which set, what is missing) before proposing; if there is no number yet, dispatch OpenCode to measure.
  - Length is not the goal — completeness and transparency are the goal; only condense the process narration.
- **Briefings for measurement tasks must mandate 2 things:** (a) cross-check the new numbers against the old ones, strongest form being ASSERT HARD in the new code (reproduce the old numbers before computing new ones) — if they diverge, investigate, do not record the new numbers; (b) measure the reverse side too (per-class deltas / item count drops), not just the aggregate. Comparing 2 approaches requires confirming the **same unit of measurement** (crop-level vs class-level, top-k images vs top-k classes) — the same name "hit@10" with different units must not be presented as apples-to-apples.
- **Each job gets a new session → the briefing must be 100% self-contained** (numbers + paths repeated in full). User-finalized decisions go into the plan file with a FINALIZED line via OpenCode.
- Details of the measure-first pattern, literature survey (web-only), GPU experiments + safety valves (sections 7/7b), renting cloud GPU (section 8), VLM API pilot (section 9), job lifecycle across reboots (section 10): `references/briefing-patterns.md`.

## Audit: does the bot actually dispatch to OpenCode

**Sessions are partitioned by HOME and by project/workdir — looking in the wrong place yields wrong conclusions:**

1. **HOME determines the DB:** a bot profile has its own HOME `/opt/data/profiles/<name>/home/` → DB `/opt/data/profiles/<name>/home/.local/share/opencode/opencode.db`. The agent shell (HOME=`/opt/data/home`) and XDG (`/opt/data/xdg/local/share/opencode/opencode.db`, sessions the user runs directly) are 2 different DBs. The bot cannot see the user's direct sessions.
2. **The project key = git commit hash of the repo root**; worktrees of the same repo share a `project_id`, distinguished by the `directory` column (= `.worktrees/<task-id>`).
3. SQL audit:

```bash
sqlite3 /opt/data/profiles/<name>/home/.local/share/opencode/opencode.db \
  "SELECT s.id, s.directory, s.slug, datetime(s.time_created/1000,'unixepoch') FROM session_v2 s WHERE s.project_id=(SELECT id FROM project WHERE worktree='<PROJECT_DIR>') ORDER BY s.time_created DESC"
```

Sessions grouped by directory = worktree = proof of the correct workdir. Read each session's details in the `session_message` table (type user/assistant/idle, outcome succeeded/failed); the full text of prompts/replications/errors is in the `data` (JSON) column of `session_message`; `session_part` may be empty in this CLI version — do not conclude "no output" when you only checked `session_part`.
4. **A model error is not exhausted quota:** `Model unavailable: opencode-go/...` = routing/service cache → `opencode service restart` or switch models; different from `FreeUsageLimitError`. **Do not conclude the balance is gone from one error** — smoke PONG on that exact model immediately; only conclude after a consistent failure ≥2 times.
5. Untracked files with no new commit (`git status ??`) = the worker forgot to commit onto the task branch.
6. Verify manually, do not trust reports: `git log`/`git show` in the worktree + rerun the verification command yourself (e.g. `py_compile`); reading the output/results file is the only fully trustworthy spot (process notifications truncate the tail). Git read commands hitting "dubious ownership" → use inline `git -c safe.directory='*' <command>` (fixing the dispatcher's gitconfig is a separate matter).

## Consolidated pitfalls

Lessons from real runs (read the full reference when you hit the corresponding situation): `references/operational-pitfalls.md`. Only the 3 foundational principles live here:

- Any file edit, even a one-line change → OpenCode, no exceptions; the bot never patch/edit/tee on its own.
- Do not dispatch a new GPU job while another job is running; never touch infra/Vast yourself instead of OpenCode.
- Report fully, explain new concepts, and back every claim with file/session evidence.

## Updating / scope of this skill

- This skill is the **canonical copy used to create new bots**. When updating operational rules (model chain, session policy, reporting, self-developed skills), edit this skill and then copy the new version into `profiles/<name>/skills/project-bot/` for existing bots if you want them to adopt it — their SOUL points at this skill. Recopy `opencode`/`hermes-agent` too if the foundations changed. If you edit `templates/SOUL.md` (the self-developed-skills part), re-apply that section to existing bots' SOUL — they do not update SOUL themselves.
- Never store secrets in skills/templates; credentials always live in each profile's `.env`.
