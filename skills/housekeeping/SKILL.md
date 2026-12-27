---
name: housekeeping
description: Work through the weekly housekeeping report for all repos, and share locally learned lessons (approved permissions, memory notes) with all machines through dotfiles. Use when the user asks for housekeeping, or accepts the reminder at session start.
---

# Housekeeping

**Goal:** the report is dealt with, and what was learned in one repo helps in all of them.

Start with `check_repos.sh --weekly`, then `check_repos.sh --report`. Group the items, propose what to do with each group
and let the user decide. Skip what they don't care about.

## Cleaning up

- Look before you delete. A branch goes only if it's merged and has no worktree with changes.
- Possible secrets in a history: show where, never the value. If one is real, it has to be revoked first; removing it from the
  history comes second. If the repo is public, say so prominently.
- `init_project.sh` changes files in that repo, so run it only in repos the user names, and leave the result for review.

## Sharing lessons

Sources, in all of the user's own repos:

- `.claude/settings.local.json`: commands the user approved permanently
- `~/.local/state/dotfiles/local-permissions.jsonl`: rules that `setup.sh` replaced. The first entry on a machine is mostly
  the old template: `git log -S'<rule>' -- claude gemini` in `~/dotfiles` shows whether a rule was removed on purpose.
- `~/.claude/projects/*/memory/`: corrections and preferences

Sort each into one of:

| Where | What |
|---|---|
| `~/dotfiles`: settings template, `agents/AGENTS.md`, or a skill | Useful in every repo |
| That repo's `AGENTS.md` or `.claude/settings.json` | Useful for everyone working on that repo |
| Nowhere | One-off, outdated, or already covered. Most items. |

- **`dotfiles` is public.** Leave out project names, people, customers, paths and anything a stranger shouldn't read.
- A permission must be safe with any arguments, in any repo. When unsure, leave it out: auto mode handles the rest.
- `agents/AGENTS.md` is read in every session of every agent. Prefer changing a line over adding one.
- Show the complete proposed diff before you commit. Then use a feature branch in `~/dotfiles` and a pull request. If this
  machine can't push dotfiles, write `git format-patch` output to `.tmp/` and tell the user to apply it on a machine that can.

**Done when** every item has a decision. Then delete the lines you dealt with from `local-permissions.jsonl` and run
`check_repos.sh --done`.
