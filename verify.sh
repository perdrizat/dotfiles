#!/bin/bash
# verify.sh — Run the working tree's setup.sh twice in a throwaway home, then validate_setup.sh.
# Installers, sudo and the network are replaced by stand-ins, so nothing is downloaded and the real home isn't touched.
#
# Usage: verify.sh [old-commit]     with old-commit: set that version up first, then upgrade (what `git pull` + setup.sh does)
#        SUDO=1 verify.sh           act like a host with sudo (WSL); sudo itself does nothing
#        KEEP=1 verify.sh           keep the throwaway home and print its path
#        TOGGLES="SSH_YUBIKEY=true GIT_HTTPS=false" verify.sh     override .setup.conf

set -uo pipefail
SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
OLD=""; if [ -n "${1:-}" ]; then OLD=$(git -C "$SRC" rev-parse --verify "$1^{commit}") || exit 1; fi
H=$(mktemp -d); mkdir -p "$H/shim" "$H/.local/bin"
[ -n "${KEEP:-}" ] && echo "home: $H" || trap 'rm -rf "$H"' EXIT

export HOME="$H" GIT_CONFIG_SYSTEM=/dev/null XDG_STATE_HOME="$H/.local/state"
unset CLAUDECODE XDG_CONFIG_HOME GIT_CONFIG_GLOBAL
touch "$H/.bashrc" "$H/.profile"

# Stand-ins. curl fails like an offline machine; the rest succeed and do nothing.
for c in fnm npm claude agy pi gh; do printf '#!/bin/bash\nexit 0\n' > "$H/shim/$c"; done
printf '#!/bin/bash\necho "2.1.300 (Claude Code)"\n' > "$H/shim/claude"
printf '#!/bin/bash\nexit 22\n' > "$H/shim/curl"
printf '#!/bin/bash\nexit 1\n' > "$H/shim/powershell.exe"  # wsl_ssh_agent.sh would really change Windows
cat > "$H/shim/gh" <<'GH'
#!/bin/bash
case "$*" in
    "config get git_protocol"*) sed -n 's/^git_protocol: //p' "$HOME/.config/gh/config.yml" ;;
    *) exit 0 ;;
esac
GH
# Always replaced, so that this never changes the machine it runs on. Without SUDO=1 it acts like a container.
printf '#!/bin/bash\nexit 0\n' > "$H/shim/sudo"
if [ -n "${SUDO:-}" ]; then unset NO_SUDO; else export NO_SUDO=1; fi
chmod +x "$H"/shim/*
export PATH="$H/shim:$H/bin:$PATH"

# A clone whose newest commit is the working tree, uncommitted changes included
git clone -q "$SRC" "$H/dotfiles" 2>/dev/null
cd "$H/dotfiles" || exit 1
git remote set-url origin https://github.com/perdrizat/dotfiles.git
git config user.name verify; git config user.email verify@example.com
new_tree() {
    git -C "$SRC" ls-files -co --exclude-standard -z | (cd "$SRC" && while IFS= read -r -d '' f; do [ -e "$f" ] || [ -L "$f" ] && printf '%s\0' "$f"; done) \
        | tar -C "$SRC" --null -T - -cf - > "$H/tree.tar"
    git ls-files -z | xargs -0 rm -f
    find . -depth -type d -empty -not -path "./.git/*" -delete  # as git does when a pull removes files
    tar -xf "$H/tree.tar"
    git add -A && git commit -q --no-verify --allow-empty -m "working tree"
}
new_tree
new=$(git rev-parse HEAD)
git update-ref refs/remotes/origin/main "$new"; touch .git/FETCH_HEAD

conf() { printf '%s\n' INSTALL_CLAUDE=true INSTALL_ANTIGRAVITY=true INSTALL_PI=true 'PI_PACKAGES=""' SSH_YUBIKEY=false ${TOGGLES:-} > .setup.conf; }
snapshot() { (cd "$H" && find . \( -path ./dotfiles/.git -o -path ./shim -o -name tree.tar \) -prune -o \( -type f -o -type l \) -print | sort | while IFS= read -r f; do
    if [ -L "$f" ]; then echo "$f -> $(readlink "$f")"; else echo "$f $(md5sum < "$f")"; fi; done; git -C dotfiles status --porcelain; git -C dotfiles config --get remote.origin.url); }
run() { VENICE_API_KEY='' setsid -w bash ./setup.sh </dev/null 2>&1; }

if [ -n "$OLD" ]; then
    git checkout -q "$OLD" || exit 1
    conf; echo "== setup of ${OLD:0:7}"; run | grep -E "WARNING|rror" 
    git checkout -q "$new" || { echo "x the upgrade can't be checked out"; exit 1; }
fi
[ -f .setup.conf ] || conf
rc=0
echo "== 1st run"; run || rc=1
snapshot > "$H.1"
echo "== 2nd run"; run | grep -vE '^$|Setup complete|update packages|validate_setup|^WARNING: (no sudo|could not put)|not authenticated|New PAT|gh auth|API key|agy mcp|pi (and|auth)|Restart existing|bashrc'
snapshot > "$H.2"
if diff "$H.1" "$H.2"; then echo "✓ the 2nd run changed nothing"; else echo "x the 2nd run changed something (above)"; rc=1; fi
rm -f "$H.1" "$H.2"
echo "== validate_setup.sh: everything that isn't ✓"
bash bin/bin/validate_setup.sh | sed 's/\x1b\[[0-9;]*m//g' | grep -E ' (~|x) |^  +(#|[(a-z].*[a-z])' | grep -v '✓'
[ -z "$(git status --porcelain)" ] || { echo "x setup.sh changed files in the repo:"; git status --short; rc=1; }
exit $rc
