# Dotfiles

Personal dotfiles for WSL and devbox containers, managed with GNU Stow. `setup.sh` deploys and upgrades, `validate_setup.sh`
checks. **This repo is public, and its code runs on every machine.**

Read this before you change what it covers, and update it in the same pull request: [docs/SECURITY.md](docs/SECURITY.md) (threat
model, principles, decisions, where secrets are kept).

## Commands

- `./check.sh`: the check command (syntax, shellcheck, JSON, gitleaks). CI runs the same.
- `./verify.sh`: runs `setup.sh` twice in a throwaway home, then `validate_setup.sh`. `./verify.sh origin/main` tests the upgrade
  from that version. Exit 0 doesn't cover what `validate_setup.sh` lists: read it.
- The `verify` skill (`.claude/skills/verify/SKILL.md`): which of these to run for which change, what is expected to fail, and how
  to try the git hooks.
- `validate_setup.sh || ./setup.sh`: what the user runs on real machines. Don't run `setup.sh` on the real home unless asked.

## Conventions

These override the global instructions (`agents/AGENTS.md`):

- **No TDD, no `test_*.sh` files.** Use the commands above.
- **Three kinds of machine:** WSL and VMs have sudo, containers don't (`CAN_SUDO` and `IS_WSL` in `setup.sh`). Every change must work
  on all of them.
- **`setup.sh` upgrades existing machines, and a second run changes nothing.** `validate_setup.sh` must notice the old state, and
  must not fail for something `setup.sh` can't fix.
- **`setup.sh` changes no other repo.** `check_repos.sh` finds repos that need work, `validate_project.sh` explains,
  `init_project.sh` fixes one repo when the user runs it there.
- **Write through links.** Files in the home may be symlinks or hardlinks: compute the new content and write it with `>`. No `sed -i`,
  no `mv tmp target`. Exception: atomic publishing of a cache that is never linked (`claude_status.sh`).
- **One-time migrations** get a comment with the date, and are deleted after 3 months.
- Tools in `bin/bin` are on the `PATH`: call them by name.

## Structure

Top-level folders are stow packages, linked into `$HOME`. New ones are picked up automatically. Exceptions (`STOW_SKIP`):

| Folder | What it is |
|---|---|
| `agents/` | Global instructions for all agents, linked as `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.gemini/GEMINI.md`, `~/.pi/agent/AGENTS.md` |
| `skills/` | Skills for all agents, linked one by one into `~/.claude/skills` and `~/.agents/skills` (read by agy and pi) |
| `git-hooks/` | Global git hooks (`core.hooksPath`): push guard, secret scan, commit message check |
| `docs/` | Docs about this repo |
| `lib/` | `repo.sh`: which repos are ours, HTTPS or SSH |
| `claude/`, `pi/`, parts of `gemini/`, `gh/` | Templates. The apps rewrite these files, so `setup.sh` deploys a local copy |

`.setup.conf` holds the machine's toggles and is ignored by git. Missing keys are added from `.setup.conf.template`.

## Things that aren't obvious

- **`setup.sh` is piped from curl on new machines,** so everything before the clone must be self-contained. `validate_setup.sh`
  sources its first part.
- **Agent settings:** the template owns permissions, hooks and policy keys, and replaces the local ones. Local lessons come back
  through `/housekeeping`, with a review, because this repo is public.
- **Claude's sandbox (`CLAUDE_SANDBOX`) is only used on VMs.** WSL goes without it on purpose, see
  [docs/SECURITY.md](docs/SECURITY.md#decisions).
- **pnpm in Claude's sandbox** needs two lock folders in `/run/user/<uid>` and a fixed store (`pnpm_lock_dirs` in `setup.sh`). The
  folder names are pnpm's internal ones: if pnpm fails with `STORE_DIR_OPEN_OPERATION_LOCK`, look there first.
- **Node LTS is always installed, before any agent.** Without Node on the `PATH`, an agent's installer brings its own copy.
- **`fnm env` isn't used:** it needs a writable `/run/user/<uid>`, which some machines don't have.
- **pi's `defaultModel` is a bare model ID,** without the provider. A `venice/` prefix matches nothing.
- **A static IPv6 address in `wsl.conf` breaks mirrored networking.** Don't bring it back; diagnose with `check_ipv6.sh`.

## GitHub access

- `GIT_HTTPS` in `.setup.conf` decides for all project repos on a machine: HTTPS with the `gh` token (agents can push branches), or
  SSH (only the user can, with a YubiKey touch). `dotfiles` itself uses SSH wherever `SSH_YUBIKEY` is on.
- **Token:** fine-grained, one per machine, 30–90 days, only the repos worked on there. Contents, pull requests and issues:
  read and write. Never Administration or Workflows. Leave `dotfiles` out, except where it is maintained without a YubiKey.
- `gh` stores it in plain text in `~/.config/gh/hosts.yml`, so its small scope is the protection. Never `export GH_TOKEN`.
- A token that can push a branch can also push `main` and merge. The push guard prevents mistakes, not intent. Public repos can
  import the ruleset `lib/protect-main.json`, see [CONTRIBUTING.md](CONTRIBUTING.md#protect-main-in-your-own-repos). For
  private repos GitHub charges for that.

`CHANGELOG.md` is a frozen archive up to 2026-12-27. Since then the commit bodies are the record: `git log`.
