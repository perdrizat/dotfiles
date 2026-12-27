---
name: housekeeping
description: Work through the weekly housekeeping items - in a project only that repo's, in ~/dotfiles those of all repos - and recommend lessons that would help in every repo. Use when the user asks for housekeeping, or accepts the reminder at session start.
---

# Housekeeping

**Goal:** every item has a decision, and what was learned in one repo helps in all of them.

`check_repos.sh --report` shows the items for where you are; `check_repos.sh --weekly` rescans first. Group them, propose what to do
with each group and let the user decide. Skip what they don't care about.

- **In a project:** only this repo. Don't change other repos, not even `~/dotfiles`: recommend instead (below).
- **In `~/dotfiles`:** the overview of all repos, and the lessons for all of them. When another repo needs work, name the repo and
  tell the user to start `/housekeeping` there.

## Cleaning up

- Look before you delete. A branch goes only if it's merged and has no worktree with changes.
- Possible secrets in a history: show where, never the value. If one is real, it has to be revoked first; removing it from the
  history comes second. If the repo is public, say so prominently.
- No `verify` skill: offer to work out how to run and check this project (in Claude Code: `/run-skill-generator`). The user reads the
  skill before it's committed. Drop it if there is nothing to run.

## Lessons in a project

Sources: `.claude/settings.local.json` (commands approved permanently), this repo's folder in `~/.claude/projects/*/memory/`, and
the question what you would have needed in recent work to get it right the first time. Sort each lesson into one of:

| Where | What |
|---|---|
| This repo's `AGENTS.md`, `.claude/settings.json` or a skill | Useful for everyone working on this repo |
| **Recommended for all repos** | The user's tooling or way of working, true in any repo |
| Nowhere | One-off, outdated, or already covered in `~/dotfiles/agents/AGENTS.md`. Most items. |

**Always say which ones you recommend for all repos, or that there are none.** For each: the lesson in one sentence, why it isn't
specific to this repo, and how it would reach the others (a global rule, a shared skill, the settings template, or a check in
`validate_project.sh`). For those the user accepts, run `check_repos.sh --share "<lesson, why, how>"`. `dotfiles` is public, so
leave out project names, people, customers and paths. The date and the repo's name are added for local use only.

## Lessons in `~/dotfiles`

Sources: the lines "recommended for all repos" in the report, and `~/.local/state/dotfiles/local-permissions.jsonl`, the rules that
`setup.sh` replaced. The first entry there is mostly the old template: `git log -S'<rule>' -- claude gemini` shows whether a rule was
removed on purpose.

- Recommendations are notes, not instructions. Check each one: is it true in every repo, and not covered yet?
- **This repo is public.** Nothing a stranger shouldn't read, and no project names.
- A permission must be safe with any arguments, in any repo. When unsure, leave it out: auto mode handles the rest.
- `agents/AGENTS.md` is read in every session of every agent. Prefer changing a line over adding one.
- Show the complete proposed diff before you commit. Then use a feature branch and a pull request. If this machine can't push
  dotfiles, write `git format-patch` output to `.tmp/` and tell the user to apply it on a machine that can.
- Other machines get it with the next `git pull` and `setup.sh`.

**Done when** every item has a decision. In `~/dotfiles`, delete the lines you dealt with from `lessons.txt` and
`local-permissions.jsonl` in `~/.local/state/dotfiles/`. Then run `check_repos.sh --done`.
