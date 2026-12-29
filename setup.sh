#!/bin/bash
# setup.sh — Bootstrap a fresh machine with dotfiles
#
# Must be self-contained: curl-piped before the repo exists.
# validate_setup.sh sources this file for the shared variables below.

DOTFILES_DIR="$HOME/dotfiles"

# --- Shared variables (also used by validate_setup.sh) ---
PREREQS=(git curl stow unzip)
APT_PACKAGES=(build-essential jq tmux shellcheck gitleaks)
STOW_SKIP=(.git agents claude pi lib git-hooks skills docs)
DOTFILES_SSH_REMOTE="git@github.com:perdrizat/dotfiles.git"
DOTFILES_HTTPS_REMOTE="https://github.com/perdrizat/dotfiles.git"
# Can this run install system packages? Probe the capability, not the environment: a devbox
# container ships no sudo (and NoNewPrivileges would defeat it anyway), while WSL and VMs have
# one that asks for a password — so `sudo -n true` would be wrong. Without sudo every apt/system
# step is skipped with a notice (the image provides those packages); everything else runs as usual.
# NO_SUDO=1 acts like a container on a machine that has sudo (verify.sh).
CAN_SUDO=false; [ -z "${NO_SUDO:-}" ] && command -v sudo >/dev/null 2>&1 && CAN_SUDO=true
# WSL itself, not a container on a WSL host. NO_WSL=1 acts like a VM (verify.sh).
IS_WSL=false
if $CAN_SUDO && [ -z "${NO_WSL:-}" ] && { [ -n "${WSL_DISTRO_NAME:-}" ] || grep -qi microsoft /proc/version 2>/dev/null; }; then IS_WSL=true; fi
# Claude's Bash sandbox needs these (CLAUDE_SANDBOX below). It is only used on VMs.
$CAN_SUDO && ! $IS_WSL && APT_PACKAGES+=(bubblewrap socat)
# In rootless devbox containers (CAN_SUDO=false), the container itself is the OS sandbox:
# auto-approve tools there (`always-proceed`), while interactive hosts keep `request-review`.
AGY_TOOL_PERMISSION="request-review"; $CAN_SUDO || AGY_TOOL_PERMISSION="always-proceed"
# Install the setup prerequisites if missing (apt update only in -update mode)
_missing_prereqs=()
for _cmd in "${PREREQS[@]}"; do command -v "$_cmd" >/dev/null 2>&1 || _missing_prereqs+=("$_cmd"); done
if [ ${#_missing_prereqs[@]} -gt 0 ]; then
    if $CAN_SUDO; then
        echo "Installing prerequisites: ${PREREQS[*]}" && sudo apt-get -qq update && sudo apt-get -qq install -y "${PREREQS[@]}"
    else
        echo "WARNING: no sudo — missing prerequisites not installed: ${_missing_prereqs[*]}"
    fi
fi

# Clone the repo if we aren't already in it
if [ ! -d "$DOTFILES_DIR" ]; then
    echo "Cloning dotfiles..."
    cd "$HOME" && git clone https://github.com/perdrizat/dotfiles.git
    cp "$DOTFILES_DIR/.setup.conf.template" "$DOTFILES_DIR/.setup.conf"
    echo "Customize $DOTFILES_DIR/.setup.conf, then run: bash ~/dotfiles/setup.sh"
fi
cd "$DOTFILES_DIR" || exit 1

# --- Prepare machine-specific config ---
# Path is overridable via DOTFILES_CONFIG so tests can drive toggles from a temp config.
CONFIG_FILE="${DOTFILES_CONFIG:-$DOTFILES_DIR/.setup.conf}"
[ ! -f "$CONFIG_FILE" ] && cp "$DOTFILES_DIR/.setup.conf.template" "$CONFIG_FILE"

#############################################################################################
#                                                                                           #
# you can stop copy-pasting and just run the dotfiles/setup.sh script to continue from here #
#                                                                                           #
#############################################################################################

# Self-heal the machine config before sourcing it — executed runs only, so that
# validate_setup.sh (which sources this file for shared variables) stays read-only.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    # Migrate the retired Gemini CLI toggle, preserving its value. Edited in memory and
    # written back via redirect — sed -i would rename a temp file over $CONFIG_FILE,
    # replacing its inode (and clobbering a symlinked DOTFILES_CONFIG into a regular file).
    if grep -q '^INSTALL_GEMINI_CLI=' "$CONFIG_FILE"; then
        _gem=$(grep '^INSTALL_GEMINI_CLI=' "$CONFIG_FILE" | tail -1 | cut -d= -f2 | awk '{print $1}')
        _gem=${_gem:-false}
        _conf=$(grep -v '^INSTALL_GEMINI_CLI=' "$CONFIG_FILE")
        if grep -q '^INSTALL_ANTIGRAVITY=' <<<"$_conf"; then
            [ "$_gem" = "true" ] && _conf=$(sed 's/^INSTALL_ANTIGRAVITY=.*/INSTALL_ANTIGRAVITY=true/' <<<"$_conf")
        else
            _conf+=$'\n'"INSTALL_ANTIGRAVITY=$_gem"
        fi
        printf '%s\n' "$_conf" > "$CONFIG_FILE"
        echo "Migrated config: INSTALL_GEMINI_CLI → INSTALL_ANTIGRAVITY=$_gem"
    fi
    # Migration 2026-12-29: the shared SSH key (SSH_LOCAL) is retired. The old line marks a machine that hasn't
    # migrated, so this runs once: WSL switches to the YubiKey relay, and can still turn it off afterwards.
    if grep -q '^SSH_LOCAL=' "$CONFIG_FILE"; then
        _conf=$(grep -v '^SSH_LOCAL=' "$CONFIG_FILE")
        if $IS_WSL; then
            _conf=$(sed 's/^SSH_YUBIKEY=[^[:space:]#]*/SSH_YUBIKEY=true/' <<<"$_conf")
        fi
        printf '%s\n' "$_conf" > "$CONFIG_FILE"
        echo "Migrated config: removed SSH_LOCAL, $(grep '^SSH_YUBIKEY=' <<<"$_conf" | tail -1 | grep -o '^[^[:space:]#]*')"
    fi
    # Append template keys missing from the machine config (with their defaults)
    while IFS= read -r _line; do
        [[ "$_line" =~ ^[[:space:]]*# || -z "${_line// }" ]] && continue
        _key="${_line%%=*}"
        if ! grep -q "^${_key}=" "$CONFIG_FILE"; then
            echo "$_line" >> "$CONFIG_FILE"
            echo "Added missing config key: $_key"
        fi
    done < "$DOTFILES_DIR/.setup.conf.template"
fi

# Defaults — overridden by .setup.conf; keeps all toggles bound even on partial configs
INSTALL_RUST=false; INSTALL_NODE=false; INSTALL_ICP=false; INSTALL_PYTHON=false
INSTALL_DOCKER=false; INSTALL_FF=false; INSTALL_FF_ESR=false; INSTALL_CHROME=false; INSTALL_CLAUDE=false; INSTALL_ANTIGRAVITY=false
INSTALL_PI=false; PI_PACKAGES="npm:pi-venice"
SSH_YUBIKEY=false; GIT_HTTPS=true; CLAUDE_SANDBOX=true
MORE_APT_PACKAGES=""
# shellcheck source=/dev/null
source "$CONFIG_FILE"
$IS_WSL && CLAUDE_SANDBOX=false  # whatever the config says, on purpose: docs/SECURITY.md

# When Antigravity is disabled, skip its stow package (agy skills + settings template) so
# neither setup nor validate provisions or flags agy config. Done after sourcing the config
# (so the toggle is known) and before the return below (so validate_setup.sh sees it too).
[[ "$INSTALL_ANTIGRAVITY" != true ]] && STOW_SKIP+=(gemini)

# git transport for dotfiles, and for the project repos (GIT_HTTPS): rules and reasons in lib/repo.sh.
source "$DOTFILES_DIR/lib/repo.sh"
set_git_protocols
if [[ "$DOTFILES_PROTOCOL" == ssh ]]; then
    DOTFILES_REMOTE="$DOTFILES_SSH_REMOTE"
else
    DOTFILES_REMOTE="$DOTFILES_HTTPS_REMOTE"
fi

# --- Agent settings ---
# The templates own the permission lists, hooks and policy keys: they replace the local ones, so a rule
# removed here disappears everywhere. All other local keys stay, and so does the chosen model.
# Rules worth sharing come back through /housekeeping, which reviews them; nothing is copied into this
# public repo by itself. The two functions print what the local file should contain; setup.sh writes it,
# validate_setup.sh compares.
CLAUDE_SETTINGS="$HOME/.claude/settings.json"
CLAUDE_TEMPLATE="$DOTFILES_DIR/claude/.claude/settings.json"
AGY_SETTINGS="$HOME/.gemini/antigravity-cli/settings.json"
AGY_TEMPLATE="$DOTFILES_DIR/gemini/.gemini/antigravity-cli/settings.json"

local_or_empty() { if [ -s "$1" ]; then cat "$1"; else echo '{}'; fi; }

# Claude's Bash sandbox, only on VMs: writes stay in the project and package caches, Windows drives and
# the remaining agent credentials are hidden, and nothing is retried unsandboxed (run it yourself with `! cmd`).
# gh's token stays readable, because gh and git push need it (see claude_settings_target).
# In containers the key isn't touched.
# pnpm keeps its locks outside the store, in /run/user/<uid> (or /tmp). Without write access there it can't
# install, or run a script after a dependency change. Only its two folders are opened, not all of /run/user:
# the sockets there lead out of the sandbox. .bash_extra creates them at login, because a reboot clears both places.
pnpm_lock_dirs() {
    local uid base; uid=$(id -u); base="/run/user/$uid"; [ -d "$base" ] || base=/tmp
    printf '%s\n' "$base/pnpm-store-operation-locks-$uid" "$base/pnpm-dir-locks-$uid"
}

claude_sandbox() {
    $CAN_SUDO || { echo null; return; }
    [[ "$CLAUDE_SANDBOX" == true ]] || { echo '{"enabled": false}'; return; }
    local drives=() locks d
    mapfile -t locks < <(pnpm_lock_dirs)
    for d in /mnt/?; do [ -d "$d" ] && drives+=("$d"); done
    jq -n --argjson locks "$(jq -nc '$ARGS.positional' --args "${locks[@]}")" '{
        enabled: true,
        allowUnsandboxedCommands: false,
        network: {allowedDomains: ["github.com", "*.github.com", "*.githubusercontent.com", "registry.npmjs.org"]},
        filesystem: {allowWrite: (["~/.cache", "~/.npm", "~/.local/share/pnpm", "~/.local/state/dotfiles"] + $locks), denyRead: $ARGS.positional},
        credentials: {files: (["~/.netrc", "~/.pi/agent/auth.json", "~/.gemini/oauth_creds.json",
            "~/.gemini/antigravity-cli/antigravity-oauth-token", "~/.gemini/config/mcp_config.json"] | map({path: ., mode: "deny"}))}
    }' --args ${drives[@]+"${drives[@]}"}
}

# Claude's sandbox creates a second user namespace inside bubblewrap's, so bubblewrap starting isn't enough
claude_sandbox_starts() {
    bwrap --ro-bind / / --dev /dev --proc /proc --unshare-user --unshare-pid --unshare-net unshare -Ur true
}

claude_settings_target() {
    jq -n --argjson l "$(local_or_empty "$CLAUDE_SETTINGS")" --argjson sandbox "$(claude_sandbox)" --slurpfile t "$CLAUDE_TEMPLATE" --arg store "$HOME/.local/share/pnpm/store" '
        $t[0] as $t | $l + $t
        | .env = (($l.env // {}) + $t.env)
        | if $l.model then .model = $l.model else . end
        | if $sandbox then .sandbox = $sandbox else . end
        # In the sandbox every writable folder is a mount of its own, so pnpm finds no place to hard-link from and puts
        # its store into the project. This is the default store, the same one as outside. It copies instead of linking.
        | if $sandbox.enabled then .env.PNPM_CONFIG_STORE_DIR = $store
          elif .env.PNPM_CONFIG_STORE_DIR == $store then del(.env.PNPM_CONFIG_STORE_DIR) else . end
        # Read deny rules also apply inside the sandbox, where this one would break gh and git push.
        # So there the Read tool asks instead.
        | "Read(~/.config/gh/hosts.yml)" as $gh
        | if $sandbox.enabled then .permissions.deny -= [$gh] | .permissions.ask += [$gh] else . end'
}

# agy wants absolute paths in its file rules; the template stores them as ~/…
agy_settings_target() {
    jq -n --argjson l "$(local_or_empty "$AGY_SETTINGS")" --slurpfile t "$AGY_TEMPLATE" --arg home "$HOME" --arg tp "$AGY_TOOL_PERMISSION" '
        ($t[0] | .toolPermission = $tp
               | .permissions |= map_values(map(sub("^(?<a>(read|write)_file)\\(~/"; "\(.a)(\($home)/")))) as $t
        | if $l == {} then $t
          else $l + ($t | {permissions, statusLine, hooks, title, enableTerminalSandbox, agentMode, allowNonWorkspaceAccess, toolPermission})
          end'
}

same_json() { jq -e -n --argjson a "$1" --argjson b "$2" '$a == $b' >/dev/null 2>&1; }

# Write $2 (JSON) to $1 if it differs, in place so links survive. Permission rules that this drops are
# first noted in the state dir, where /housekeeping reads them.
deploy_settings() {  # $1=file $2=wanted json $3=agent name
    local current dropped state="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"
    [ -n "$2" ] || { echo "WARNING: could not compute the $3 settings — left as they are"; return 1; }
    current=$(local_or_empty "$1")
    same_json "$current" "$2" && return 0
    dropped=$(jq -c -n --argjson l "$current" --argjson w "$2" --arg agent "$3" --arg date "$(date +%F)" '
        [($l.permissions // {}) | to_entries[] | select(.value | type == "array") | .key as $k
            | {($k): (.value - ($w.permissions[$k] // []))} | select(.[$k] != [])] | add // empty
        | {date: $date, agent: $agent, dropped: .}')
    if [ -n "$dropped" ]; then mkdir -p "$state"; printf '%s\n' "$dropped" >> "$state/local-permissions.jsonl"; fi
    mkdir -p "$(dirname "$1")"
    printf '%s\n' "$2" > "$1"
    echo "Updated the $3 settings from the template"
}

# For files where only some keys are ours: run a jq program over dest (.[0]) and template (.[1]),
# and write only when the result differs, in place.
merge_settings() {  # $1=dest $2=src $3=jq program $4=message
    local merged
    merged=$(jq -s "$3" "$1" "$2") || return 1
    same_json "$(cat "$1")" "$merged" || { printf '%s\n' "$merged" > "$1" && echo "$4"; }
}

# When sourced by validate_setup.sh, stop here
[[ "${BASH_SOURCE[0]}" != "$0" ]] && return 0

NEEDS_RESTART=false
_no_sudo_skipped=()  # system installs skipped for lack of sudo, reported once at the end

# Auto-upgrade on first-ever run: a freshly provisioned machine has never had an explicit
# `apt upgrade`, so bring it fully up to date before installing anything else.
# The pattern deliberately anchors `upgrade` as an apt *subcommand* (whitespace before it,
# not a hyphen). A loose `.*upgrade` also matches the provisioner's opening install line,
# which names `unattended-upgrades` and `ubuntu-release-upgrader-core` — that false positive
# would suppress this block on exactly the fresh boxes it exists for. Trailing `(space|$)`
# keeps `unattended-upgrade` (the u-u binary, which only ships security updates) from
# counting as a full upgrade.
if $CAN_SUDO && ! grep -qE "^Commandline:.*[[:space:]](dist-|full-)?upgrade([[:space:]]|$)" /var/log/apt/history.log 2>/dev/null; then
    echo "No prior apt upgrade found — upgrading system packages..."
    sudo apt-get -qq update && sudo apt-get -qq upgrade -y
fi

# Disable Ubuntu Pro apt advertisements (keep the package, just silence it)
if $CAN_SUDO && command -v pro >/dev/null 2>&1; then
    sudo pro config set apt_news=false 2>/dev/null || true
    sudo systemctl mask apt-news.service esm-cache.service 2>/dev/null || true
fi

# Create the sourcing snippet
# We use a heredoc to define what needs to be added to .bashrc
BASHDOT=$(cat <<EOF

# --- Custom Dotfiles Loader ---
if [ -f ~/.bash_aliases ]; then
    . ~/.bash_aliases
fi
if [ -f ~/.bash_extra ]; then
    . ~/.bash_extra
fi
EOF
)

# Inject into .bashrc (carefully)
# We grep for a unique string to avoid double-appending if you run the script twice
if ! grep -q "Custom Dotfiles Loader" ~/.bashrc; then
    echo "Appending custom loader to ~/.bashrc..."
    echo "$BASHDOT" >> ~/.bashrc
    NEEDS_RESTART=true
fi

# Auto-discover and link stow packages
mkdir -p ~/.claude  # must exist as real dir before stow (Claude Code writes other files here)
mkdir -p ~/.ssh && chmod 700 ~/.ssh
mkdir -p ~/.config/gh # real dir so stow links config.yml individually; gh's secret hosts.yml then stays in $HOME, not the repo
# Antigravity-only dirs: created/unfolded only when agy is enabled, so a disabled machine's
# ~/.gemini is left untouched (the gemini stow package is also skipped, see STOW_SKIP above).
if [[ "$INSTALL_ANTIGRAVITY" == true ]]; then
    # ~/.gemini/config must be a real local dir, never a stow symlink into the repo: agy writes
    # runtime state (.migrated, mcp_config.json, projects/) next to the tracked skills, and a
    # folded dir symlink sends all of it into the repo. A bare `mkdir -p` protects a fresh
    # machine but is a silent no-op on an already-folded symlink (it resolves and succeeds),
    # so unfold explicitly first.
    if [ -L ~/.gemini/config ]; then
        rm -f ~/.gemini/config
        mkdir -p ~/.gemini/config
        # Salvage agy runtime state written through the old symlink into the repo — everything
        # except the stow-managed skills dirs, which stay put and get re-linked by stow below.
        for _f in "$DOTFILES_DIR"/gemini/.gemini/config/* "$DOTFILES_DIR"/gemini/.gemini/config/.[!.]*; do
            [ -e "$_f" ] || [ -L "$_f" ] || continue
            case "$(basename "$_f")" in skills|skills.inactive) continue ;; esac
            mv "$_f" ~/.gemini/config/
        done
        echo "Unfolded ~/.gemini/config (was a stow symlink into the repo); salvaged agy runtime state"
    fi
    mkdir -p ~/.gemini/config  # real dir so stow links skills individually (agy writes other config here)
    # ~/.gemini/antigravity-cli must be a real local dir, never a stow symlink into the repo:
    # agy writes runtime state (settings, logs, oauth token) there — a folded dir symlink made
    # agy write into the repo and let `stow --adopt` clobber the settings template. The subtree
    # is excluded from stow via gemini/.stow-local-ignore; unfold any pre-existing symlink here.
    if [ -L ~/.gemini/antigravity-cli ]; then
        rm -f ~/.gemini/antigravity-cli
        mkdir -p ~/.gemini/antigravity-cli
        # Salvage agy runtime state written through the old symlink into the repo (oauth token,
        # logs, history, …) — everything except the tracked settings.json template
        for _f in "$DOTFILES_DIR"/gemini/.gemini/antigravity-cli/* "$DOTFILES_DIR"/gemini/.gemini/antigravity-cli/.[!.]*; do
            [ -e "$_f" ] || [ -L "$_f" ] || continue
            [ "$(basename "$_f")" = "settings.json" ] && continue
            mv "$_f" ~/.gemini/antigravity-cli/
        done
        echo "Unfolded ~/.gemini/antigravity-cli (was a stow symlink into the repo); salvaged agy runtime state"
    fi
fi
for pkg_dir in "$DOTFILES_DIR"/*/; do
    pkg=$(basename "$pkg_dir")
    skip=false
    for s in "${STOW_SKIP[@]}"; do
        [[ "$pkg" == "$s" ]] && skip=true && break
    done
    $skip && continue
    stow --adopt "$pkg"
done

# Remove links to files that no longer exist in this repo (stow doesn't). Only dangling links into the
# repo, never real files. Covers renamed and deleted scripts, config and skills.
for _link in ~/bin/* ~/.gemini/config/* ~/.gemini/config/skills/* ~/.claude/skills/* ~/.agents/skills/* ~/.ssh/id_ed25519.age; do
    if [ -L "$_link" ] && [ ! -e "$_link" ] && [[ "$(readlink -m "$_link")" == "$DOTFILES_DIR"/* ]]; then
        rm -f "$_link" && echo "Removed the leftover link $_link"
    fi
done

# Skills shared by all agents: Claude reads ~/.claude/skills, the others ~/.agents/skills. One link per
# skill, so skills from elsewhere can live next to them.
mkdir -p ~/.claude/skills ~/.agents/skills
for _skill in "$DOTFILES_DIR"/skills/*/; do
    [ -f "$_skill/SKILL.md" ] || continue
    _skill="${_skill%/}"
    for _dir in ~/.claude/skills ~/.agents/skills; do
        _link="$_dir/$(basename "$_skill")"
        if [ -e "$_link" ] && [ ! -L "$_link" ]; then echo "WARNING: $_link is not ours — skill not linked"
        else ln -sfn "$_skill" "$_link"; fi
    done
done

# Ensure ~/bin scripts are executable
chmod +x "$HOME"/bin/*.sh 2>/dev/null || true

# gh config: deployed as a local file, not stowed (gh/.stow-local-ignore) — git_protocol differs
# per machine (PROJECT_PROTOCOL, see lib/repo.sh) and gh rewrites the file itself, so a stowed link would write
# machine state into the repo. Unfold a link left by the old stowed layout, seed from the template,
# then pin git_protocol. Rewritten in memory and written back via redirect (keeps the inode).
GH_CONFIG="$HOME/.config/gh/config.yml"
[ -L "$GH_CONFIG" ] && rm -f "$GH_CONFIG" && echo "Unfolded ~/.config/gh/config.yml (was a stow symlink into the repo)"
[ -f "$GH_CONFIG" ] || cp "$DOTFILES_DIR/gh/.config/gh/config.yml" "$GH_CONFIG"
if ! grep -qx "git_protocol: $PROJECT_PROTOCOL" "$GH_CONFIG"; then
    _gh_conf=$(grep -v '^git_protocol:' "$GH_CONFIG")
    printf '%s\ngit_protocol: %s\n' "$_gh_conf" "$PROJECT_PROTOCOL" > "$GH_CONFIG"
    echo "Set gh git_protocol: $PROJECT_PROTOCOL"
fi

# Claude settings: a local copy, not a stow link, because Claude writes to it
if [[ "$INSTALL_CLAUDE" == true ]]; then
    mkdir -p ~/.local/state/dotfiles  # writable in the sandbox, for check_repos.sh --done and --share
    deploy_settings "$CLAUDE_SETTINGS" "$(claude_settings_target)" claude
    if $CAN_SUDO && [[ "$CLAUDE_SANDBOX" == true ]]; then
        while IFS= read -r _dir; do [ -d "$_dir" ] || mkdir -m 700 "$_dir"; done < <(pnpm_lock_dirs)
    fi
fi

# Global LLM instructions — single source of truth symlinked into each agent's config dir
GLOBAL_INSTRUCTIONS="$DOTFILES_DIR/agents/AGENTS.md"
mkdir -p ~/.claude ~/.codex ~/.gemini ~/.pi/agent
ln -sf "$GLOBAL_INSTRUCTIONS" ~/.claude/CLAUDE.md
ln -sf "$GLOBAL_INSTRUCTIONS" ~/.codex/AGENTS.md
# Antigravity (agy) reads its global instructions from ~/.gemini/GEMINI.md only
ln -sf "$GLOBAL_INSTRUCTIONS" ~/.gemini/GEMINI.md
# Pi reads its global instructions from ~/.pi/agent/AGENTS.md (always-on, like the others —
# the symlink is created even where pi isn't installed, so it's ready when the toggle flips)
ln -sf "$GLOBAL_INSTRUCTIONS" ~/.pi/agent/AGENTS.md

# This repo's own agent files. Other repos are never touched from here: check_repos.sh lists the ones
# that need init_project.sh, and you run it there.
(cd "$DOTFILES_DIR" && bash "$DOTFILES_DIR/bin/bin/init_project.sh") || true

# Remove retired symlinks from earlier layouts (idempotent; only ever removes symlinks, never real files).
# stow doesn't prune links whose source we've since moved/renamed, so clean them explicitly:
#   ~/.gemini/AGENTS.md          — global agy config is now GEMINI.md
#   ~/.gemini/skills[.inactive]  — skills moved under ~/.gemini/config/
#   repo-root GEMINI.md          — project agent files are CLAUDE.md / AGENTS.md only
for _retired in ~/.gemini/AGENTS.md ~/.gemini/skills ~/.gemini/skills.inactive "$DOTFILES_DIR/GEMINI.md"; do
    [ -L "$_retired" ] && rm -f "$_retired"
done

# Migration 2026-12-29: a failed decryption of the retired key left an empty file behind
[ -f ~/.ssh/id_ed25519 ] && [ ! -s ~/.ssh/id_ed25519 ] && rm -f ~/.ssh/id_ed25519 ~/.ssh/id_ed25519.pub

_fixed_perms=false
for _perm in 700:~/.ssh 600:~/.ssh/id_ed25519 644:~/.ssh/config; do
    _mode=${_perm%%:*}; _path=${_perm#*:}; _path=${_path/#\~/$HOME}
    if [ -f "$_path" ] || [ -d "$_path" ]; then
        [ "$(stat -Lc %a "$_path")" != "$_mode" ] && chmod "$_mode" "$_path" && _fixed_perms=true
    fi
done
$_fixed_perms && echo "Fixed SSH permissions"

# Point the dotfiles remote at this machine's git transport (see lib/repo.sh).
# Read the stored URL: `remote get-url` applies url.*.insteadOf rewrites and would hide it.
current_remote=$(git -C "$DOTFILES_DIR" config --get remote.origin.url 2>/dev/null)
if [ "$current_remote" != "$DOTFILES_REMOTE" ]; then
    echo "Switching dotfiles remote to $DOTFILES_PROTOCOL..."
    git -C "$DOTFILES_DIR" remote set-url origin "$DOTFILES_REMOTE"
fi

# NOTE: a wsl.conf [boot] command that pinned a static IPv6 address used to live here
# (bequiet). Retired 2026-06-11: under WSL mirrored networking that locally-added address
# blackholes (return traffic is only forwarded for addresses Windows mirrors in), which
# hung every dual-stack client (bun/npm). Mirrored SLAAC addresses work on their own —
# no pin needed. Diagnose with check_ipv6.sh; do not reintroduce a static-addr boot command.

# --- System packages ---
# (apt update only in -update mode to avoid slowdown; apt is fast enough without it for initial setup)

# Collect apt packages based on toggles and config
apt_install=("${APT_PACKAGES[@]}")
[[ "$INSTALL_PYTHON" == true ]] && apt_install+=(python3 python3-pip python3-venv)
[[ "$INSTALL_DOCKER" == true ]] && apt_install+=(docker-compose-v2)
$IS_WSL && [[ "$SSH_YUBIKEY" == true ]] && apt_install+=(socat)
# Add machine-specific packages from config
if [ -n "$MORE_APT_PACKAGES" ]; then
    read -ra more_pkgs <<< "$MORE_APT_PACKAGES"
    apt_install+=("${more_pkgs[@]}")
fi

if ! dpkg -s "${apt_install[@]}" >/dev/null 2>&1; then
    if $CAN_SUDO; then
        echo "Installing APT packages: ${apt_install[*]}"
        # One unavailable package fails the whole call; then install them one by one
        sudo apt-get -qq install -y "${apt_install[@]}" || for _pkg in "${apt_install[@]}"; do
            dpkg -s "$_pkg" >/dev/null 2>&1 || sudo apt-get -qq install -y "$_pkg" || echo "WARNING: could not install $_pkg"
        done
    else
        for _pkg in "${apt_install[@]}"; do dpkg -s "$_pkg" >/dev/null 2>&1 || _no_sudo_skipped+=("$_pkg"); done
    fi
fi

# --- AppArmor: let bubblewrap build Claude's sandbox ---
# Ubuntu restricts user namespaces, and its stock bwrap profile blocks the nested one (native VMs; WSL isn't affected).
# Replace it with the profile from Claude's docs, for bwrap only: https://code.claude.com/docs/en/sandbox-troubleshooting
if $CAN_SUDO && [[ "$INSTALL_CLAUDE" == true && "$CLAUDE_SANDBOX" == true ]] && command -v bwrap >/dev/null 2>&1 \
    && [ "$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns 2>/dev/null)" = 1 ] \
    && [ ! -e /etc/apparmor.d/bwrap ] && ! claude_sandbox_starts >/dev/null 2>&1; then
    echo "Adding an AppArmor profile that lets bubblewrap start Claude's sandbox"
    if [ -e /etc/apparmor.d/bwrap-userns-restrict ]; then
        sudo mkdir -p /etc/apparmor.d/disable
        sudo ln -sf /etc/apparmor.d/bwrap-userns-restrict /etc/apparmor.d/disable/
        sudo apparmor_parser -R /etc/apparmor.d/bwrap-userns-restrict 2>/dev/null  # fails if it wasn't loaded
    fi
    printf '%s\n' 'abi <abi/4.0>,' 'include <tunables/global>' '' 'profile bwrap /usr/bin/bwrap flags=(unconfined) {' \
        '  userns,' '  include if exists <local/bwrap>' '}' | sudo tee /etc/apparmor.d/bwrap > /dev/null
    sudo apparmor_parser -r /etc/apparmor.d/bwrap
    claude_sandbox_starts >/dev/null 2>&1 || echo "WARNING: Claude's sandbox still doesn't start, see validate_setup.sh"
fi

# Apt-repo tools below: without sudo, note what's missing instead of installing it
if ! $CAN_SUDO; then
    command -v glow >/dev/null 2>&1 || _no_sudo_skipped+=(glow)
    command -v gh >/dev/null 2>&1 || _no_sudo_skipped+=(gh)
    [[ "$INSTALL_FF" == true || "$INSTALL_FF_ESR" == true ]] && _no_sudo_skipped+=(firefox)
    [[ "$INSTALL_CHROME" == true ]] && _no_sudo_skipped+=(google-chrome-stable)
    [[ "$INSTALL_DOCKER" == true ]] && _no_sudo_skipped+=("docker group")
fi

# --- Glow (markdown pager from Charm apt repo) ---
if $CAN_SUDO && ! command -v glow >/dev/null 2>&1; then
    echo "Setting up Charm apt repo for glow..."
    sudo mkdir -p /etc/apt/keyrings
    [ -f /etc/apt/keyrings/charm.gpg ] || curl -fsSL https://repo.charm.sh/apt/gpg.key | sudo gpg --dearmor -o /etc/apt/keyrings/charm.gpg
    [ -f /etc/apt/sources.list.d/charm.list ] || echo "deb [signed-by=/etc/apt/keyrings/charm.gpg] https://repo.charm.sh/apt/ * *" | sudo tee /etc/apt/sources.list.d/charm.list
    sudo apt-get -qq update && sudo apt-get -qq install -y glow  # apt update needed: new repo just added
fi

# --- GitHub CLI (from GitHub apt repo) ---
if $CAN_SUDO && ! command -v gh >/dev/null 2>&1; then
    echo "Setting up GitHub apt repo for gh..."
    sudo mkdir -p -m 755 /etc/apt/keyrings
    [ -f /etc/apt/keyrings/githubcli-archive-keyring.gpg ] || curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg > /dev/null
    sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
    [ -f /etc/apt/sources.list.d/github-cli.list ] || echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
    sudo apt-get -qq update && sudo apt-get -qq install -y gh  # apt update needed: new repo just added
fi

# --- Firefox (Mozilla apt repo) ---
# For now either toggle installs both the latest and ESR builds from the Mozilla repo.
# Stock Ubuntu ships `firefox` as a transitional stub deb (version like
# `1:1snap1-0ubuntu5`) whose sole job is to pull in the snap. `dpkg -s firefox`
# succeeds for that stub, so a naive presence check is fooled into leaving the
# snap in place. Treat any snap-versioned build as "needs the Mozilla deb".
if $CAN_SUDO && [[ "$INSTALL_FF" == true || "$INSTALL_FF_ESR" == true ]]; then
    # true when the package is absent OR installed only as Ubuntu's snap stub
    ff_need() { ! dpkg -s "$1" >/dev/null 2>&1 || dpkg-query -W -f='${Version}' "$1" 2>/dev/null | grep -q snap; }
    # Explanatory header for the negative pin, shared by the create and repair paths below.
    FF_STUB_PIN_NOTE='# Ubuntu ships firefox/firefox-esr as transitional stubs whose only job is to install
# the snap. Their `1:` epoch outranks every Mozilla version, so merely out-ranking them by
# Pin-Priority leaves anything that resolves by version alone free to swap the snap back in.
# -1 takes them out of consideration entirely.'
    ff_pkgs=()
    ff_need firefox     && ff_pkgs+=(firefox)
    ff_need firefox-esr && ff_pkgs+=(firefox-esr)
    if [ ${#ff_pkgs[@]} -gt 0 ]; then
        echo "Installing Firefox from the Mozilla apt repo: ${ff_pkgs[*]}..."
        sudo install -d -m 0755 /etc/apt/keyrings
        [ -f /etc/apt/keyrings/packages.mozilla.org.asc ] || curl -fsSL https://packages.mozilla.org/apt/repo-signing-key.gpg | sudo tee /etc/apt/keyrings/packages.mozilla.org.asc > /dev/null
        [ -f /etc/apt/sources.list.d/mozilla.list ] || echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" | sudo tee /etc/apt/sources.list.d/mozilla.list > /dev/null
        [ -f /etc/apt/preferences.d/mozilla ] || printf 'Package: *\nPin: origin packages.mozilla.org\nPin-Priority: 1000\n\n%s\nPackage: firefox firefox-esr\nPin: release o=Ubuntu\nPin-Priority: -1\n' "$FF_STUB_PIN_NOTE" | sudo tee /etc/apt/preferences.d/mozilla > /dev/null
        # --allow-downgrades: the stub's `1:` epoch sorts above Mozilla's versions, so
        # replacing it counts as a downgrade even though the Pin-Priority 1000 selects it.
        sudo apt-get -qq update && sudo apt-get -qq install -y --allow-downgrades "${ff_pkgs[@]}"
        # Drop the now-redundant Firefox snap that Ubuntu's stub left behind.
        if command -v snap >/dev/null 2>&1 && snap list firefox >/dev/null 2>&1; then
            echo "Removing redundant Firefox snap..."
            sudo snap remove firefox
        fi
    fi
    # Repair machines whose pin file predates the negative stanza above. Priority 1000
    # only outranks the stub; it does not stop apt resolving by version, where the stub's
    # `1:` epoch beats every Mozilla release. unattended-upgrades allows the plain release
    # pocket by default, so it reinstalls the snap on its own schedule (seen 2026-07-15).
    if ! grep -q '^Package: firefox firefox-esr' /etc/apt/preferences.d/mozilla 2>/dev/null; then
        echo "Pinning Ubuntu's Firefox snap stubs out of consideration..."
        printf '\n%s\nPackage: firefox firefox-esr\nPin: release o=Ubuntu\nPin-Priority: -1\n' "$FF_STUB_PIN_NOTE" | sudo tee -a /etc/apt/preferences.d/mozilla > /dev/null
    fi
fi

# --- Google Chrome (Google's apt repo) ---
# Prefer the apt repo over a one-off `.deb`: Chrome then updates via `apt upgrade` like
# every other tool here. amd64-only — Google publishes no arm64 Chrome for Linux.
if $CAN_SUDO && [[ "$INSTALL_CHROME" == true ]] && ! dpkg -s google-chrome-stable >/dev/null 2>&1; then
    echo "Setting up Google apt repo for Chrome..."
    sudo install -d -m 0755 /etc/apt/keyrings
    [ -f /etc/apt/keyrings/google-chrome.gpg ] || curl -fsSL https://dl.google.com/linux/linux_signing_key.pub | sudo gpg --dearmor -o /etc/apt/keyrings/google-chrome.gpg
    [ -f /etc/apt/sources.list.d/google-chrome.list ] || echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/google-chrome.gpg] https://dl.google.com/linux/chrome/deb/ stable main" | sudo tee /etc/apt/sources.list.d/google-chrome.list > /dev/null
    sudo apt-get -qq update && sudo apt-get -qq install -y google-chrome-stable  # apt update needed: new repo just added
fi

# Add current user to docker group (requires logout/login to take effect)
if $CAN_SUDO && [[ "$INSTALL_DOCKER" == true ]] && ! id -nG "$USER" | grep -qw docker; then
    sudo usermod -aG docker "$USER"
    NEEDS_RESTART=true
fi

# --- Dev toolchains (curl-based, idempotent) ---

if [[ "$INSTALL_RUST" == true ]] && ! command -v rustup >/dev/null 2>&1; then
    echo "Installing Rust via rustup..."
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --default-toolchain stable -c clippy,rustfmt
    source "$HOME/.cargo/env"
    NEEDS_RESTART=true
fi

# --- Node LTS (always, and ahead of every agent/app) ---
# Base Node itself is not toggleable: the agents and apps installed below are Node programs, and
# an installer that finds no Node on PATH provisions a private copy of its own (pi's does) — then
# the machine has two Node trees, one managed by fnm and one nobody updates. Node always goes
# first. The global tooling on top (pnpm, vite) stays opt-in via INSTALL_NODE.
_caller_has_node=false; command -v node >/dev/null 2>&1 && _caller_has_node=true
if ! command -v fnm >/dev/null 2>&1; then
    echo "Installing fnm (Fast Node Manager)..."
    curl -fsSL https://fnm.vercel.app/install | bash
    NEEDS_RESTART=true
fi
export PATH="$HOME/.local/share/fnm:$PATH"
# Ensure ~/.local/bin is on PATH for user-local tools (pi's installer symlinks here only if on PATH)
case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
esac
# Install the newest LTS unless lts-latest already points to it. The `default` alias is
# repointed at it in the same breath — fnm pins that alias to whatever version was installed
# first, so leaving it alone keeps every new shell starting the stale one forever.
_lts=$(fnm ls-remote --lts --latest | cut -d' ' -f1)
[[ "$(readlink -f ~/.local/share/fnm/aliases/lts-latest)" == */"$_lts"/installation ]] || fnm install --lts
fnm default lts-latest
# Make fnm available in this script (bashrc guard blocks source in non-interactive shells).
# node/npm go on PATH from the resolved default alias rather than `fnm env`: the latter creates a
# per-shell dir under $XDG_RUNTIME_DIR and fails outright — leaving npm unavailable for the tool
# install and for the agents below — where that variable points at a missing directory (no
# systemd user session, some containers). `fnm env` is only the fallback.
_fnm_bin=$(readlink -f "$HOME/.local/share/fnm/aliases/default" 2>/dev/null)
if [ -n "$_fnm_bin" ] && [ -d "$_fnm_bin/bin" ]; then
    export PATH="$_fnm_bin/bin:$PATH"
elif ! eval "$(env -u XDG_RUNTIME_DIR fnm env --shell bash 2>/dev/null)" 2>/dev/null; then
    echo "WARNING: could not put Node on PATH — npm tooling and agents may fail."
fi
$_caller_has_node || NEEDS_RESTART=true
mkdir -p ~/.local/share/bash-completion/completions
fnm completions --shell bash > ~/.local/share/bash-completion/completions/fnm

if [[ "$INSTALL_NODE" == true ]]; then
    # Global npm tools: install what's missing, then update the rest. Same 7-day cooldown on both.
    # --allow-scripts=pnpm: its install script links the native binary; without it every pnpm
    # call runs through Node.js and warns on each interactive use.
    COOLDOWN="$(date -d '7 days ago' +%F)"
    node_globals_missing=()
    command -v vite >/dev/null 2>&1 || node_globals_missing+=(vite)
    command -v pnpm >/dev/null 2>&1 || node_globals_missing+=(pnpm)
    if [ ${#node_globals_missing[@]} -gt 0 ]; then
        echo "Installing global npm tools: ${node_globals_missing[*]}"
        npm install -g --before="$COOLDOWN" --allow-scripts=pnpm "${node_globals_missing[@]}"
    fi
    npm update -g --before="$COOLDOWN" --allow-scripts=pnpm vite pnpm || echo "WARNING: npm update -g failed"
fi

if [[ "$INSTALL_ICP" == true ]]; then
    if ! command -v dfxvm >/dev/null 2>&1; then
        echo "Installing dfxvm (DFINITY SDK version manager)..."
        sh -ci "$(curl -fsSL https://internetcomputer.org/install.sh)"
        NEEDS_RESTART=true
    fi
    if ! command -v ic-admin >/dev/null 2>&1; then
        echo "Installing ic-admin..."
        mkdir -p ~/.local/bin
        curl -L "https://github.com/dfinity/ic/releases/latest/download/ic-admin-x86_64-linux.gz" -o - | gunzip > ~/.local/bin/ic-admin && chmod 0755 ~/.local/bin/ic-admin
    fi
fi

# --- LLM agents ---
if [[ "$INSTALL_CLAUDE" == true ]] && ! command -v claude >/dev/null 2>&1; then
    echo "Installing Claude Code..."
    curl -fsSL https://claude.ai/install.sh | bash
fi

if [[ "$INSTALL_PI" == true ]]; then
    # Pi (pi.dev coding agent). Curl installer → ~/.pi/agent with a ~/.local/bin/pi entrypoint;
    # fully user-local, so it also works on rootless devbox containers (no sudo needed). Node
    # ≥ 22.19 + npm are already on PATH from the fnm block above, which lets the installer run
    # non-interactively (without /dev/tty it aborts if Node/npm are missing) and prevents a
    # duplicate Node tree. Upgrades afterwards run through `pi update` (validate_setup.sh -u).
    _pi_bin=""
    command -v pi >/dev/null 2>&1 && _pi_bin="pi"
    [ -z "$_pi_bin" ] && [ -x "$HOME/.local/bin/pi" ] && _pi_bin="$HOME/.local/bin/pi"
    if [ -z "$_pi_bin" ]; then
        echo "Installing Pi (pi coding agent)..."
        # Detach from /dev/tty with setsid -w so pi.dev/install.sh skips its interactive prompts
        # ([y/u/n] menu, PATH-rc update, "Start pi now?"); TERM=dumb avoids clearing scrollback.
        if _pi_installer=$(curl -fsSL https://pi.dev/install.sh); then
            printf '%s\n' "$_pi_installer" | TERM=dumb setsid -w sh
        fi
        command -v pi >/dev/null 2>&1 && _pi_bin="pi"
        [ -z "$_pi_bin" ] && [ -x "$HOME/.local/bin/pi" ] && _pi_bin="$HOME/.local/bin/pi"
        if [ -n "$_pi_bin" ]; then
            if ! $_caller_has_node; then
                echo "Note: pi uses Node from fnm — existing shells need '. ~/.bashrc' (or a restart) before pi can run."
            fi
        else
            echo "WARNING: Pi install failed — re-run setup.sh or install manually."
        fi
    fi
    # Venice API key up front. pi-venice resolves it from ~/.pi/agent/auth.json (or
    # $VENICE_API_KEY); without either, the first start shows an empty model list, makes you
    # /login, and still needs a restart before models appear. Skip when a key is stored, take
    # $VENICE_API_KEY when set (headless), otherwise prompt on the controlling terminal — under
    # `curl | bash` stdin is the script itself, so /dev/tty is the only safe read source.
    PI_AUTH="$HOME/.pi/agent/auth.json"
    if ! jq -e '.venice.key? // empty' "$PI_AUTH" >/dev/null 2>&1; then
        _venice_key="${VENICE_API_KEY:-}"
        if [ -z "$_venice_key" ] && [ -r /dev/tty ]; then
            printf 'Venice API key (https://venice.ai/settings/api — blank to skip): '
            read -rs _venice_key < /dev/tty || true
            printf '\n'
        fi
        if [ -n "$_venice_key" ]; then
            [ -s "$PI_AUTH" ] || echo '{}' > "$PI_AUTH"
            _pi_auth_merged=$(jq --arg k "$_venice_key" '.venice = {type: "api_key", key: $k}' "$PI_AUTH" 2>/dev/null)
            if [ -n "$_pi_auth_merged" ]; then
                printf '%s\n' "$_pi_auth_merged" > "$PI_AUTH"
                chmod 600 "$PI_AUTH"
                echo "Stored the Venice API key in ~/.pi/agent/auth.json"
            else
                echo "WARNING: could not write ~/.pi/agent/auth.json — run pi and /login instead."
            fi
        fi
    fi
    # Deploy/merge pi settings. ~/.pi/agent/settings.json must be a LOCAL copy, never stowed:
    # pi rewrites it itself (lastChangelogVersion after updates, packages via `pi install`),
    # and the agent dir also holds runtime state (auth.json, sessions, npm cache) — so the
    # pi/ package is a template carrier only, skipped from stow like claude/. Pinned policy
    # keys: telemetry/analytics off and enabledModels (shared favorites). defaultProvider /
    # defaultModel deploy with the template but are never re-pinned afterwards (the active
    # model stays machine-local).
    mkdir -p ~/.pi/agent
    PI_SETTINGS="$HOME/.pi/agent/settings.json"
    PI_TEMPLATE="$DOTFILES_DIR/pi/.pi/agent/settings.json"
    _pi_fresh=false
    if [ ! -f "$PI_SETTINGS" ]; then
        cp "$PI_TEMPLATE" "$PI_SETTINGS"
        _pi_fresh=true
        echo "Deployed settings.json template to ~/.pi/agent/settings.json"
    fi
    # Startup model: use the Venice model currently carrying the function_calling_default
    # trait (cheaper than default_code). Pi cannot select models by trait — defaultModel is
    # a concrete ID — so resolve the trait against Venice's public catalog on fresh deploys
    # and whenever the key is absent; the template's baked-in ID is the offline fallback.
    # Once set (including a locally chosen model), it is never overwritten again.
    # defaultModel is a BARE id: pi looks it up as getModel(defaultProvider, defaultModel), so
    # a `venice/`-prefixed value matches nothing and silently degrades to Automatic — which is
    # the "no models configured" start when the provider also has no key. Strip any such
    # prefix left by an older write.
    if jq -e '.defaultModel | test("/")' "$PI_SETTINGS" >/dev/null 2>&1; then
        _pi_bare=$(jq '. as $s | .defaultModel |= (if startswith(($s.defaultProvider // "") + "/") then ltrimstr(($s.defaultProvider // "") + "/") else . end)' "$PI_SETTINGS" 2>/dev/null)
        if [ -n "$_pi_bare" ]; then
            printf '%s\n' "$_pi_bare" > "$PI_SETTINGS"
            echo "Stripped the provider prefix from the pi default model (bare IDs only)"
        fi
    fi
    if $_pi_fresh || ! jq -e 'has("defaultModel")' "$PI_SETTINGS" >/dev/null 2>&1; then
        _pi_model=$(curl -fsSL --max-time 10 https://api.venice.ai/api/v1/models 2>/dev/null \
            | jq -r '[.data[] | select(.type == "text" and ((.model_spec.offline // false) | not) and (((.model_spec.traits // []) | index("function_calling_default")) != null)) | .id] | first // empty')
        if [ -n "$_pi_model" ] && jq -e --arg m "venice/$_pi_model" '(.enabledModels // []) | index($m) != null' "$PI_TEMPLATE" >/dev/null 2>&1; then
            _pi_merged=$(jq --arg m "$_pi_model" '.defaultModel = $m' "$PI_SETTINGS" 2>/dev/null)
            if [ -n "$_pi_merged" ]; then
                printf '%s\n' "$_pi_merged" > "$PI_SETTINGS"
                echo "Set pi default model: $_pi_model (Venice trait: function_calling_default)"
            fi
        elif [ -n "$_pi_model" ]; then
            echo "Venice function_calling_default model $_pi_model is not in shared favorites; keeping the template fallback."
        fi
    fi
    merge_settings "$PI_SETTINGS" "$PI_TEMPLATE" \
        '.[0] * (.[1] | {enableInstallTelemetry, enableAnalytics, enabledModels} | with_entries(select(.value != null)))' \
        "Merged template policy keys + shared favorites into ~/.pi/agent/settings.json"
    # Pi custom model names are configured in models.json, not settings.json. Merge only the
    # tracked Venice modelOverrides: repo aliases win for the shared favorites, while local
    # providers and unrelated overrides remain intact. Keep this a local copy because it is
    # user-level app config; never stow into ~/.pi/agent.
    PI_MODELS="$HOME/.pi/agent/models.json"
    PI_MODELS_TEMPLATE="$DOTFILES_DIR/pi/.pi/agent/models.json"
    if [ -L "$PI_MODELS" ]; then
        echo "WARNING: ~/.pi/agent/models.json is a symlink — skipping template merge; replace it with a local copy."
    elif [ ! -f "$PI_MODELS" ]; then
        cp "$PI_MODELS_TEMPLATE" "$PI_MODELS"
        echo "Deployed models.json template to ~/.pi/agent/models.json"
    else
        merge_settings "$PI_MODELS" "$PI_MODELS_TEMPLATE" \
            '.[0] * {providers: ((.[0].providers // {}) * {venice: ((.[0].providers.venice // {}) * {modelOverrides: ((.[0].providers.venice.modelOverrides // {}) * (.[1].providers.venice.modelOverrides // {}))})})}' \
            "Merged pi favorite display names into ~/.pi/agent/models.json"
    fi
    # Default packages (PI_PACKAGES): `pi install` declares each source in settings.json and
    # installs it under ~/.pi/agent/npm. Runs after the settings deploy so a fresh copy is
    # never clobbered. Skipped once the source is both declared and materialised — `pi install`
    # rewrites settings and hits npm on every call, pure noise on an established machine.
    # Failures only warn (pi retries on its next start).
    if [ -n "$_pi_bin" ] && [ -n "$PI_PACKAGES" ]; then
        read -ra _pi_pkgs <<< "$PI_PACKAGES"
        for _pi_src in "${_pi_pkgs[@]}"; do
            [ -n "$_pi_src" ] || continue
            # Only npm: sources map to a checkable node_modules path; others always re-run.
            if [[ "$_pi_src" == npm:* ]] && [ -d "$HOME/.pi/agent/npm/node_modules/${_pi_src#npm:}" ] \
                && jq -e --arg s "$_pi_src" '(.packages // []) | any(. == $s)' "$PI_SETTINGS" >/dev/null 2>&1; then
                continue
            fi
            echo "Installing pi package: $_pi_src"
            "$_pi_bin" install "$_pi_src" || echo "WARNING: pi install $_pi_src failed (offline?) — pi retries on its next start."
        done
    fi
fi

if [[ "$INSTALL_ANTIGRAVITY" == true ]]; then
    # Pre-CLI-era leftover: ~/.local/bin/agy was a symlink to the Windows Antigravity
    # IDE binary. Dangling (or /mnt/*-pointing) links block the installer's write with
    # "Permission denied" on every run — remove them so the real CLI can land.
    AGY_BIN="$HOME/.local/bin/agy"
    if [ -L "$AGY_BIN" ] && { [ ! -e "$AGY_BIN" ] || [[ "$(readlink "$AGY_BIN")" == /mnt/* ]]; }; then
        echo "Removing stale agy symlink → $(readlink "$AGY_BIN")"
        rm -f "$AGY_BIN"
    fi
    if ! command -v agy >/dev/null 2>&1; then
        echo "Installing Antigravity CLI..."
        curl -fsSL https://antigravity.google/cli/install.sh | bash
        # PATH may lack ~/.local/bin in a curl-piped run — check the binary directly too
        command -v agy >/dev/null 2>&1 || [ -x "$AGY_BIN" ] || echo "WARNING: Antigravity CLI install failed — re-run setup.sh or install manually."
    fi
    # agy settings: a local copy as well. toolPermission depends on the machine (AGY_TOOL_PERMISSION).
    deploy_settings "$AGY_SETTINGS" "$(agy_settings_target)" agy
    # Deploy/merge agy MCP server config from template (preserves local auth headers / custom servers)
    mkdir -p ~/.gemini/config
    AGY_MCP_CONFIG="$HOME/.gemini/config/mcp_config.json"
    AGY_MCP_TEMPLATE="$DOTFILES_DIR/gemini/.gemini/config/mcp_config.json.template"
    if [ -f "$AGY_MCP_TEMPLATE" ]; then
        if [[ -f "$AGY_MCP_CONFIG" ]]; then
            _merged_mcp=$(jq -s '.[1] as $tmpl | .[0] | .mcpServers = (($tmpl.mcpServers // {}) * (.mcpServers // {}))' "$AGY_MCP_CONFIG" "$AGY_MCP_TEMPLATE" 2>/dev/null)
            if [ -n "$_merged_mcp" ] && ! jq -e --argjson m "$_merged_mcp" '. == $m' "$AGY_MCP_CONFIG" >/dev/null 2>&1; then
                printf '%s\n' "$_merged_mcp" > "$AGY_MCP_CONFIG"
                echo "Merged MCP servers template into ~/.gemini/config/mcp_config.json"
            fi
        else
            cp "$AGY_MCP_TEMPLATE" "$AGY_MCP_CONFIG"
            echo "Deployed mcp_config.json template to ~/.gemini/config/mcp_config.json"
        fi
    fi
fi

# Uninstall the retired Gemini CLI (replaced by Antigravity; stops serving 2026-06-18).
# Use the npm that OWNS the package — it sits in the same bin dir as the gemini launcher
# (an old nvm install, say), while npm-on-PATH may belong to a different prefix (fnm) and
# silently uninstall nothing. Fall back to PATH/fnm npm if no sibling npm exists.
if command -v gemini >/dev/null 2>&1; then
    _gem_dir="$(dirname "$(command -v gemini)")"
    if [ -x "$_gem_dir/node" ] && [ -e "$_gem_dir/npm" ]; then
        # Sibling npm must run under the sibling node: its `env node` shebang would pick
        # the PATH node (fnm) and npm derives its global prefix from the running node.
        echo "Uninstalling retired Gemini CLI..."
        "$_gem_dir/node" "$_gem_dir/npm" uninstall -g @google/gemini-cli
    elif command -v npm >/dev/null 2>&1; then
        echo "Uninstalling retired Gemini CLI..."
        npm uninstall -g @google/gemini-cli
    else
        echo "WARNING: gemini binary present but npm unavailable — remove it manually."
    fi
fi

# --- WSL ssh-agent relay (YubiKey) ---
# Idempotent; only prompts (UAC / YubiKey touch) for pieces that are missing.
if [[ "$SSH_YUBIKEY" == true ]] && grep -qi microsoft /proc/version 2>/dev/null; then
    [ ! -f "$HOME/.config/dotfiles/ssh_agent.env" ] && NEEDS_RESTART=true
    bash "$DOTFILES_DIR/bin/bin/wsl_ssh_agent.sh" -q || echo "wsl_ssh_agent.sh reported issues — run it manually to finish."
fi

# --- PATH dedup call (must be the LAST line of ~/.bashrc and ~/.profile) ---
# Third-party installers append unconditional `PATH=…:$PATH` lines to these files, and
# both re-run for every shell, so nested login shells (terminal → tmux) multiply entries.
# Rather than fight the installers, keep a dedup call *below* whatever they appended, and
# move it back to the end whenever a new install has pushed it up. ~/.profile sources
# ~/.bashrc before its own prepends, so its trailing call also backstops .bashrc drift.
# Runs last in this script on purpose: the toolchain installers above (fnm, Claude, agy)
# append to ~/.bashrc during this very run.
PATH_DEDUP_MARK='# --- Dotfiles PATH dedup (keep last) ---'
PATH_DEDUP_CALL='command -v path_dedup >/dev/null 2>&1 && path_dedup'
for _rc in ~/.bashrc ~/.profile; do
    [ -f "$_rc" ] || continue
    # Already the last meaningful line? Then there is nothing to do.
    [ "$(grep -v '^[[:space:]]*$' "$_rc" | tail -1)" = "$PATH_DEDUP_CALL" ] && continue
    echo "Moving the PATH dedup call to the end of $_rc..."
    # Drop any earlier copy, then re-append. Rewritten in memory and written back with a
    # plain redirect — never mv/tmp-file, so the file keeps its inode (a symlinked or
    # hardlinked rc file survives). The call is guarded by `command -v`, so it is a silent
    # no-op wherever .bash_extra hasn't defined path_dedup (e.g. dash reading ~/.profile).
    _rc_body=$(grep -vxF -e "$PATH_DEDUP_MARK" -e "$PATH_DEDUP_CALL" "$_rc")
    printf '%s\n\n%s\n%s\n' "$_rc_body" "$PATH_DEDUP_MARK" "$PATH_DEDUP_CALL" > "$_rc"
    NEEDS_RESTART=true
done

echo "Setup complete!"
if [ ${#_no_sudo_skipped[@]} -gt 0 ]; then
    echo "WARNING: no sudo — not installed (bake into the image instead): ${_no_sudo_skipped[*]}"
fi
if [[ "$NEEDS_RESTART" == true ]]; then
    echo "Restart existing shells (for PATH / Node / pi) or run in each:"
    echo '. ~/.bashrc'
fi
echo ""
echo "To update packages and toolchains, run:"
echo "  validate_setup.sh -u"
echo ""
if command -v gh >/dev/null 2>&1 && ! gh auth status >/dev/null 2>&1; then
    echo "gh not authenticated. New PAT: https://github.com/settings/personal-access-tokens"
    echo "Then: gh auth login --with-token   (silent: paste token, hit Enter, type Ctrl-D)"
fi
if [[ "$INSTALL_PI" == true ]] && [ ! -s "$HOME/.pi/agent/auth.json" ]; then
    echo ""
    echo "pi not authenticated. Start pi and run /login (or: pi auth login venice)."
fi
if [[ "$INSTALL_ANTIGRAVITY" == true ]] && [ -f "$HOME/.gemini/config/mcp_config.json" ]; then
    _has_linear_auth=$(jq -r '.mcpServers.linear.headers.Authorization // empty' "$HOME/.gemini/config/mcp_config.json" 2>/dev/null)
    if [ -z "$_has_linear_auth" ]; then
        echo ""
        echo "Linear MCP not authenticated. Personal API key: https://linear.app/settings/api"
        echo "Then: agy mcp add --header \"Authorization: Bearer <TOKEN>\" linear https://mcp.linear.app/mcp"
    fi
fi
