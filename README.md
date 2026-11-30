# mm-hermes-starter

A **Docker Compose** bundle consisting of three blocks: **Mattermost** (chat server) + **Hermes** (AI agent framework) + **OpenCode** (AI coding agent). It brings up a self-hosted "AI agent hub" in a few commands and is ready to share with others for installation (contains no personal data).

## The Idea

```
┌──────────┐        ┌────────────────────┐        ┌──────────────────┐        ┌──────────────┐
│  User    │ ──────▶│  Mattermost        │ ──────▶│  Hermes          │ ──────▶│  OpenCode    │
│ (human)  │        │  (chat UI + bot)   │        │  (AI agent       │        │  (AI coding  │
│          │ ◀──────│  token/websocket   │ ◀──────│  orchestrator)   │ ◀──────│  agent)      │
└──────────┘        └────────────────────┘        └──────────────────┘        └──────────────┘
                         conversation               manages bots             real execution:
                         happens here               many agents              edits code, runs
                                                                             commands, commits...
```

**One AI agent managing many AI agents** — the core of the model:

- **The user only talks to Mattermost** — a familiar interface: channels, DMs, threads. The user never touches a terminal here.
- **Hermes is the "foreman"**: it receives messages from Mattermost, understands what the user wants, and decides how to assign the work. A single Hermes instance can run **multiple bots** (profile multiplexing), each bot with its own "personality" and its own domain.
- **OpenCode is the "worker"**: it takes self-contained tasks (a description plus acceptance criteria) and executes them for real inside the project folder — editing files, running verification, committing. A bot reporting "done" ≠ done; every result is traceable through a session, and nobody relies on anyone's word.

**A relatively independent space for each agent** — so multiple agents can operate side by side without stepping on each other:

- **1 bot = 1 dedicated Hermes profile**: its own `.env`, credentials, model, session, and skills.
- **1 bot = 1 dedicated project folder** plus its own workspace mount and its own `SOUL.md` (the role, boundaries, and domain constraints of that project).
- **Each task = 1 dedicated git worktree** (`.worktrees/<task-id>`) — agents change code without breaking main; all execution goes through OpenCode, so **every action has a session as evidence**, traceable back to who did what.
- Boundaries are enforced through prompts (SOUL): a bot only coordinates its own project, and any task outside its scope requires asking the user.

The result: the user manages a "team" of specialized agents (one bot per project) through a single chat interface, with each agent working in its own sandbox — productive while still under control.

## Bundle Architecture

| Service | Image | Role | Port (bound to 127.0.0.1) |
|---|---|---|---|
| `postgres` | postgres:16-alpine | Database for Mattermost | — |
| `mattermost` | mattermost/mattermost-enterprise-edition | Chat server + bot account management (runs free without a license) | 8065 |
| `hermes` | built from the Dockerfile | Hermes Agent + WebUI + OpenCode CLI + OpenCode server (s6 service) | 9119 (WebUI), 4096 (OpenCode UI) |

Persistent data lives in the volumes directory (by default `./volumes` inside the bundle; a different location can be chosen during installation) — **backing up means copying this directory**.

The bundle ships with a set of skills so the agent can operate itself:

- `skills/mattermost-bot-setup` — the procedure for wiring a Hermes bot to a Mattermost bot.
- `skills/project-bot` (+ `templates/SOUL.md`) — the procedure for creating per-project bots and delegating work to OpenCode.
- `skills/opencode`, `skills/hermes-agent` — the foundation skills for dispatching OpenCode and for Hermes mechanics.

## Prerequisites

Before installing, make sure the machine has:

| # | Requirement | How to check / install |
|---|---|---|
| 1 | **Docker Engine ≥ 24** | `docker --version` — [install Docker Desktop](https://docs.docker.com/desktop/) (Windows/macOS) or the [Docker Engine](https://docs.docker.com/engine/install/) (Linux) |
| 2 | **Docker Compose v2** (the `docker compose` plugin) | `docker compose version` — included with Docker Desktop; on Linux install the [compose plugin](https://docs.docker.com/compose/install/linux/) |
| 3 | **Docker daemon running** | `docker ps` must succeed — on Windows, open Docker Desktop first (WSL2 backend required: `wsl --install`) |
| 4 | **Internet access** | first run pulls images: `mattermost/mattermost-enterprise-edition`, `nousresearch/hermes-agent`, `postgres:16-alpine` |
| 5 | **~8 GB free disk** (minimum) | for the three images plus data volumes; grows with usage |
| 6 | **Hardware: 4 GB RAM minimum** (8 GB recommended) | the bundle runs models via cloud APIs — no GPU required |
| 7 | **(Optional) NVIDIA GPU** | only for `docker-compose.gpu.yml`; not needed for the standard flow |

Notes:
- **API key is not a prerequisite.** With no OpenCode Go key, the bundle still runs on free models (Hermes chat via a free Nous account; OpenCode uses the free Zen catalog). Adding a key later is part of the install flow (INSTALL.md, Step 8).
- Supported OS: Windows 10/11 (Docker Desktop + WSL2), macOS (Docker Desktop), Linux (Engine + Compose plugin).
- If an AI agent performs the installation, it verifies all of the above itself in Step 2 of INSTALL.md.

## Quick Start

```bash
cp .env.example .env     # fill in passwords + keys (detailed guide in INSTALL.md)
docker compose up -d
```

→ Once these steps are done, see **[INSTALL.md](INSTALL.md)** for detailed installation (including the points where the agent must ask the user, and configuring free models that need no key) — it is written for an AI agent to follow during installation. For everyday usage, see **[USAGE.md](USAGE.md)**.

## Documentation

| File | Intended for | Contents |
|---|---|---|
| `INSTALL.md` | The AI agent doing the installation | Full installation procedure from scratch, mandatory questions, step-by-step verification |
| `USAGE.md` | Users | Creating bots, assigning bots to channels, starting work, operations tips |
| `skills/` | Agents/bots | Standardized operating procedures (sanitized, no personal data) |

## Notes

- All ports bind to `127.0.0.1` — only the machine running the bundle can access them; exposing them to the network requires setting up a reverse proxy/TLS yourself.
- `.env` (passwords, keys) and the volumes directory hold sensitive data — never commit or share them.
- By default a bot **listens to every message** in channels it is a member of (no @mention needed) — disable this with `MATTERMOST_REQUIRE_MENTION=true` if you prefer (details in USAGE.md).

## Acknowledgement

Our **sincere and heartfelt thanks** go to:

- **[OpenCode](https://opencode.ai)** — the AI coding agent every bot trusts with its work; real execution, real evidence.
- **[Hermes Agent](https://hermes-agent.nousresearch.com) (Nous Research)** — the orchestration agent framework, the workforce behind the whole bot team.
- **[Mattermost](https://mattermost.com)** — the open source chat platform where humans and agents meet.

These three projects have contributed tirelessly to the open source community — this bundle is simply a way of assembling them into something more useful than the sum of its parts.

## License

The skills in `skills/` were distilled from real operating procedures and are released under MIT. The constituent software (Mattermost, Hermes, OpenCode, PostgreSQL) keeps the licenses of the original projects — using this bundle means accepting those licenses.
