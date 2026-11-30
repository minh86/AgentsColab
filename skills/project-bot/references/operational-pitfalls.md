# Operational pitfalls — lessons from real runs (distilled from the first project bot)

Topic depth for the "Compiled pitfalls" section in SKILL.md. Read when the matching situation arises; no need to load it every session.

- `model.default` carries a vendor prefix → doctor errors + chat "Gateway disconnected".
- The bot chats via WebUI but the workspace is `/workspace` → leftover `last_workspace.txt` or an old session still open.
- Docker-mounted repo is root-owned + gateway HOME=/opt/data: `safe.directory = *` must live in **`/opt/data/.gitconfig`** (the dispatcher's HOME), not `/opt/data/home/.gitconfig` nor `/home/hermes/.gitconfig`.
- A wrapper is not on the default PATH → `export PATH="$HOME/.local/bin:$PATH"` when calling `<name>` directly.
- Worktrees leave `__pycache__`/.pyc behind after `py_compile` — clean up before merging.
- The bot's python3 has no numpy → compute with the stdlib (`math`, `csv`, `json`) or delegate to OpenCode; large analyses belong to OpenCode.
- The agent's write root is `/opt/data` — never write directly into project directories on the mount (e.g. `/workspace/<name>`) with the patch/write_file tools; use `terminal` when the user allows.
- **In-domain val ≠ real test** (settled 19/11): the synthetic val is a sanity/selection filter, not a mechanism to withhold testing; every trained variant MUST be tested, one measurement per variant, no sweeping against the test.
- **The fused report must come with each voter standalone** on the same test + verify `rrf1_eq_plain_argmax` in the same run; only claim fusion gains with the numbers side by side, grouped as Air/Grd/Sea + macro.
- **Never dispatch a new GPU job while another is running** — wait for completion (the watcher follows the real artifact/marker file from the log, never guessing by string; test one 30–60s loop before committing to a long wait). For long training jobs compute the ETA from the first ≥10 steps; kill + report immediately if it exceeds the cap.
- **Ship training via nohup + a chain script** (setup→smoke→train→embed→test + asserts) in a single script; never occupy GPU0 while GPU1 has a user job.
- **Continued fine-tuning at small lr → near-identical embeddings (cos ≈ 0.999), fusion repeats by-bit** — measure cosine(new vs original) on 256 samples; if the change is <0.01, new signal requires re-initializing the LoRA or a larger lr.
- **RRF/fusion grids: multiplying ALL weights by a constant → argmax is invariant** — filter degenerate configs before reporting the config count.
- **User asks for a job while the card is busy → package a QUEUE LAUNCHER** that polls nvidia-smi and launches by itself; absolutely never preempt/kill user jobs.
- **Interim numbers in the log are a running count in processing order** (heavy groups processed last drag the accuracy downward) — only report when the jsonl reaches the full n.
- **VAST LESSON — every infra operation is done by OpenCode:** create instance, check logs, ssh, adjust; whichever session created the instance, resume THAT session for checks/remote work (it keeps the right key/onstart/log paths). The bot only does static lookups when aggregating reports.
- **Renting cloud GPU:** read AGENTS.md first; verify the key with the free command; confirm `is_bid=0` right after the PUT; use live prices; on-demand if the script has no resume; spend guard at 75–95%; no secrets embedded in the instance; baseline taken from the train script; **upload checkpoints while training runs**; `onstart` (not `onstart_cmd`); smoke PASS → keep training on the SAME instance; **never destroy an instance before checkpoints are confirmed safe** (uploader retries ~120s); real images never go on the rented machine.
- **API key verification:** never put a literal `***` in the auth header — use a real shell variable.
- **Fixing a mis-dispatched briefing:** kill the background client IMMEDIATELY, resume the CORRECT session (`-s ses_<id>`) with a self-contained CORRECTION prompt (first STOP the old direction, list what replaces it / stays, repeat the context).
- **Reports MUST be complete** (user complained twice): micro/macro + per-group + per-class, baselines on the same subset, answer distribution, reorder stability, speed; if numpy is missing locally, run the analysis on the GPU server over ssh, don't drop the baseline-computation block.
- **User settles "improve X > N%" → the bot opens survey→plan→execute on its own**, without asking step by step; stop to ask only when it costs money, touches a hard settlement, or results break unexpectedly. The plan must state that re-embedding is one-way ⇒ the old retrieval settlement is void; back up + re-verify.
- **User doesn't answer a clarification (timeout/skip):** state assumptions + reasons, pick the safest option (free/stable first), proceed; don't re-ask right away. Spend only with a clear budget, otherwise dry-run.
- **AGENTS.md is a SIGNPOST, not a notebook:** only hard constraints + the doc-pointer table + brief infrastructure; measurements/phases/lessons live in PLAN-*/results/. When trimming → grep cross-reference links across the repo (excluding `.worktrees`) and update the docs to point at the new location.
- **Git add for the project:** have OpenCode commit on a NEW branch off main; exclude private keys, npz/npy/safetensors, archives, files >5MB, `confusers_*.json`, `work_tmp/`, `.tmp_np/`, `.bot/`, safetensors adapters. After the commit report branch/hash/file count+size/exclusions + secret grep = empty; do NOT push without an order.
- **Packaging scripts for sharing:** grep `import` lines pulling in modules with credentials, rewrite them as inline env vars + `py_compile` + secret grep = 0; root-owned files (docker) → `.rootcopy` + chown/chmod then scp, no sudo.
- **Don't conclude "missing key" without reading AGENTS.md fully** — grep the topic before asking the user.
- **4096 server restart mid-session:** tasks may stop mid-Edit; resume the SAME session with a prompt that starts by re-reading the state of the file just edited + running end-to-end; nohup jobs survive ECONNRESET → poll the log instead of opening a new job.
- **Parallel sessions on the same repo** are only safe when the briefing declares the file regions being edited and mandates re-reading the file right before each patch.
