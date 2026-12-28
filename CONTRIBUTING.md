# Contributing

These are one person's dotfiles, for WSL and for devbox containers. Feel free to copy anything. Fixes are welcome as pull requests;
new tools and preferences probably aren't, unless we talked about them first.

1. Fork, clone, and look at [AGENTS.md](AGENTS.md): it describes the structure and the conventions, for people too.
2. Make your change on a branch. `./check.sh` must pass; it needs `shellcheck`, `gitleaks` and `jq`.
3. If you touched `setup.sh` or `validate_setup.sh`, run `./verify.sh` as well. It uses a throwaway home, not yours.
4. In the commit body, write one line per change: the git history is the change record. Say in the pull request what you
   tested, and on which system.

Found a security problem? Report it privately, see [docs/SECURITY.md](docs/SECURITY.md#report-a-problem).

This repo is public. Never commit keys, tokens, or details about your machines and projects.

## Protect `main` in your own repos

Once per public repo, by hand: a script would need a token with Administration rights, which could also remove the protection.

1. Get the ruleset file: [lib/protect-main.json](lib/protect-main.json), with the download button, or from your clone.
2. In the repo on GitHub: **Settings → Rules → Rulesets → New ruleset → Import a ruleset**, and choose the file.
3. It requires a CI job named `check`. If the repo has none, remove **Require status checks to pass**, or nothing can be merged.
4. Click **Create**, then run `validate_project.sh` in the repo. It should say that `main` has a ruleset.

The ruleset requires a pull request without approvals (you can't approve your own), and blocks force pushes and deletion. Nobody
can bypass it, because an agent's token acts as you.

**Private repos:** on GitHub's free plan the ruleset can be created but isn't enforced. The push guard still applies there.
