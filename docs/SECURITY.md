# Security

This repo is public, and its code runs on every machine that uses it. A bad change here reaches all of them.

## Report a problem

Privately, never in a public issue or pull request:
[report a vulnerability](https://github.com/perdrizat/dotfiles/security/advisories/new). You need a GitHub account, nothing else.
Say which file is affected and how to reproduce it. This is a one-person project, so there is no guaranteed response time.

Only the current `main` is supported.

## Requirements

- **R1:** No secret is committed in plain text. `check.sh` and the pre-push hook scan with gitleaks.
- **R2:** Nothing in the repo describes the owner's machines or projects in detail, or an unfixed weakness.
- **R3:** Nothing is copied from a machine into this repo without a review.
- **R4:** Agents reach `main` only through a pull request that the owner merges.
- **R5:** GitHub Actions are pinned to a commit, and the workflow token can only read.

## Secrets

These stay on the machine. Files that hold them are ignored by git or lie outside the repo.

| Secret | Where |
|---|---|
| GitHub token | `~/.config/gh/hosts.yml`, in plain text. Its small scope is the protection, see [AGENTS.md](../AGENTS.md#github-access) |
| Venice API key | `~/.pi/agent/auth.json` |
| Linear API key | `~/.gemini/config/mcp_config.json` |

To replace one: revoke it at the provider, create a new one, then sign in again with the tool that uses it.

## What the protections can't do

- The git hooks prevent mistakes, not intent: `--no-verify` skips them.
- The agents' permission rules are no sandbox. On hosts Claude's sandbox is added (`CLAUDE_SANDBOX`), a container is its own.
