# Security

This repo is public, and its code runs on every machine that uses it. A bad change here reaches all of them.

## Report a problem

Privately, never in a public issue or pull request:
[report a vulnerability](https://github.com/perdrizat/dotfiles/security/advisories/new). You need a GitHub account, nothing else.
Say which file is affected and how to reproduce it. This is a one-person project, so there is no guaranteed response time.

Only the current `main` is supported.

## What we protect

- **The machines this runs on.** Worst case: a bad change to `main` runs as the user on all of them, with sudo on some.
- **The secrets on them,** and through those the GitHub repos and paid accounts.
- **The owner's privacy:** this repo is public, and so is its history.

Secrets stay on the machine. The files that hold them are ignored by git or lie outside the repo:

| Secret | Where |
|---|---|
| GitHub token | `~/.config/gh/hosts.yml`, in plain text. Its small scope is the protection, see [AGENTS.md](../AGENTS.md#github-access) |
| Venice API key | `~/.pi/agent/auth.json` |
| Linear API key | `~/.gemini/config/mcp_config.json` |

To replace one: revoke it at the provider, create a new one, then sign in again with the tool that uses it.

## Who and what we trust

- **The owner,** who alone merges to `main`.
- **GitHub, and the vendors whose tools `setup.sh` installs.** Their installers and packages run with the user's rights.
- **Agents: to do the work, not to decide.** They make mistakes, and text they read can mislead them.
- **Not trusted:** websites, issues, pull requests from others, logs and other repos. Agents read all of these.

## Threats

Worst first.

| Threat | Our answer |
|---|---|
| Someone, or a misled agent, gets a harmful change into `main`, and every machine runs it | Prevent: `main` has a ruleset and needs a pull request, the owner merges (P4), and the CI token can only read (P5) |
| A misled agent misuses the secrets or files it can reach | Limit: one project per environment (D1), secrets with a small scope and an end date |
| A vendor or package is taken over, and `setup.sh` installs it | Limit: npm packages must be at least 7 days old, and GitHub Actions are pinned (P5). Installers run as the vendor publishes them |
| A secret or private detail ends up in this public repo | Prevent: secret scans (P1) and a review of everything that comes from a machine (P2, P3) |
| A setup mistake leaves a machine less protected than it seems | Prevent: the stricter setting in doubt (P6), and `validate_setup.sh` reports what differs |

## What we don't defend against

- **An agent or program that wants to do harm, inside its own environment.** The git hooks and permission rules prevent mistakes, not
  intent: `--no-verify` skips the hooks, and the rules are no sandbox. The environment is the boundary (D1).
- **An agent in WSL that reaches for Windows** (D2).

## Principles

- **P1:** No secret is committed in plain text. `check.sh` and the pre-push hook scan with gitleaks.
- **P2:** Nothing in the repo describes the owner's machines or projects in detail, or an unfixed weakness.
- **P3:** Nothing is copied from a machine into this repo without a review.
- **P4:** Agents reach `main` only through a pull request that the owner merges.
- **P5:** GitHub Actions are pinned to a commit, and the workflow token can only read.
- **P6:** In doubt, the stricter setting. A machine without sudo is a devbox container, WSL is recognised, and everything else is
  set up as a VM, with Claude's sandbox on.

## Decisions

- **D1: The environment is the boundary, not the agent (2026-12-29).** One project per WSL distro or container, so that a mistake or a
  malicious instruction reaches one project. This covers every agent and tool in the same way. In WSL it holds for mistakes, not for
  intent: through Windows (D2), an agent can also reach the other distros.
- **D2: Agents in WSL may reach Windows (2026-12-29).** WSL mounts the Windows drives and can start Windows programs as the user. The
  YubiKey relay needs that, so it stays on, and the risk is accepted. Work where an agent must not reach Windows belongs in a
  container without a Windows mount and without the Docker socket.
- **D3: Claude's Bash sandbox isn't used in WSL (2026-12-29).** It covers only the shell commands of one agent, and Claude's docs
  say it isn't a security boundary. It also broke projects' own checks: no DNS, placeholder files in the repo, `.env.example`
  unreadable. Look at this again if WSL has to be separated from Windows, or if a sandbox covers all agents. This doesn't cover VMs,
  which keep the sandbox (`CLAUDE_SANDBOX`, see P6).

What follows from them:

- **Every agent can read what the user can read in the same environment,** and send it anywhere. The permission rules stop the
  obvious ways, not a script. So each secret there needs a small scope and an end date, and production secrets don't belong there.
- **The `docker` group (`INSTALL_DOCKER`) is as good as root** in that environment, without a password.
- What an agent can't do alone: push over SSH, which needs a touch of the YubiKey.
