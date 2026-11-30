# Connecting the native Desktop app to a remote / Docker-hosted backend

Use when the user wants the Desktop UI (Bots tab, roster, profile management) for a Hermes install that is NOT on the app's own machine — another box, a Docker container, a VPS — WITHOUT installing a second Hermes core.

## The mental model

Desktop connects to a running `hermes serve` backend (headless JSON-RPC/WebSocket server, the thing the app dials). It attaches; it never starts a remote backend for you (SSH connections excepted). Anything else that serves a browser — the Web Dashboard (`hermes dashboard`), a third-party WebUI, the Webapp (`hermes webapp`, port 9120) — does NOT speak the Desktop protocol. If the user's existing install is one of those, you still need a `hermes serve` process sharing the same `HERMES_HOME`.

## Backend side (procedure)

1. Pick a free port. Default is 9119, which is frequently occupied (WebUI proxies, webapp on 9120). Verify: `ss -tlnp | grep <port>` or run `hermes serve --status`.
2. Decide auth:
   - Loopback-only use (SSH tunnel to 127.0.0.1): no provider needed.
   - Reached from outside (incl. Docker bridge): provision `HERMES_DASHBOARD_SESSION_TOKEN=<token>` in the environment. Setting it activates the bundled session-token provider automatically — that is what Desktop's "Session token" field presents (REST via `X-Hermes-Session-Token` header, WS via `?token=`). Generate with `openssl rand -hex 24`. A non-loopback bind with NO provider fails closed.
3. Start: `hermes serve --host <bind> --port <port>`. Add `--skip-build` when the install lacks pnpm (lean Docker images) or build output already exists — otherwise first start tries to build the web UI and fails on tooling.
4. Verify: `curl -s http://<host>:<port>/api/status -H "Authorization: Bearer $TOKEN"` → JSON with `"version"` means ready.
5. Keep it alive the way the host already manages processes: a compose service with `restart: unless-stopped` (Docker), systemd/launchd, or tmux. `docker compose up -d` adding a NEW service does not restart existing containers.

## Docker compose service shape (copy & adapt)

```yaml
  hermes-serve:
    image: <same image as the existing install>
    container_name: hermes-serve
    restart: unless-stopped
    user: "<same uid:gid as the existing agent writes>"
    ports:
      - "127.0.0.1:<hostport>:<containerport>"
    environment:
      HERMES_DASHBOARD_SESSION_TOKEN: "<token>"
    command: ["<path-to-hermes>", "serve", "--host", "0.0.0.0", "--port", "<containerport>", "--skip-build"]
    volumes:
      - <same HERMES_HOME volume as the existing agent>
```

Bind rules inside Docker: bind `0.0.0.0` IN-container (docker-proxy connects from the bridge IP, so a loopback-bound server never sees it) but publish to `127.0.0.1` on the host — net effect: reachable only from the Windows host, not the LAN. Mount the SAME data volume as the existing agent so Desktop shares config, keys, sessions, memory.

## Desktop side

Settings (Ctrl+,) → Gateways → Add connection → kind **Remote gateway** → Name (unique, shown everywhere) + Gateway URL + Auth = **Session token** (paste; leave blank on later edits to keep saved token) → Save → **Test** → wait for "Reachable". Bot Mode appears as the Bots tab once a connection is registered.

## Pitfalls

- There is NO UI-only Desktop download (docs: "There is no separate remote-only Desktop download"): Windows/macOS packages bundle agent + Python + dependencies. Reassure objecting users with the mechanism: as a remote client the bundled core stays inert — it never starts a local gateway unless a "This device" profile is opened, and it writes nothing into the remote HERMES_HOME; the cost is disk space only.
- "Connection test failed" = backend down/URL wrong/port closed. "HTTP reachable but the WebSocket fails" = token stale or wrong (e.g. rotated on the server but not re-pasted); fix by re-entering the token, not by restarting.
- After rotating `HERMES_DASHBOARD_SESSION_TOKEN`, every saved Desktop copy breaks until the new token is pasted — tell the user before rotating.
- Treat the token as a password: it grants full agent control. Keep the host-side publish on 127.0.0.1; for access from other machines use Tailscale/tunnel, never a router port-forward.
- Bot Mode management UI exists ONLY in the Desktop app — the Web Dashboard has no Bots section, but Bots still work via CLI (`hermes -p <bot> chat`) and routines (`hermes cron list`).
- The app's own 'Local' connection kind requires Hermes installed on the app's machine; that is exactly what the Remote kind avoids.
