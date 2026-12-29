---
name: verify
description: Prove that a change to these dotfiles works - run setup.sh twice in a throwaway home, then validate_setup.sh, and try the git hooks in a throwaway repo. Use after changing setup.sh, validate_setup.sh, lib/, templates, hooks or skills.
---

# Verify dotfiles

1. `./check.sh` must pass.
2. `./verify.sh` runs the working tree's `setup.sh` twice in a throwaway home, then `validate_setup.sh`. The second run must
   change nothing. It downloads nothing and doesn't touch the real home. This acts like a container, without sudo.
3. For a change to how existing machines are upgraded, or to anything behind `CAN_SUDO`, also run what CI runs:
   `SUDO=1 TOGGLES="SSH_YUBIKEY=true" ./verify.sh origin/main`. It sets up that version first, then upgrades it like a host with
   sudo. Another older commit works too. In WSL that tests WSL: add `NO_WSL=1` to test a VM, the only kind with Claude's sandbox.
4. **Read the validator's list, exit 0 doesn't cover it.** The exit code is only about `setup.sh`. Expected here: `~` for Linear, pi
   auth and `~/cyber-start`. With `SUDO=1` also `x` for socat, npiperelay, the agent relay, bubblewrap and Claude's sandbox,
   where the machine doesn't have them. Anything else comes from your change.
5. For a change to `git-hooks/`, run this from the repo root. It uses a throwaway repo and remote:

   ```bash
   export CLAUDECODE=1   # act as an agent
   t=$(mktemp -d); git init -q --bare "$t/r.git"; git init -q -b main "$t/w"
   g() { git -C "$t/w" -c core.hooksPath="$PWD/git-hooks" "$@"; }
   g remote add origin "$t/r.git"
   g commit -q --allow-empty -m "test: no body"; echo "no body: $? (want 1)"
   g commit -q --allow-empty -m "test: body" -m "- one change"; echo "with body: $? (want 0)"
   g push -q origin main; echo "first push creates main: $? (want 0)"
   g commit -q --allow-empty -m "test: second" -m "- one change"
   g push -q origin main; echo "push to main: $? (want 1)"
   g push -q origin main:feat/x; echo "push to a branch: $? (want 0)"
   rm -rf "$t"
   ```

It can't cover real sudo, the YubiKey relay, Claude's sandbox on a VM, nor the installers. Say so, and give the user the commands to
run there.
