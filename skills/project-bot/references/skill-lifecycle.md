# Skill lifecycle of the project-scoped bot

A supplement to step 5 of SKILL.md. Read when the bot is asked to save a process itself, when a skill-creation nudge arrives, or when the curator needs checking.

## Create/edit mechanism

- `skill_manage` is the only tool: `create` (a new process), `patch` (preferred for edits — only the changed part goes into the tool call, saving tokens), `write_file` (auxiliary files under `references/`), `remove_file`, `delete`. By default `skills.write_approval` is off → the agent writes directly; if enabled, ask the user first.
- Skills created by the agent carry the provenance `created_by: agent` → they automatically fall under curator management.
- Nudge `skills.creation_nudge_interval: 15` (set explicitly at initialization): after ~15 turns the system prompts to consider saving a skill. Worth saving: repeated multi-step workflows, errors/dead-ends with a found fix, the user changing how things are done. Not worth saving → skip it; **creating an empty skill just to answer the nudge is forbidden**.
- `/learn <docs|repo|URL|a process just walked through>`: the agent collects, distills, then saves via `skill_manage`. Large sources → a thin `SKILL.md` + topic-based `references/`; a reference only costs tokens when opened.
- Skill content = lessons, not logs: the process in order, runnable commands/tool calls, the shape of the result, pitfalls each with a one-line reason. No issue/PR numbers, dates, or chat quotes in the skill body. Secrets and unverified figures are forbidden; every claim carries a file/session path.

## Curator (maintenance only, no creativity)

- `hermes -p <name> curator status`: status, last run, pinned/unmanaged skills.
- Agent-created skills: `use_count`/`view_count`/`patch_count` increment when the skill is loaded/opened/edited; stale after 14 unused days, archived after 30 (moved into `.archive/`, with backup/restore — never permanently deleted). Referenced + pinned cronjobs are exempt.
- LLM consolidation (merging overlapping skills into an umbrella) defaults to `false`; enable with `curator.consolidate: true` or `hermes curator run --consolidate` — it consumes the aux model, and the user must be asked because of the cost. `curator run --dry-run` previews it.
- The 3 foundation skills (`opencode`, `project-bot`, `hermes-agent`) hand-copied from `/opt/data/skills/autonomous-ai-agents/` are `unmanaged` (no `created_by: agent` provenance): the curator will not stale/archive them on its own. Don't run `curator adopt` unless you want them auto-transitioned. When the canonical copy changes, manually re-copy all 3 into `profiles/<name>/skills/`; do the same for `templates/SOUL.md` already applied to the old bot's SOUL.

## Boundary with the coordination role

Self-developing skills is meta-work, not a task: `skill_manage` must not replace reading/writing project files, running experiments, or committing — those still belong to OpenCode in a separate session. A new skill only stores reusable coordination/verification/reporting approaches, together with evidence.
