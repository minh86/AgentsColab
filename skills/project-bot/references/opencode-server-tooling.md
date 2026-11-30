# OpenCode server 4096 — config, WebSearch tooling (depth for the pitfalls in SKILL.md)

## OpenCode's WebSearch — full mechanism

The `WebSearch` tool in non-interactive `opencode run` has 2 blocking layers, handled in order:

1. **Permission** (defaults to `ask` → cancelled because run cannot answer prompts; the final error is `Cancelled a request for input this run cannot answer: Web Search`, exit 1). Open it with the array in opencode.json:

```json
"permissions": [
  {"action": "websearch", "resource": "*", "effect": "allow"},
  {"action": "webfetch", "resource": "*", "effect": "allow"}
]
```

Both the V1 object format `"permission": {"websearch": "allow"}` and the V2 array `"permissions"` can be added for good measure.

2. **Provider keys (the real root cause):** 5 built-in plugins (exa/firecrawl/parallel/tavily/tinyfish), each needing an API key through its own env var (e.g. `TAVILY_API_KEY`) or `opencode auth`. Quick checks:

- `OPENCODE_ENABLE_EXA=1` does NOT register a provider by itself (tested on a separate server on port 4097 — the list stays empty).
- `"websearch": {"provider": "random"}` only picks from the registered list; it does not create a provider.
- Confirm the provider list via the API: `opencode --server <url> api get /api/websearch/provider` — `data: []` = no providers at all (the `--server` flag is required; calling `opencode api` without it hits the managed service on port 49374 → repeated port-in-use errors).
- The free limit is per device/IP and shared across every free model (switching to another free model hits the same error).

When no key exists yet: put the fallback instruction straight into the briefing — USE the WebFetch fallback (`https://html.duckduckgo.com/html/?q=...` or Bing then fetch the original page) — it works well, and tell the agent NOT to call WebSearch (calling it fails with exit 1 at the end of the session).

## Adding a new provider/key (e.g. OpenRouter) — the correct path

`opencode auth login openrouter` does NOT work (the field id cannot be guessed — `--method key` reports `Unknown form field`). Declare it directly in the config:

1. Declare the provider in the server config: `/opt/data/xdg/config/opencode/opencode.json` (which is `/home/hermes/.config/opencode/opencode.json` — a symlink; the 4096 server reads this file):

```json
"provider": {
  "openrouter": {
    "npm": "@openrouter/ai-sdk-provider",
    "name": "OpenRouter",
    "options": { "baseURL": "https://openrouter.ai/api/v1", "apiKey": "sk-or-..." }
  }
}
```

   The key = the user's single OpenRouter key (it sits in the bot profile's `.env`, variable `OPENROUTER_API_KEY`). Write it with python `json.dump`, `chmod 600`, never print the key to logs/chat.
2. **Restart the server** (config is read only at startup): `kill <pid opencode serve --port 4096>`; s6 (`/run/s6-rc:s6-rc-init:*/servicedirs/opencode-serve/run`, `HOME=/home/hermes`, XDG symlinked to `/opt/data/xdg`) respawns it after ~5s. `opencode service restart` does NOT touch the 4096 server (that is the local service on 49374).
3. Verify: `opencode --server http://127.0.0.1:4096 api get /api/provider` → you must see `{"id":"openrouter",...,"settings":{"apiKey":"***"}}`.
4. List models with exact ids: `opencode --server http://127.0.0.1:4096 models | grep -i openrouter` (OpenRouter free models carry the `:free` suffix, e.g. `openrouter/baidu/ernie-5.5-flash-preview:free`).
5. Two-step smoke: PONG first, then a tool-calling test (see SKILL.md).

### Other OpenAI-compatible providers (tested example: NVIDIA NIM)

Providers without their own package (`@openrouter/ai-sdk-provider`) use the generic npm package:

```json
"provider": {
  "nvidia": {
    "npm": "@ai-sdk/openai-compatible",
    "name": "NVIDIA NIM",
    "options": { "baseURL": "https://integrate.api.nvidia.com/v1", "apiKey": "nvapi-..." },
    "models": { "org/model-id": { "name": "Human name", "attachment": true } }
  }
}
```

- **Declare the `models` map explicitly** — OpenAI-compatible providers do not list models through `opencode models` when the map is empty; the agent's final id is `<provider-name>/<org>/<model-id>` (e.g. `nvidia/minimaxai/minimax-m3.1-flash`). `attachment: true` for vision models.
- After restart: verify with `opencode --server http://127.0.0.1:4096 models | grep -i <provider>` then smoke PONG + tool as in step 5.

### Vetting a new key for free models — recipe

1. Call the provider's model-list endpoint (`GET /v1/models` for NIM; `GET /v1beta/models` for Google AI Studio) — count the models supporting chat (`generateContent`/chat.completions).
2. Smoke each model with one short generation; classify from the returned ERROR:
   - 429 with a `quotaId` containing `FreeTier` → the model HAS a free tier, today's bucket is drained (quota counts per model/day — one model being drained does not affect the others). No `FreeTier` in the quotaId → not free.
   - 503 high demand → the model is alive; retry in a few minutes.
   - 404 → the model does not exist for this key (region/plan).
3. **Reasoning models (producing `reasoning_content` before `content`) must be tested with `max_tokens ≥ 512`** — small max_tokens yields empty content even though the request is OK (reasoning eats all the tokens); don't conclude a model is broken from one empty content, read `reasoning_content` and usage to diagnose.
4. The API never states free/paid outright — the tier is only inferred from the quotaId in a 429; don't present "model X is free" when you have only seen the model list.

Credentials of built-in integrations live in the `credential` table of the DB at `/opt/data/xdg/local/share/opencode/opencode.db` (provider_id, JSON data) — view them with a `select` through python sqlite3 (the machine has no `sqlite3` CLI), don't print keys.

## Server 4096 — config, reload, restart

- The server reads the config at `/home/hermes/.config/opencode/opencode.json` (a symlink to `/opt/data/xdg/config/opencode/opencode.json`). Editing the shell's HOME config (`/opt/data/home/.config/...`) does NOT affect the 4096 server — two different files, confirmed via smoke test.
- Config is only read at server startup — after editing you must restart: kill the serve pid (a process owned by user `hermes`: `opencode serve --hostname 0.0.0.0 --port 4096`) and s6-supervise (root) respawns it with the new config; `opencode service restart` is a different LOCAL service (port 49374), not the 4096 server.
- Adding env for the server (e.g. a search provider key): it must go into the container env (`with-contenv`), not the shell's .env file; the s6 run script is at `/run/s6-rc:s6-rc-init:*/servicedirs/opencode-serve/run` (root-owned).
- Smoke test the model/provider after config changes: `opencode --server http://127.0.0.1:4096 run 'Answer with exactly 1 word: PONG' --model <model>` (repeat twice when diagnosing quota errors).
