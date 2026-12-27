# Contributing

These are one person's dotfiles, for WSL and for devbox containers. Feel free to copy anything. Fixes are welcome as pull requests;
new tools and preferences probably aren't, unless we talked about them first.

1. Fork, clone, and look at [AGENTS.md](AGENTS.md): it describes the structure and the conventions, for people too.
2. Make your change on a branch. `./check.sh` must pass; it needs `shellcheck`, `gitleaks` and `jq`.
3. If you touched `setup.sh` or `validate_setup.sh`, run `./verify.sh` as well. It uses a throwaway home, not yours.
4. In the commit body, write one line per change: the git history is the change record. Say in the pull request what you
   tested, and on which system.

This repo is public. Never commit keys, tokens, or details about your machines and projects.
