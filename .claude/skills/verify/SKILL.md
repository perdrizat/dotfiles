---
name: verify
description: Prove that a change to these dotfiles works - run setup.sh twice in a throwaway home, then validate_setup.sh. Use after changing setup.sh, validate_setup.sh, lib/, templates, hooks or skills.
---

# Verify dotfiles

1. `./check.sh` must pass.
2. `./verify.sh` runs the working tree's `setup.sh` twice in a throwaway home, then `validate_setup.sh`. The second run must
   change nothing. It downloads nothing and doesn't touch the real home.
3. For a change to how existing machines are upgraded, also run `./verify.sh <old commit>`: it sets up that version first.

It can't cover WSL (sudo, YubiKey relay, Claude's sandbox), nor the installers. Say so, and give the user the commands to run there.
