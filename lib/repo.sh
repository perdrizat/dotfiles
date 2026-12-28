#!/bin/bash
# repo.sh — shared by setup.sh, validate_setup.sh, check_repos.sh, validate_project.sh, init_project.sh.
# Which repos are ours, and which git transport they should use on this machine. Sourced, never run.

DOTFILES_DIR="${DOTFILES_DIR:-$HOME/dotfiles}"
GITHUB_OWNER="perdrizat"

# Sets DOTFILES_PROTOCOL and PROJECT_PROTOCOL (https|ssh) from the toggles in .setup.conf.
#   dotfiles: SSH wherever a key exists, whatever GIT_HTTPS says. Its code runs on every machine,
#             so pushing it should need the YubiKey, not a token that agents can use.
#   projects: GIT_HTTPS=true uses the gh token (agents can push branches), false uses SSH (only the
#             user can push). Without a key there is only HTTPS.
set_git_protocols() {
    DOTFILES_PROTOCOL=https; PROJECT_PROTOCOL=https
    if [[ "${SSH_YUBIKEY:-false}" == true || "${SSH_LOCAL:-false}" == true ]]; then
        DOTFILES_PROTOCOL=ssh
        [[ "${GIT_HTTPS:-true}" == true ]] || PROJECT_PROTOCOL=ssh
    fi
}

# For scripts that don't source setup.sh: read the toggles, then derive the protocols.
load_git_protocols() {
    local conf="${DOTFILES_CONFIG:-$DOTFILES_DIR/.setup.conf}"
    # shellcheck source=/dev/null
    [ -f "$conf" ] && source "$conf"
    set_git_protocols
}

# Stored URL. `git remote get-url` would apply insteadOf rewrites and hide it.
repo_url() { git -C "${1:-.}" config --get remote.origin.url 2>/dev/null; }

# owner/name of a github.com remote, empty for anything else
repo_slug() {
    local url
    url=$(repo_url "${1:-.}")
    if [[ "$url" =~ ^(git@github\.com:|ssh://git@github\.com/|https://([^/@]+@)?github\.com/)([^/]+)/([^/]+)$ ]]; then
        echo "${BASH_REMATCH[3]}/${BASH_REMATCH[4]%.git}"
    fi
}

# Ours = our GitHub account, or no remote yet. Everything else is someone else's project: hands off.
repo_is_own() {
    local slug
    [ -z "$(repo_url "${1:-.}")" ] && return 0
    slug=$(repo_slug "${1:-.}")
    [ -n "$slug" ] && [[ "${slug%%/*}" == "$GITHUB_OWNER" ]]
}

repo_is_dotfiles() { [ "$(repo_slug "${1:-.}")" = "$GITHUB_OWNER/dotfiles" ]; }

# URL origin should have on this machine; empty when there is no GitHub remote
repo_wanted_url() {
    local slug proto="$PROJECT_PROTOCOL"
    slug=$(repo_slug "${1:-.}")
    [ -n "$slug" ] || return 0
    repo_is_dotfiles "${1:-.}" && proto="$DOTFILES_PROTOCOL"
    if [ "$proto" = ssh ]; then echo "git@github.com:$slug.git"; else echo "https://github.com/$slug.git"; fi
}

# true when origin already uses the wanted transport (a missing .git suffix is fine)
repo_url_ok() {
    local url wanted
    url=$(repo_url "${1:-.}"); wanted=$(repo_wanted_url "${1:-.}")
    [ -z "$wanted" ] || [ "${url%.git}" = "${wanted%.git}" ]
}

repo_default_branch() {
    local ref
    ref=$(git -C "${1:-.}" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
    if [ -n "$ref" ]; then echo "${ref#origin/}"; return; fi
    for ref in main master; do
        git -C "${1:-.}" show-ref --verify --quiet "refs/heads/$ref" && { echo "$ref"; return; }
    done
    echo main
}

# How to run the project and check a change: written by hand or by /verify, or by /run-skill-generator (run-<name>)
repo_has_verify_skill() {
    compgen -G "${1:-.}/.claude/skills/verify/SKILL.md" >/dev/null || compgen -G "${1:-.}/.claude/skills/run-*/SKILL.md" >/dev/null
}

# AGENTS.md still has gaps, or there's no verify skill: work for the init-project skill
project_is_unfinished() { grep -q TODO "${1:-.}/AGENTS.md" 2>/dev/null || ! repo_has_verify_skill "${1:-.}"; }
