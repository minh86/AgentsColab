# Profiles & Bots via CLI (Bot Mode without the Desktop UI)

Use when creating a named bot / worker profile on a headless install (Docker, server) where the Bots tab is not available.

## Mental model

- A bot IS a profile ("a Bot is a Hermes profile"). Bot Mode is a UI over `profiles/<name>/`; CLI parity is complete except the bot-to-bot protocol injection — that requires the Desktop-written `ui_meta: {hermes-bots: …}` marker in profile.yaml (no CLI command writes it). CLI-created bots chat and run routines fine; they only gain `message_agent`/canonical Bot Chat behavior once the Desktop app manages them once.
- Profile state is isolated: own config.yaml, .env, SOUL.md, skills/, memory, sessions. Bundled skills load globally; user skills do NOT carry over automatically.

## Creation procedure

1. `hermes profile create <name> --description "<one-line role>"` — the description is what the kanban orchestrator routes on; make it a role statement, not a project name. This creates the profile dir plus a wrapper `<name>` in `~/.local/bin/` (add that dir to PATH if the shell lacks it).
2. Copy credentials: `cp $HERMES_HOME/.env <profile>/.env` — a fresh profile has no keys and otherwise only inherits from the calling shell's environment.
3. Copy the user skills the bot needs from `$HERMES_HOME/skills/<category>/<skill>/` into `<profile>/skills/`. To keep ONLY those: `hermes -p <name> skills opt-out --remove -y` — writes the `.no-bundled-skills` marker (stops `hermes update` re-seeding bundled skills into the profile) and deletes unmodified bundled skills from the profile dir; local/hub/user skills are never removed. Verify with `hermes -p <name> skills list` (expect `N builtin, <k> local`).
4. Write `<profile>/SOUL.md`: persona + hard role boundaries (e.g. "delegates all coding to X, never codes itself") + the domain facts the bot must always respect. SOUL.md is the always-on persona; per-project rules still belong in that project's AGENTS.md.
5. Pin the model: `hermes -p <name> config set model.provider <provider>` then `hermes -p <name> config set model.default <bare-model-id>`. PITFALL: `model.default` in `provider/model` form while `model.provider` is set to that same provider trips `doctor` ("vendor-prefixed but model.provider is X") and the chat dies with a generic gateway-disconnect error. Use EITHER `provider/model` in `model.default` alone, OR a bare model id plus separate `model.provider`. Template configs ship a `model.default` value — overwrite it, do not add provider/model keys beside it.
6. Verify: `hermes profile show <name>` — argument AFTER the subcommand; `hermes -p <name> profile show` is a usage error. Expect Model / Skills / .env / SOUL.md rows. Then smoke-test `hermes -p <name> chat -q '<identity probe>'` and check the reply reflects the SOUL. `hermes -p <name> model` is interactive-only — never script it.

## Handing work to a bot

- Direct: `hermes -p <name> chat -q "<task>"` or the wrapper.
- Via kanban: `hermes kanban create "<task>" --assign <name>`. The dispatcher (runs inside the gateway) claims ready tasks, spawns the assigned profile, reclaims stale claims, and auto-blocks a task after repeated spawn failures. With the gateway stopped the board stays CLI-viewable but nothing picks up work — start the gateway for autonomous pickup.
- Dispatcher-spawned workers get a gated `kanban_*` toolset bound to one board (isolation boundary); orchestrator profiles opt into the wider `kanban` toolset for `kanban_list`/`kanban_unblock` routing.
- Project-linked tasks get a worktree + branch per task under the project's primary folder, so parallel bot workers on one repo do not collide. Create the linkage first: `hermes -p <name> project create "<Project>" <primary-folder> --use`, then pass `--project <slug>` on every `kanban create` (an unknown slug silently creates an unlinked task — read the created-task row back).

## Workspace pinning

A chat's workspace is its launch cwd; there is NO global default-workspace config key. Pin it at every surface the bot is entered from:

1. **CLI**: rewrite the profile wrapper `~/.local/bin/<name>` to `cd "<project-dir>" || exit 1` before `exec ... hermes -p <name> "$@"` — otherwise every launch inherits the caller's cwd.
2. **Hermes config**: `hermes -p <name> config set terminal.cwd "<project-dir>"` — the native working-directory key, honored by CLI tooling and third-party launchers.
3. **WebUI (nesquena/hermes-webui)**: resolves a profile's default workspace from that profile's config.yaml in order `workspace` → `default_workspace` → `terminal.cwd`, falling back to env `HERMES_WEBUI_DEFAULT_WORKSPACE`; but `webui_state/last_workspace.txt` in the profile home overrides at chat-open, so fix that file too (it is webui state, not config.yaml — safe to write directly; `webui_state/workspaces.json` format is `[{"path": ..., "name": "Home"}]`).

Pitfall: already-open chats keep their launch workspace forever — verify with a NEW session (`pwd` probe), not an existing one.

